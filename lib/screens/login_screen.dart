import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../l10n/localization_context.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  static const _cancelCodes = {
    'popup-closed-by-user',
    'cancelled-popup-request',
    'web-context-canceled',
    'web-context-cancelled',
    'canceled',
  };

  // Failures used to vanish: tapping the button and nothing happening.
  Future<void> _signIn(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = context.tr('login.failed');
    try {
      await context.read<AuthProvider>().signInWithGoogle();
    } on FirebaseAuthException catch (e) {
      if (_cancelCodes.contains(e.code)) return;
      // The code is what tells a network problem from a setup one.
      messenger.showSnackBar(SnackBar(content: Text('$message (${e.code})')));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Showtime',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('login.tagline'),
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 40),
            FilledButton.icon(
              onPressed: () => _signIn(context),
              icon: const Icon(Icons.login),
              label: Text(context.tr('login.signInWithGoogle')),
            ),
          ],
        ),
      ),
    );
  }
}
