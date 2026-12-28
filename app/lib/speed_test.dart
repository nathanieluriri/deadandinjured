import 'dart:async';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'battle/battle.dart';
import 'battle/book.dart';
import 'meter.dart';
import 'phone.dart';

class Part {
  const Part(this.name, this.told, this.volleys, {this.smoke = false, this.times = 1});

  final String name, told;
  final int volleys, times;
  final bool smoke;
}

const parts = [
  Part('Battle', 'A battle as it will be played', 6),
  Part('Smoke', 'The same, behind smoke screens', 4, smoke: true),
  Part('Double', 'Twice the fire and smoke, to find the limit', 2, smoke: true, times: 2),
];

const _paper = Color(0xFFF4EFE6), _gold = Color(0xFFFFC46B), _red = Color(0xFFE5533A), _green = Color(0xFF8FD18A);
const _title = TextStyle(fontFamily: 'Stencil', fontWeight: FontWeight.w700, color: _paper, height: 1.1);

enum _Stage { loading, ready, running, resting, done, broken }

class SpeedTest extends StatefulWidget {
  const SpeedTest({super.key});

  @override
  State<SpeedTest> createState() => _SpeedTestState();
}

class _SpeedTestState extends State<SpeedTest> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  Book? _book;
  Battle? _battle;
  Phone _phone = Phone();
  double _firstPicture = 0, _ready = 0, _memory = 0, _graphics = 0;

  _Stage _stage = _Stage.loading;
  int _part = 0;
  bool _stopped = false;
  Completer<void>? _partOver;
  final _timings = <FrameTiming>[];
  final _scores = <Score>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) async => _firstPicture = await Phone.age());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SchedulerBinding.instance.removeTimingsCallback(_keep);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_stage != _Stage.running && _stage != _Stage.resting) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _stopped = true;
      _halt(_Stage.ready);
    }
  }

  Future<void> _load() async {
    try {
      final book = await Book.load(rootBundle);
      if (!mounted) return;
      setState(() {
        _book = book;
        _battle = Battle(book);
      });
      // Draws every shot once under the loading cover, so nothing is met for the first time later.
      for (final name in Book.names) {
        _battle!
          ..show(name)
          ..step(1 / 60);
        await WidgetsBinding.instance.endOfFrame;
      }
      _battle!.reset();
      _ready = await Phone.age();
      _phone = await Phone.ask();
      if (!mounted) return;
      setState(() => _stage = _Stage.ready);
      if (_phone.auto) unawaited(_run());
    } catch (e, trace) {
      debugPrint('SPEEDTEST broken $e\n$trace');
      if (mounted) setState(() => _stage = _Stage.broken);
    }
  }

  void _keep(List<FrameTiming> some) => _timings.addAll(some);

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    _battle!.step(dt);
    final over = _partOver;
    if (over != null && !over.isCompleted && _battle!.volleys >= parts[_part].volleys) over.complete();
  }

  void _halt(_Stage next) {
    _ticker.stop();
    SchedulerBinding.instance.removeTimingsCallback(_keep);
    final waiting = _partOver;
    _partOver = null;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
    _battle!.reset();
    setState(() => _stage = next);
  }

  Future<void> _run() async {
    _stopped = false;
    _scores.clear();
    SchedulerBinding.instance.addTimingsCallback(_keep);
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      setState(() {
        _part = i;
        _stage = _Stage.running;
      });
      _battle!.begin(smoke: part.smoke, times: part.times);
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      final first = _frame;
      final over = _partOver = Completer<void>();
      await over.future;
      if (_stopped || !mounted) return;
      _partOver = null;
      final last = _frame;
      if (i == 1) {
        final (total, graphics) = await Phone.memory();
        _memory = total;
        _graphics = graphics;
      }
      if (!mounted) return;
      setState(() => _stage = _Stage.resting);
      // Flutter hands the times over about once a second.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (_stopped || !mounted) return;
      final mine = [
        for (final t in _timings)
          if (t.frameNumber > first && t.frameNumber < last) t,
      ]..sort((a, b) => a.timestampInMicroseconds(FramePhase.vsyncStart).compareTo(b.timestampInMicroseconds(FramePhase.vsyncStart)));
      _timings.clear();
      _scores.add(Score.of(part.name, mine));
    }
    _halt(_Stage.done);
    debugPrint('SPEEDTEST\n$_report\nSPEEDTEST end');
  }

  int get _frame => WidgetsBinding.instance.platformDispatcher.frameData.frameNumber;

  String get _report => [
    'Dead & Injured speed test 1',
    _phone.line,
    'First picture ${_firstPicture.toStringAsFixed(1)} s, ready ${_ready.toStringAsFixed(1)} s, '
        'memory ${_memory.round()} MB (${_graphics.round()} graphics), pictures ${_book!.megabytes.round()} MB',
    for (final s in _scores) s.line,
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final battle = _battle;
    final busy = _stage == _Stage.running || _stage == _Stage.resting;
    return ColoredBox(
      color: const Color(0xFF17171B),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (battle != null) RepaintBoundary(child: CustomPaint(painter: BattlePainter(battle), isComplex: true, willChange: busy)),
          if (busy)
            _Progress(part: _part)
          else
            ColoredBox(
              color: _stage == _Stage.loading ? const Color(0xFF17171B) : const Color(0xC4120E0C),
              child: SafeArea(
                minimum: const EdgeInsets.fromLTRB(24, 48, 24, 24),
                child: switch (_stage) {
                  _Stage.done => _Results(
                    scores: _scores,
                    phone: _phone,
                    times: (_firstPicture, _ready, _memory),
                    report: _report,
                    again: _run,
                  ),
                  _ => _Start(stage: _stage, stopped: _stopped, start: _run),
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Start extends StatelessWidget {
  const _Start({required this.stage, required this.stopped, required this.start});

  final _Stage stage;
  final bool stopped;
  final VoidCallback start;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Dead & Injured', style: _title.copyWith(fontSize: 40)),
      const SizedBox(height: 8),
      const Text('Battlefield speed test', style: TextStyle(color: _gold, fontSize: 18)),
      const Spacer(),
      switch (stage) {
        _Stage.loading => const Text('Loading the battlefield'),
        _Stage.broken => const Text('The battlefield did not load. Please send a picture of this screen.'),
        _ => Text(
          stopped
              ? 'The test stopped because the app went to the background. It has to stay open the whole way through.'
              : 'This plays the battle by itself for about a minute and a half and times every picture. Put the phone down and leave the app open until the results show.',
        ),
      },
      const SizedBox(height: 24),
      if (stage == _Stage.ready) _Button(label: stopped ? 'Start again' : 'Start the test', onTap: start),
    ],
  );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.part});

  final int part;

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.all(20),
    child: Align(
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Part ${part + 1} of ${parts.length}', style: _title.copyWith(fontSize: 22)),
          const SizedBox(height: 4),
          Text(parts[part].told, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
        ],
      ),
    ),
  );
}

class _Results extends StatelessWidget {
  const _Results({required this.scores, required this.phone, required this.times, required this.report, required this.again});

  final List<Score> scores;
  final Phone phone;
  final (double, double, double) times;
  final String report;
  final VoidCallback again;

  @override
  Widget build(BuildContext context) {
    final (picture, ready, memory) = times;
    final smooth = scores.first.passes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(smooth ? 'This phone keeps up' : 'Too slow here', style: _title.copyWith(fontSize: 34, color: smooth ? _green : _red)),
        const SizedBox(height: 6),
        Text(phone.line, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 20),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final s in scores) ...[
                Text(s.name, style: const TextStyle(color: _gold, fontSize: 17)),
                _Row('On time', '${s.onTime.toStringAsFixed(1)}%', s.onTime >= 95),
                _Row('Longest pause', '${s.worst.round()} ms', s.worst <= Score.frozen),
                _Row('95 in 100 pictures took under', '${s.work95.toStringAsFixed(1)} ms', s.work95 < Score.budget),
                const SizedBox(height: 14),
              ],
              const Text('App', style: TextStyle(color: _gold, fontSize: 17)),
              _Row('First picture', '${picture.toStringAsFixed(1)} s', picture <= 2),
              _Row('Ready', '${ready.toStringAsFixed(1)} s', ready <= 5),
              _Row('Memory', '${memory.round()} MB', memory <= 300),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _Copy(report: report)),
            const SizedBox(width: 12),
            Expanded(child: _Button(label: 'Run again', onTap: again, quiet: true)),
          ],
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.name, this.value, this.good);

  final String name, value;
  final bool good;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Expanded(child: Text(name, style: const TextStyle(fontSize: 15))),
        Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: good ? _green : _red)),
      ],
    ),
  );
}

class _Copy extends StatefulWidget {
  const _Copy({required this.report});

  final String report;

  @override
  State<_Copy> createState() => _CopyState();
}

class _CopyState extends State<_Copy> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) => _Button(
    label: _copied ? 'Copied' : 'Copy results',
    onTap: () async {
      await Clipboard.setData(ClipboardData(text: widget.report));
      if (mounted) setState(() => _copied = true);
    },
  );
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onTap, this.quiet = false});

  final String label;
  final VoidCallback onTap;
  final bool quiet;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: quiet ? const Color(0x33F4EFE6) : _gold,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: quiet ? _paper : const Color(0xFF2A1D0C))),
      ),
    ),
  );
}
