import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:moviedex/services/appwrite_service.dart';
import 'package:moviedex/pages/auth/login_page.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/error_handlers.dart';
import 'package:moviedex/widgets/auth_layout.dart';
import 'package:moviedex/widgets/glass.dart';

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _acceptTerms = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    if (_isLoading || !_acceptTerms) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await AppwriteService.instance.createUser(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        name: _usernameController.text.trim(),
      );

      if (mounted) {
        ErrorHandlers.showSuccessSnackbar(
          context,
          'Account created successfully! Please log in.',
        );
        _openLogin();
      }
    } on AppwriteException catch (e) {
      if (mounted) {
        ErrorHandlers.showErrorSnackbar(context, e.message ?? 'Sign up failed');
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

  void _openLogin() => Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    return AuthLayout(
      title: 'Create account',
      subtitle: 'Keep your list and history on every device',
      footerText: 'Already have an account?',
      footerAction: 'Log in',
      onFooter: _openLogin,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _usernameController,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newUsername],
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixIcon: Icon(AppIcons.person),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Please enter a username'
                    : null,
              ),
              gap,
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
                validator: (value) {
                  final email = (value ?? '').trim();
                  if (email.isEmpty) return 'Please enter your email';
                  return email.contains('@')
                      ? null
                      : 'Please enter a valid email';
                },
              ),
              gap,
              PasswordField(
                controller: _passwordController,
                isNew: true,
                // Appwrite rejects anything shorter than 8 characters.
                validator: (value) => (value ?? '').length < 8
                    ? 'Use at least 8 characters'
                    : null,
              ),
              gap,
              PasswordField(
                controller: _confirmPasswordController,
                label: 'Confirm password',
                isNew: true,
                onSubmitted: (_) => _handleSignUp(),
                validator: (value) => value != _passwordController.text
                    ? 'Passwords do not match'
                    : null,
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _acceptTerms,
                onChanged: (value) =>
                    setState(() => _acceptTerms = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'I accept the Terms and Conditions and Privacy Policy',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
              const SizedBox(height: 12),
              GlassButton(
                primary: true,
                expand: true,
                label: 'Sign up',
                leading: _isLoading ? const ButtonSpinner() : null,
                onPressed: _acceptTerms && !_isLoading ? _handleSignUp : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
