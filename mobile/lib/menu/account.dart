import 'package:engine/engine.dart' show nameRe, cleanName;
import 'package:flutter/widgets.dart';

import '../net/api.dart';
import '../platform/sign_in.dart';
import '../ui/objects.dart';
import '../ui/theme.dart';
import 'hq.dart';
import 'sheets.dart';

/// Enlist, sign in, or look after the account.
class AccountForm extends StatefulWidget {
  const AccountForm(this.hq, {super.key, this.why, this.onIn});
  final Hq hq;
  final String? why;
  final VoidCallback? onIn;
  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  late final _name = TextEditingController(text: widget.hq.store.name);
  final _word = TextEditingController();
  bool _signIn = false, _busy = false, _deleting = false, _password = false;
  String? _error, _pendingToken, _pendingWhich;

  @override
  void dispose() {
    _name.dispose();
    _word.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() run) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await run();
    } on ApiError catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'That did not work. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _enter() => _try(() async {
    final api = widget.hq.api, name = cleanName(_name.text);
    if (!nameRe.hasMatch(name)) throw const ApiError('Callsigns are 3 to 16 letters, digits, spaces, _ or -');
    if (_pendingToken case final t?) {
      await api.provider(_pendingWhich!, t, name: name);
    } else {
      await (_signIn ? api.login(name, _word.text) : api.enlist(name));
    }
    widget.hq.settings((s) => s.name = name);
    widget.hq.sound.play('stamp');
    widget.onIn?.call();
  });

  Future<void> _provider(String which) => _try(() async {
    final token = await SignIn.token(which);
    if (token == null) return;
    if (await widget.hq.api.provider(which, token)) {
      widget.onIn?.call();
    } else {
      _pendingWhich = which;
      _pendingToken = token;
    }
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.hq.api,
    builder: (context, _) {
      final me = widget.hq.api.player;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: Type.typedBold.copyWith(color: Tone.deadInk)),
            ),
          ...me == null ? _out() : _in(me),
        ],
      );
    },
  );

  List<Widget> _providers() => [
    if (SignIn.apple) InkButton('Continue with Apple', onTap: () => _provider('apple')),
    if (SignIn.apple && SignIn.google) const SizedBox(height: 8),
    if (SignIn.google) InkButton('Continue with Google', onTap: () => _provider('google')),
    if (SignIn.apple || SignIn.google) gap,
  ];

  List<Widget> _out() => [
    Heading(_signIn ? 'Report back' : 'Enlist'),
    Text(
      widget.why ?? 'A callsign lets you play people and puts you on the board. The computer needs none.',
      style: Type.typed.copyWith(fontSize: 15),
    ),
    gap,
    if (_pendingToken == null) ..._providers(),
    Field2(
      label: 'Callsign',
      controller: _name,
      max: 16,
      onDone: _signIn ? null : _enter,
      autofill: AutofillHints.username,
    ),
    if (_signIn) ...[
      gap,
      Field2(
        label: 'Password',
        controller: _word,
        secret: true,
        max: 128,
        onDone: _enter,
        autofill: AutofillHints.password,
      ),
    ],
    gap,
    InkButton(
      _busy ? 'Wait' : (_signIn ? 'Sign in' : 'Enlist'),
      solid: true,
      color: Tone.won,
      enabled: !_busy,
      onTap: _enter,
    ),
    if (_pendingToken == null) ...[
      const SizedBox(height: 8),
      InkButton(
        _signIn ? 'I am new here' : 'I have a callsign',
        onTap: () => setState(() => _signIn = !_signIn),
      ),
    ],
  ];

  List<Widget> _in(Player me) => [
    Row(
      children: [
        Expanded(child: Heading(me.name)),
        Text(
          '${me.wins} won, ${me.losses} lost, ${me.draws} drawn',
          style: Type.typed.copyWith(fontSize: 14),
        ),
      ],
    ),
    if (!me.secured)
      Text(
        'Without a password this callsign lives only on this device.',
        style: Type.typed.copyWith(fontSize: 14.5, color: Tone.deadInk),
      ),
    gap,
    if (!me.google || !me.apple) ..._providers(),
    if (_password) ...[
      Field2(label: 'New password, 8 or more characters', controller: _word, secret: true, max: 128),
      const SizedBox(height: 8),
      InkButton(
        'Save the password',
        solid: true,
        color: Tone.won,
        enabled: !_busy,
        onTap: () => _try(() async {
          await widget.hq.api.setPassword(_word.text);
          _word.clear();
          _password = false;
        }),
      ),
    ] else
      InkButton(
        me.secured ? 'Change the password' : 'Add a password',
        onTap: () => setState(() => _password = true),
      ),
    const SizedBox(height: 8),
    InkButton('Sign out', enabled: !_busy, onTap: () => _try(widget.hq.api.logout)),
    const SizedBox(height: 8),
    if (_deleting) ...[
      Text(
        'This erases ${me.name}, its record and its sign-ins for good. Type the callsign to go through with it.',
        style: Type.typed.copyWith(fontSize: 15, color: Tone.deadInk),
      ),
      Field2(label: 'Callsign', controller: _word, max: 16),
      const SizedBox(height: 8),
      InkButton(
        'Delete it for good',
        solid: true,
        color: Tone.deadInk,
        enabled: !_busy,
        onTap: () => _try(() async {
          await widget.hq.api.delete(_word.text);
          _word.clear();
          _deleting = false;
          widget.hq.settings((s) => s.name = '');
        }),
      ),
    ] else
      InkButton('Delete my account', color: Tone.deadInk, onTap: () => setState(() => _deleting = true)),
  ];
}
