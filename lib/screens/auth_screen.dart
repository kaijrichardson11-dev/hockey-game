// Signing in and creating an account.
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool creating = false;
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      problem = null;
    });
    final result = await GameScope.read(context)
        .signIn(_name.text.trim(), _password.text, create: creating);
    if (mounted) {
      setState(() {
        busy = false;
        problem = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Hockey Dynasty', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(creating
                      ? 'Create a manager account.'
                      : 'Sign in to your club.'),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _name,
                    autofocus: true,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                        labelText: 'User name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: [
                      creating
                          ? AutofillHints.newPassword
                          : AutofillHints.password
                    ],
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      helperText: creating ? 'At least 8 characters' : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (problem != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(problem!,
                          style: TextStyle(color: theme.colorScheme.error)),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: busy ? null : _submit,
                    child: Text(busy
                        ? 'Please wait...'
                        : creating
                            ? 'Create account'
                            : 'Sign in'),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                              creating = !creating;
                              problem = null;
                            }),
                    child: Text(creating
                        ? 'I already have an account'
                        : 'New here? Create an account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
