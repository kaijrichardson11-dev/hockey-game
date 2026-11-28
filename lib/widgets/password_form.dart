import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';

/// Changes this account's password: the current one, then the new one twice.
/// Changing it signs out every other session.
class PasswordForm extends StatefulWidget {
  const PasswordForm({super.key});

  @override
  State<PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<PasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  bool _changing = false;
  String? _note;
  bool _failed = false;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Explains what is wrong with the form, or returns null.
  String? _problem(String current, String next) {
    if (current.isEmpty) return 'Type your current password.';
    if (next.length < 8 || next.length > 128) {
      return 'The new password must be 8 to 128 characters.';
    }
    if (next != _confirm.text) return 'The two new passwords do not match.';
    if (next == current) {
      return 'Choose a password that is different from the current one.';
    }
    return null;
  }

  Future<void> _change() async {
    final game = GameScope.read(context);
    final current = _current.text;
    final next = _next.text;
    final problem = _problem(current, next);
    if (problem != null) {
      setState(() {
        _note = problem;
        _failed = true;
      });
      return;
    }
    setState(() {
      _changing = true;
      _note = null;
    });
    final error = await game.changePassword(current, next);
    if (!mounted) return;
    setState(() {
      _changing = false;
      _failed = error != null;
      _note = error ?? 'Password changed. Other sessions were signed out.';
      if (error == null) {
        _current.clear();
        _next.clear();
        _confirm.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _current,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Current password'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _next,
          obscureText: true,
          decoration: const InputDecoration(
              labelText: 'New password (8 to 128 characters)'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _confirm,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'New password, again'),
        ),
        if (_note != null) ...[
          const SizedBox(height: 8),
          Text(
            _note!,
            style: TextStyle(
              color: _failed ? theme.colorScheme.error : theme.colorScheme.primary,
            ),
          ),
        ],
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _changing ? null : _change,
          child: Text(_changing ? 'Changing...' : 'Change password'),
        ),
        const SizedBox(height: 6),
        Text(
          'Changing the password signs out every other session, including '
          'any other device.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
