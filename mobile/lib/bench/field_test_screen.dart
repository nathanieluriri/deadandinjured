import 'dart:async';

import 'package:engine/engine.dart' as engine;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show SceneView;
import 'package:material_ui/material_ui.dart';

import '../field/battlefield.dart';
import '../audio/sound.dart';
import 'recorder.dart';

/// Phase 0: is the 3D engine fast and steady enough on a real phone?
class FieldTestScreen extends StatefulWidget {
  const FieldTestScreen({super.key});

  @override
  State<FieldTestScreen> createState() => _FieldTestScreenState();
}

class _FieldTestScreenState extends State<FieldTestScreen> {
  final _recorder = Recorder();
  Battlefield? _field;
  String _general = '';
  bool _smoking = true;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      _general = await compute(timeGeneral, null);
      final field = await Battlefield.load(Sound());
      field.smoke(true, _smoking);
      field.smoke(false, _smoking);
      field.rig.cutTo('home');
      if (mounted) setState(() => _field = field);
    } catch (e, s) {
      debugPrint('$e\n$s');
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _change(void Function(Battlefield f) edit) {
    setState(() => edit(_field!));
    _recorder.restart(', smoke ${_smoking ? 'on' : 'off'}, scale ${_field!.renderScale}');
  }

  Future<void> _copy() async {
    final size = MediaQuery.sizeOf(context) * MediaQuery.devicePixelRatioOf(context);
    final screen = '${size.width.round()} x ${size.height.round()} px, ${_field!.draws} draws';
    await Clipboard.setData(ClipboardData(text: _recorder.report('$screen\n$_general')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Results copied')));
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = _field;
    if (_error case final error?) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SelectableText('The field did not load.\n\n$error'),
          ),
        ),
      );
    }
    if (field == null) return const Scaffold(body: Center(child: Text('Raising the field...')));
    final aspect = MediaQuery.sizeOf(context).aspectRatio;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SceneView(
            field.scene,
            warmUp: true,
            loadingBuilder: (_, _) => const Center(child: Text('Loading shaders...')),
            cameraBuilder: (t) => (field.rig..resize(aspect)).camera(),
            onTick: (_, dt) {
              field.tick(dt);
              if (_ready) return;
              _ready = true;
              _recorder.start();
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListenableBuilder(listenable: _recorder, builder: (_, _) => _Readout(_recorder)),
                  const Spacer(),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () => _change((f) {
                          _smoking = !_smoking;
                          f
                            ..smoke(true, _smoking)
                            ..smoke(false, _smoking);
                        }),
                        child: Text(_smoking ? 'Lift smoke' : 'Pop smoke'),
                      ),
                      FilledButton(
                        onPressed: () => _change((f) => f.renderScale = f.renderScale == 1 ? 0.7 : 1),
                        child: Text(field.renderScale == 1 ? 'Go fast' : 'Go sharp'),
                      ),
                      FilledButton(onPressed: _copy, child: const Text('Copy results')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout(this.r);
  final Recorder r;

  @override
  Widget build(BuildContext context) {
    final t = r.elapsed;
    final clock = '${t.inMinutes}:${'${t.inSeconds % 60}'.padLeft(2, '0')}';
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: const Color(0xcc17171b), borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.fps.round()} fps', style: text.headlineMedium),
            Text('$clock of 10:00   ${Recorder.memory()} MB', style: text.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// The General's slowest decision, in an isolate as the game will run it.
String timeGeneral(void _) {
  final times = <int>[];
  for (var n = 0; n < 40; n++) {
    final ai = engine.Commander(engine.Level.general, engine.seededRng(n));
    final secret = engine.randomCode(engine.seededRng(n + 5000));
    for (var turn = 0; turn < 10; turn++) {
      final w = Stopwatch()..start();
      final g = ai.guess();
      times.add(w.elapsedMicroseconds);
      final s = engine.score(g, secret);
      if (s.dead == 4) break;
      ai.learn({'guess': g, 'dead': s.dead, 'injured': s.injured});
    }
  }
  times.sort();
  return 'General: slowest move ${(times.last / 1000).toStringAsFixed(1)} ms of ${times.length}';
}
