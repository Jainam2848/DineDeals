import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.privacy_tip,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Privacy Policy',
                          style: GoogleFonts.sora(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Last updated: ${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Introduction
            _buildSection(
              context,
              'Introduction',
              'We respect your privacy and are committed to protecting your personal data. This privacy policy explains how we collect, use, and safeguard your information when you use our restaurant coupon application.',
            ),

            // Information We Collect
            _buildSection(
              context,
              'Information We Collect',
              'We collect information that you provide directly to us, including:\n\n'
              '• Account information (name, email address)\n'
              '• Location data (when you enable location services)\n'
              '• Usage data (coupons viewed, redeemed, saved)\n'
              '• Device information (device type, operating system)\n'
              '• Preferences and settings',
            ),

            // How We Use Your Information
            _buildSection(
              context,
              'How We Use Your Information',
              'We use the information we collect to:\n\n'
              '• Provide and improve our services\n'
              '• Personalize your experience\n'
              '• Send you notifications about relevant coupons\n'
              '• Show you nearby restaurants and offers\n'
              '• Analyze usage patterns to enhance the app\n'
              '• Ensure security and prevent fraud',
            ),

            // Data Sharing
            _buildSection(
              context,
              'Data Sharing',
              'We do not sell your personal information. We may share your data with:\n\n'
              '• Restaurant partners (only to facilitate coupon redemptions)\n'
              '• Service providers who help us operate the app\n'
              '• Legal authorities when required by law\n\n'
              'We ensure all partners maintain appropriate security measures.',
            ),

            // Data Security
            _buildSection(
              context,
              'Data Security',
              'We implement industry-standard security measures to protect your data:\n\n'
              '• Encrypted data transmission\n'
              '• Secure authentication\n'
              '• Regular security audits\n'
              '• Access controls and monitoring',
            ),

            // Your Rights
            _buildSection(
              context,
              'Your Rights',
              'You have the right to:\n\n'
              '• Access your personal data\n'
              '• Correct inaccurate information\n'
              '• Delete your account and data\n'
              '• Opt-out of marketing communications\n'
              '• Export your data\n'
              '• Withdraw consent at any time',
            ),

            // Cookies and Tracking
            _buildSection(
              context,
              'Cookies and Tracking',
              'We use cookies and similar technologies to:\n\n'
              '• Remember your preferences\n'
              '• Analyze app performance\n'
              '• Provide personalized content\n\n'
              'You can manage cookie preferences in your device settings.',
            ),

            // Children\'s Privacy
            _buildSection(
              context,
              'Children\'s Privacy',
              'Our app is not intended for users under the age of 13. We do not knowingly collect personal information from children. If you believe we have collected information from a child, please contact us immediately.',
            ),

            // Changes to Privacy Policy
            _buildSection(
              context,
              'Changes to This Policy',
              'We may update this privacy policy from time to time. We will notify you of any significant changes by:\n\n'
              '• Posting the new policy in the app\n'
              '• Sending you a notification\n'
              '• Updating the "Last updated" date',
            ),

            // Contact Information
            _buildSection(
              context,
              'Contact Us',
              'If you have questions about this privacy policy or our data practices, please contact us at:\n\n'
              'Email: privacy@restaurantcoupons.com\n'
              'Address: [Your Company Address]',
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context, String title, String content) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.circle,
                  size: 8,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.sora(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            content,
            style: GoogleFonts.inter(
              fontSize: 15,
              height: 1.6,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

