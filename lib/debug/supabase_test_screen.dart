import 'package:flutter/material.dart';
import '../services/shared/supabase_service.dart';

/// Debug screen for testing Supabase connection
/// This is a development utility and should not be used in production
class SupabaseTestScreen extends StatefulWidget {
  const SupabaseTestScreen({super.key});

  @override
  State<SupabaseTestScreen> createState() => _SupabaseTestScreenState();
}

class _SupabaseTestScreenState extends State<SupabaseTestScreen> {
  String _status = 'Testing connection...';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _testConnection();
  }

  Future<void> _testConnection() async {
    setState(() {
      _isLoading = true;
      _status = 'Testing Supabase connection...';
    });

    try {
      // Test 1: Check if client is initialized
      final client = SupabaseService.client;
      if (!mounted) return;
      setState(() => _status = '✓ Client initialized\n\nTesting auth endpoint...');
      
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return;

      // Test 2: Try to sign up with test credentials
      try {
        final response = await client.auth.signUp(
          email: 'test${DateTime.now().millisecondsSinceEpoch}@test.com',
          password: 'test123456',
        );
        
        if (response.user != null) {
          setState(() => _status = '✅ SUCCESS!\n\nSupabase is working correctly.\n\n'
              'User ID: ${response.user!.id}\n'
              'Email: ${response.user!.email}\n\n'
              'You can now create your real account!');
        } else {
          setState(() => _status = '⚠️ Partial Success\n\nAuth endpoint works but no user created.\n'
              'Check Authentication settings in Supabase.');
        }
      } catch (authError) {
        if (authError.toString().contains('404')) {
          setState(() => _status = '❌ 404 ERROR\n\n'
              'Auth API not found. This usually means:\n\n'
              '1. Supabase project URL is incorrect\n'
              '2. Project is paused\n'
              '3. Auth service is disabled\n\n'
              'URL: https://ayniilyupwdstfsxdbbn.supabase.co\n\n'
              'Error: $authError');
        } else if (authError.toString().contains('User already registered')) {
          setState(() => _status = '✅ SUCCESS!\n\nAuth endpoint is working!\n'
              '(Test user already exists)\n\n'
              'You can now create your account.');
        } else {
          setState(() => _status = '❌ AUTH ERROR\n\n$authError');
        }
      }
      
    } catch (e) {
      setState(() => _status = '❌ CONNECTION ERROR\n\n$e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Supabase Connection Test'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isLoading)
                const CircularProgressIndicator()
              else
                Icon(
                  _status.contains('✅') ? Icons.check_circle : Icons.error,
                  size: 64,
                  color: _status.contains('✅') ? Colors.green : Colors.red,
                ),
              const SizedBox(height: 24),
              Text(
                _status,
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              if (!_isLoading)
                ElevatedButton(
                  onPressed: _testConnection,
                  child: const Text('Test Again'),
                ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: const Text('Back to Signup'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

