import 'dart:async';
import 'dart:math' as math;

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart' show SceneView;
import 'package:share_plus/share_plus.dart';

import 'career/store.dart';
import 'field/battlefield.dart';
import 'match/controller.dart';
import 'match/end.dart';
import 'match/match_screen.dart';
import 'menu/hq.dart';
import 'menu/places.dart';
import 'menu/sheets.dart';
import 'ui/objects.dart';
import 'ui/theme.dart';

/// The world fills the window for as long as the game runs. Menus and matches are laid over it.
class Shell extends StatefulWidget {
  const Shell(this.hq, {super.key, this.three = true});
  final Hq hq;

  /// Off in tests, which have no GPU.
  final bool three;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  Hq get hq => widget.hq;
  double _progress = 0;
  String? _failed;
  StreamSubscription<Uri>? _links;
  final _pace = _Pace();
  bool _shown = false, _stuck = false;
  Timer? _patience;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(hq.sound.load());
    unawaited(hq.api.restore());
    unawaited(hq.updater.check());
    if (!widget.three) return;
    _load();
    _patience = Timer(const Duration(seconds: 25), () => setState(() => _stuck = true));
    _links = AppLinks().uriLinkStream.listen(hq.open, onError: (_) {});
  }

  Future<void> _load() async {
    try {
      final w = await Battlefield.load(
        hq.sound,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted || _failed != null) return;
      hq.ready(w);
      _pace.world = w;
    } catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'field'));
      if (mounted) setState(() => _failed = '$e');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    hq.systemReduced = MediaQuery.disableAnimationsOf(context);
    hq.world?.reduced = hq.reduced;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final m = hq.match;
    if (s == AppLifecycleState.resumed) {
      hq.sound.quiet = m?.paused ?? false;
      if (m != null && !m.source.local) m.source.resume();
      return;
    }
    // On a desktop, losing the focus to another window is not leaving.
    if (s == AppLifecycleState.inactive) return;
    hq.sound.quiet = true;
    if (m != null && m.source.canPause && !m.paused && m.state?.phase != 'over') m.pause(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    _patience?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xff2a1a2b),
    child: ListenableBuilder(
      listenable: Listenable.merge([hq, hq.api, hq.store]),
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          if (hq.world case final w?)
            ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) {
                  w.rig.resize(box.maxWidth / box.maxHeight);
                  _pace.wanted = hq.store.quality;
                  if (hq.match == null) {
                    w.rig
                      ..coverRight = box.wide ? 430 / box.maxWidth : 0
                      ..coverBottom = box.wide ? 0 : 0.5;
                  }
                  return SceneView(
                    w.scene,
                    warmUp: true,
                    loadingBuilder: (_, _) => const SizedBox(),
                    cameraBuilder: (_) => w.rig.camera(),
                    onTick: (_, dt) {
                      w.tick(dt);
                      _pace.frame(dt);
                      if (!_shown) {
                        WidgetsBinding.instance.addPostFrameCallback((_) => setState(() => _shown = true));
                      }
                    },
                  );
                },
              ),
            ),
          if (hq.match case final m?)
            Stack(
              key: ObjectKey(m),
              fit: StackFit.expand,
              children: [
                MatchScreen(
                  m,
                  onLeave: () => hq.leave(m.battle == null ? Place.corner : Place.map),
                  onCover: _cover,
                  menu: (_) => SettingsForm(hq),
                  end: (m) => EndScreen(hq, m),
                ),
                ListenableBuilder(listenable: m, builder: (_, _) => _Lobby(hq, m)),
              ],
            )
          else if (hq.world != null || !widget.three || _failed != null)
            Places(hq),
          if (widget.three && !_shown && _failed == null) _Curtain(_progress, onSkip: _stuck ? _skip : null),
          if (_failed != null)
            Positioned(
              left: 12,
              right: 12,
              top: MediaQuery.paddingOf(context).top + 8,
              child: IgnorePointer(
                child: Text(
                  'This device could not draw the battlefield. The game still works without it.',
                  textAlign: TextAlign.center,
                  style: Type.small.copyWith(shadows: shade),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  void _skip() => setState(() {
    _failed = 'skipped';
    _pace.world = null;
    hq.world = null;
  });

  void _cover(double bottom, double right) {
    final size = MediaQuery.sizeOf(context);
    hq.world?.rig
      ?..coverBottom = bottom / size.height
      ..coverRight = right / size.width;
  }
}

/// Waiting for the other side to come in, and what to do when a room will not open.
class _Lobby extends StatelessWidget {
  const _Lobby(this.hq, this.m);
  final Hq hq;
  final MatchController m;

  @override
  Widget build(BuildContext context) {
    final s = m.state;
    if (s != null && s.phase != 'lobby') return const SizedBox();
    if (m.source.local) return const SizedBox();
    final refused =
        m.connection == 'refused' ||
        m.connection.startsWith('The room') ||
        m.connection.startsWith('This match');
    final code = hq.hosting;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Paper(
            clip: true,
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (refused) ...[
                  const Heading('No way in'),
                  Text(
                    m.connection == 'refused'
                        ? 'The room is closed or already has two soldiers.'
                        : m.connection,
                    style: Type.typed,
                  ),
                ] else if (code != null) ...[
                  Text('Room code', textAlign: TextAlign.center, style: Type.typed),
                  Semantics(
                    label: code.split('').join(' '),
                    excludeSemantics: true,
                    child: FittedBox(
                      child: Text(
                        code,
                        style: Type.stencil.copyWith(fontSize: 64, color: Tone.deadInk, letterSpacing: 6),
                      ),
                    ),
                  ),
                  Text(
                    'Waiting for your friend. The match starts when they come in.',
                    textAlign: TextAlign.center,
                    style: Type.typed,
                  ),
                  gap,
                  InkButton(
                    'Send the invite',
                    solid: true,
                    color: Tone.won,
                    onTap: () => SharePlus.instance.share(
                      ShareParams(
                        text: 'Crack my code before I crack yours. Room $code: ${hq.api.invite(code)}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkButton(
                    'Copy the link',
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: hq.api.invite(code)));
                      m.say('Link copied');
                    },
                  ),
                ] else
                  Text(
                    m.connection.isEmpty ? 'Connecting you' : m.connection,
                    textAlign: TextAlign.center,
                    style: Type.typedBold,
                  ),
                const SizedBox(height: 8),
                InkButton('Hang up', color: Tone.deadInk, onTap: () => hq.leave(Place.signals)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Curtain extends StatelessWidget {
  const _Curtain(this.progress, {this.onSkip});
  final double progress;
  final VoidCallback? onSkip;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Tone.dusk, Tone.ember, Tone.pitch],
        stops: [0, 0.62, 1],
      ),
    ),
    child: Center(
      child: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              child: Text('DEAD & INJURED', style: Type.stencil.copyWith(fontSize: 40, shadows: shade)),
            ),
            const SizedBox(height: 18),
            Paper(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(progress < 1 ? 'Digging in' : 'Lighting the lamps', style: Type.typedBold),
                  const SizedBox(height: 8),
                  Meter(progress),
                ],
              ),
            ),
            if (onSkip != null) ...[
              const SizedBox(height: 14),
              Text('This is taking a while.', style: Type.small),
              const SizedBox(height: 8),
              Plank(text: 'Play without the battlefield', onTap: onSkip),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Keeps the picture smooth: draws fewer pixels when frames run late, and more again when there is room.
class _Pace {
  Battlefield? world;
  Quality wanted = Quality.auto;
  double _scale = 1, _sum = 0;
  int _n = 0, _good = 0;
  Quality? _set;

  void frame(double dt) {
    final w = world;
    if (w == null) return;
    if (_set != wanted) {
      _set = wanted;
      final phone =
          defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
      _scale = switch (wanted) {
        Quality.low => 0.6,
        Quality.auto when phone => 0.8,
        _ => 1,
      };
      w
        ..renderScale = _scale
        ..shadows = wanted != Quality.low && const String.fromEnvironment('FIELD_TRY') != 'noshadow';
    }
    // A single long gap is the app coming back from the background, not a slow device.
    if (wanted != Quality.auto || dt > 2) return;
    _sum += dt;
    _n++;
    if (_sum < 1.5 || _n < 3) return;
    final mean = _sum / _n;
    _sum = 0;
    _n = 0;
    final was = _scale;
    if (mean > 1 / 48) {
      _good = 0;
      _scale = math.max(mean > 1 / 20 ? 0.35 : 0.5, _scale - (mean > 1 / 20 ? 0.3 : 0.12));
    } else if (mean < 1 / 57 && ++_good >= 6) {
      _good = 0;
      _scale = math.min(1, _scale + 0.06);
    }
    if (const bool.fromEnvironment('FIELD_LOG')) {
      debugPrint('pace ${(mean * 1000).round()} ms, scale $_scale');
    }
    if (_scale != was) w.renderScale = _scale;
  }
}
