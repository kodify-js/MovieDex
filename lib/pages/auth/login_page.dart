import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moviedex/pages/auth/signup_page.dart';
import 'package:moviedex/utils/error_handlers.dart';
import 'package:appwrite/appwrite.dart';
import 'package:moviedex/services/appwrite_service.dart';
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/auth_layout.dart';
import 'package:moviedex/widgets/glass.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _handleLogin() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final session = await AppwriteService.instance.createEmailSession(
        _emailController.text.trim(),
        _passwordController.text,
      );
      final history = WatchHistoryService.instance;
      await history.setProgressAccount(session.userId);
      unawaited(history.syncContinueWatching());

      if (mounted) {
        ErrorHandlers.showSuccessSnackbar(
          context,
          'Welcome back!',
        );
        // Back to the profile that opened this page; it refreshes itself.
        final navigator = Navigator.of(context);
        navigator.canPop()
            ? navigator.pop()
            : navigator.pushReplacementNamed('/home');
      }
    } on AppwriteException catch (e) {
      if (mounted) {
        ErrorHandlers.showErrorSnackbar(
            context, e.message ?? 'Authentication failed');
      }
    } catch (e) {
      if (mounted) {
        ErrorHandlers.showErrorSnackbar(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();

    if (email.isEmpty) {
      ErrorHandlers.showErrorSnackbar(
        context,
        'Please enter your email address first',
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Send password reset link to:'),
            const SizedBox(height: 8),
            Text(
              email,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _isLoading = true);

              try {
                await AppwriteService.instance.resetPassword(email);
                if (mounted) {
                  ErrorHandlers.showSuccessSnackbar(
                    context,
                    'Password reset link sent to your email',
                  );
                }
              } catch (e) {
                if (mounted) {
                  ErrorHandlers.showErrorSnackbar(context, e);
                }
              } finally {
                if (mounted) {
                  setState(() => _isLoading = false);
                }
              }
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Welcome back',
      subtitle: 'Log in to sync your list and history',
      footerText: "Don't have an account?",
      footerAction: 'Sign up',
      onFooter: () => Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const SignupPage()),
      ),
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(AppIcons.mail),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Please enter your email'
                    : null,
              ),
              const SizedBox(height: 14),
              PasswordField(
                controller: _passwordController,
                onSubmitted: (_) => _handleLogin(),
                validator: (value) =>
                    (value ?? '').isEmpty ? 'Please enter your password' : null,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _isLoading ? null : _handleForgotPassword,
                  child: const Text('Forgot password?'),
                ),
              ),
              const SizedBox(height: 8),
              GlassButton(
                primary: true,
                expand: true,
                label: 'Log in',
                leading: _isLoading ? const ButtonSpinner() : null,
                onPressed: _isLoading ? null : _handleLogin,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
