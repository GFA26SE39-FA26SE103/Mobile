import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_controller.dart';
import 'auth_models.dart';
import 'sign_in_screen.dart';

class FirstPasswordScreen extends ConsumerStatefulWidget {
  const FirstPasswordScreen({super.key});
  @override
  ConsumerState<FirstPasswordScreen> createState() =>
      _FirstPasswordScreenState();
}

class _FirstPasswordScreenState extends ConsumerState<FirstPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .completeFirstPassword(_password.text, _confirmation.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password updated. Sign in with your new password.'),
          ),
        );
      }
    } on SignInFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const BrandHeader(tagline: 'Set your password before accessing work'),
          const SizedBox(height: 32),
          Text(
            'Choose your own password',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Use at least 8 characters and include a special character, such as !, @ or #. Your new password must differ from the temporary one.',
          ),
          const SizedBox(height: 24),
          Form(
            key: _form,
            child: Column(
              children: [
                TextFormField(
                  controller: _password,
                  obscureText: _hidden,
                  enabled: !_busy,
                  autofillHints: const [AutofillHints.newPassword],
                  maxLength: 128,
                  decoration: InputDecoration(
                    labelText: 'New password',
                    counterText: '',
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  ),
                  validator: (value) =>
                      value == null ||
                          value.length < 8 ||
                          value.length > 128 ||
                          !RegExp(
                            r'[^\p{L}\p{N}\s]',
                            unicode: true,
                          ).hasMatch(value)
                      ? 'Use at least 8 characters and 1 special character.'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmation,
                  obscureText: _hidden,
                  enabled: !_busy,
                  maxLength: 128,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                    counterText: '',
                  ),
                  validator: (value) => value != _password.text
                      ? 'The passwords do not match.'
                      : null,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'Updating…' : 'Save new password'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            ref.read(authControllerProvider.notifier).signOut(),
                  child: const Text('Back to sign in'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
