import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/shared/supabase_service.dart';
import '../../services/shared/terms_service.dart';
import '../../core/utils/validators.dart';
import '../../../models/user_type.dart';
import '../../../widgets/shared/terms_approval_dialog.dart';
import '../../utils/error_message_helper.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  UserType _selectedAccountType = UserType.user;
  double _passwordStrength = 0;

  @override
  void initState() {
    super.initState();
    debugPrint('🔄 [SIGNUP_SCREEN] initState called');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  void _computePasswordStrength(String value) {
    final lengthScore = (value.length >= 12) ? 0.4 : (value.length >= 8 ? 0.2 : 0);
    final varietyScore = [
      RegExp(r'[A-Z]'),
      RegExp(r'[a-z]'),
      RegExp(r'\d'),
      RegExp(r'[!@#\$%^&*(),.?":{}|<>]')
    ].where((r) => r.hasMatch(value)).length * 0.15;
    setState(() {
      _passwordStrength = (lengthScore + varietyScore).clamp(0, 1);
    });
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);

    try {
      debugPrint('🔐 Attempting Google sign-in...');
      
      final success = await SupabaseService.signInWithGoogle();
      
      if (!success) {
        debugPrint('⚠️ Google sign-in was canceled or failed');
        if (mounted) {
          setState(() => _isLoading = false);
        }
        return;
      }

      debugPrint('✅ Google sign-in initiated successfully');
      // The OAuth flow will complete via deep link, and AuthChecker will handle navigation
      // We don't navigate here because the user will be redirected back to the app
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
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      debugPrint('🔐 Attempting signup with email: ${_emailController.text.trim()}');
      debugPrint('📋 Selected account type: ${_selectedAccountType.value}');
      
      final response = await SupabaseService.signUpWithEmail(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        userType: _selectedAccountType,
        metadata: {
          'full_name': _nameController.text.trim(),
        },
      );

      debugPrint('Signup response received: ${response.user?.id}');

      if (mounted) {
        // Check if user needs email confirmation
        if (response.user != null && response.session == null) {
          // Email confirmation required
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Account created! Please check your email to verify.'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 5),
            ),
          );
          Navigator.pushReplacementNamed(context, '/login');
        } else if (response.user != null && response.session != null) {
          // Auto-confirmed, user is logged in - show terms approval dialog
          setState(() => _isLoading = false);
          
          // Check if user has already approved terms
          final hasApproved = await TermsService.hasApprovedTerms();
          debugPrint('📋 Terms approval status: $hasApproved');
          
          // If not approved, show terms approval dialog (required)
          if (!hasApproved) {
            debugPrint('📋 Showing Terms of Service approval dialog...');
            final approved = await TermsApprovalDialog.show(
              context,
              isRequired: true,
              title: 'Accept Terms of Service',
              message: 'Please accept our Terms of Service to continue',
            );
            
            debugPrint('📋 Terms approval result: $approved');
            
            if (!approved) {
              // User didn't approve - sign them out and go to login
              debugPrint('📋 User did not approve terms, signing out...');
              await SupabaseService.signOut();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('You must accept the Terms of Service to use the app.'),
                    backgroundColor: Colors.orange,
                    duration: Duration(seconds: 4),
                  ),
                );
                Navigator.pushReplacementNamed(context, '/login');
              }
              return;
            }
            
            debugPrint('✅ Terms approved successfully');
          } else {
            debugPrint('✅ Terms already approved');
          }
          
          // Terms approved, proceed to app
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Account created successfully!'),
                backgroundColor: Colors.green,
              ),
            );
            // Navigate to root and let AuthChecker handle routing based on user type
            Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
          }
          return;
        }
        
        Navigator.pushReplacementNamed(context, '/login');
      }
    } catch (e) {
      if (mounted) {
        String errorMessage;
        
        // Parse specific error messages
        if (e.toString().contains('404')) {
          errorMessage = 'Configuration error. Please check Supabase settings:\n'
              '1. Go to Authentication > Providers\n'
              '2. Ensure Email provider is enabled\n'
              '3. Disable "Confirm email" for testing';
        } else if (e.toString().contains('User already registered')) {
          errorMessage = 'This email is already registered. Please login instead.';
        } else if (e.toString().contains('Invalid email')) {
          errorMessage = 'Please enter a valid email address';
        } else {
          errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'creating your account');
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('🔄 [SIGNUP_SCREEN] build called - _isLoading: $_isLoading');
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hero
                  Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.restaurant_menu, size: 56, color: cs.primary),
                      ),
                      const SizedBox(height: 16),
                      Text('Create Your Account',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('Join to discover and save great restaurant deals',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600])),
                    ],
                  ),
                  const SizedBox(height: 28),
                  // Card container
                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            // Account type row (reuse existing builder)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Account Type',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: _buildAccountTypeCard(context, UserType.user, Icons.person_outline, 'User', 'Browse & redeem')),
                                const SizedBox(width: 12),
                                Expanded(child: _buildAccountTypeCard(context, UserType.restaurant, Icons.storefront, 'Restaurant', 'Manage coupons')),
                              ],
                            ),
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _nameController,
                              decoration: const InputDecoration(labelText: 'Full Name', prefixIcon: Icon(Icons.person)),
                              validator: (v) => Validators.validateRequired(v, 'Name'),
                              enabled: !_isLoading,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _emailController,
                              decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email)),
                              validator: (v) => Validators.validateEmail(v),
                              keyboardType: TextInputType.emailAddress,
                              enabled: !_isLoading,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              onChanged: _computePasswordStrength,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                ),
                              ),
                              validator: (v) => Validators.validatePassword(v),
                              enabled: !_isLoading,
                            ),
                            const SizedBox(height: 8),
                            // Strength bar
                            LinearProgressIndicator(
                              value: _passwordStrength,
                              minHeight: 6,
                              backgroundColor: Colors.grey.shade200,
                              color: _passwordStrength < 0.4
                                  ? Colors.red
                                  : _passwordStrength < 0.7
                                      ? Colors.orange
                                      : Colors.green,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _confirmPasswordController,
                              obscureText: _obscureConfirmPassword,
                              decoration: InputDecoration(
                                labelText: 'Confirm Password',
                                prefixIcon: const Icon(Icons.check),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscureConfirmPassword ? Icons.visibility : Icons.visibility_off),
                                  onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                                ),
                              ),
                              validator: _validateConfirmPassword,
                              enabled: !_isLoading,
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _isLoading ? null : _signUp,
                                child: _isLoading
                                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Text('Create Account'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: _isLoading
                                  ? null
                                  : () => Navigator.pushReplacementNamed(context, '/login'),
                              child: const Text('Already have an account? Log in'),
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
                                onPressed: _isLoading ? null : _signInWithGoogle,
                                icon: _isLoading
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
            if (_isLoading)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.15),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountTypeCard(
    BuildContext context,
    UserType type,
    IconData icon,
    String title,
    String subtitle,
  ) {
    final isSelected = _selectedAccountType == type;
    return InkWell(
      onTap: () {
        setState(() {
          _selectedAccountType = type;
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
          color: isSelected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.05)
              : Colors.transparent,
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 32,
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.grey.shade600,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Colors.grey.shade800,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
                    fontSize: 11,
                  ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
