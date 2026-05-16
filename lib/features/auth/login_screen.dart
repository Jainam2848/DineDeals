import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/shared/supabase_service.dart';
import '../../core/utils/validators.dart';
import '../../utils/error_message_helper.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _obscurePassword = true;
  StreamSubscription<AuthState>? _authStateSubscription;

  @override
  void initState() {
    super.initState();
    debugPrint('🔄 [LOGIN_SCREEN] initState called');
    
    // Ensure loading states are false on initialization
    // This is important when navigating to login screen after account deletion
    final currentSession = SupabaseService.client.auth.currentSession;
    if (currentSession == null) {
      debugPrint('🔄 [LOGIN_SCREEN] No current session, ensuring loading states are false');
      _isLoading = false;
      _isGoogleLoading = false;
    }
    
    // Listen to auth state changes to reset loading state when OAuth completes
    _authStateSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      final session = data.session;
      
      debugPrint('🔄 [LOGIN_SCREEN] Auth state change: $event');
      
      // If user signed in (OAuth callback completed), reset loading state and navigate
      if (event == AuthChangeEvent.signedIn && session != null) {
        debugPrint('✅ [LOGIN_SCREEN] User signed in, resetting loading state');
        if (mounted) {
          setState(() {
            _isLoading = false;
            _isGoogleLoading = false;
          });
          
          // Navigate to root to let AuthChecker handle routing
          // This ensures we navigate away from login screen after OAuth completes
          // Small delay to ensure state is updated
          Future.delayed(const Duration(milliseconds: 300), () {
            if (mounted) {
              debugPrint('🔄 [LOGIN_SCREEN] Navigating to root after OAuth sign-in');
              Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
            }
          });
        }
      }
      
      // Always reset loading state on sign out (not just when already loading)
      // This is critical for account deletion flow
      if (event == AuthChangeEvent.signedOut) {
        debugPrint('ℹ️ [LOGIN_SCREEN] User signed out (account deleted or logout), resetting loading state');
        if (mounted) {
          setState(() {
            _isLoading = false;
            _isGoogleLoading = false;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _authStateSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      debugPrint('🔐 Attempting login with: ${_emailController.text.trim()}');
      
      final response = await SupabaseService.signInWithEmail(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      debugPrint('✅ Login successful! Session: ${response.session?.user.id}');

      if (mounted && response.session != null) {
        debugPrint('📱 Login successful, navigating to home...');
        // Navigate to root and let AuthChecker handle routing based on user type
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    } catch (e) {
      debugPrint('❌ Login error: $e');
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'signing in');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isGoogleLoading = true);

    try {
      debugPrint('🔐 Attempting Google sign-in...');
      
      final success = await SupabaseService.signInWithGoogle();
      
      if (!success) {
        debugPrint('⚠️ Google sign-in was canceled or failed');
        if (mounted) {
          setState(() => _isGoogleLoading = false);
        }
        return;
      }

      debugPrint('✅ Google sign-in initiated successfully');
      // The OAuth flow will complete via deep link, and AuthChecker will handle navigation
      // We don't navigate here because the user will be redirected back to the app
      
      // Add timeout fallback to reset loading state if OAuth callback doesn't complete
      Future.delayed(const Duration(seconds: 30), () {
        if (mounted && _isGoogleLoading) {
          debugPrint('⚠️ [LOGIN_SCREEN] OAuth timeout - resetting loading state');
          setState(() => _isGoogleLoading = false);
        }
      });
    } catch (e) {
      debugPrint('❌ Google sign-in error: $e');
      if (mounted) {
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'signing in with Google');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isGoogleLoading = false);
      }
    }
  }



  Future<void> _showResetPasswordDialog() async {
    final emailController = TextEditingController();
    
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter your email address and we\'ll send you a link to reset your password.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final email = emailController.text.trim();
              if (email.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter your email address'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              
              final emailError = Validators.validateEmail(email);
              if (emailError != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(emailError),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }

              try {
                await SupabaseService.resetPassword(email);
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Password reset email sent! Please check your inbox.'),
                      backgroundColor: Colors.green,
                      duration: Duration(seconds: 4),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'sending password reset email');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(errorMessage),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
    
    emailController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('🔄 [LOGIN_SCREEN] build called - _isLoading: $_isLoading, _isGoogleLoading: $_isGoogleLoading');
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          child: Column(
            children: [
              Image.asset(
                'assets/app_iconBG.png',
                width: 120,
                height: 120,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  // Fallback to icon if image not found
                  return Icon(Icons.restaurant_menu, size: 100, color: cs.primary);
                },
              ),
              const SizedBox(height: 20),
              Text('Welcome Back', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('Sign in to discover today\'s best deals', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600])),
              const SizedBox(height: 28),
              Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _emailController,
                          decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                          validator: (v) => Validators.validateEmail(v),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          validator: (v) => Validators.validateRequired(v, 'Password'),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: (_isLoading || _isGoogleLoading) ? null : _showResetPasswordDialog,
                            child: const Text('Forgot Password?'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: (_isLoading || _isGoogleLoading) ? null : _signIn,
                            child: _isLoading
                                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Text('Log In'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            TextButton(
                              onPressed: (_isLoading || _isGoogleLoading) ? null : () => Navigator.pushReplacementNamed(context, '/signup'),
                              child: const Text('Create account'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Divider
                        Row(
                          children: [
                            Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Text('OR', style: TextStyle(color: Colors.grey[600])),
                            ),
                            Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Google Sign-In Button
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: (_isLoading || _isGoogleLoading) ? null : _signInWithGoogle,
                            icon: _isGoogleLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Image.asset(
                                    'assets/icons/google_logo.png',
                                    height: 20,
                                    width: 20,
                                    errorBuilder: (context, error, stackTrace) {
                                      // Fallback icon if image not found
                                      return const Icon(Icons.login, size: 20);
                                    },
                                  ),
                            label: const Text('Continue with Google'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.grey.shade300),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
