import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/shared/terms_service.dart';
import '../../utils/error_message_helper.dart';

/// A reusable dialog for Terms of Service approval
/// Returns true if user approves, false if cancelled
class TermsApprovalDialog extends StatefulWidget {
  final bool isRequired; // If true, user must approve to continue
  final String? title;
  final String? message;

  const TermsApprovalDialog({
    super.key,
    this.isRequired = true,
    this.title,
    this.message,
  });

  /// Show the terms approval dialog
  /// Returns true if approved, false if cancelled
  static Future<bool> show(
    BuildContext context, {
    bool isRequired = true,
    String? title,
    String? message,
  }) async {
    return await showDialog<bool>(
      context: context,
      barrierDismissible: !isRequired,
      builder: (context) => TermsApprovalDialog(
        isRequired: isRequired,
        title: title,
        message: message,
      ),
    ) ?? false;
  }

  @override
  State<TermsApprovalDialog> createState() => _TermsApprovalDialogState();
}

class _TermsApprovalDialogState extends State<TermsApprovalDialog> {
  bool _hasScrolledToBottom = false;
  final ScrollController _scrollController = ScrollController();
  bool _isApproving = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final maxScroll = _scrollController.position.maxScrollExtent;
      final currentScroll = _scrollController.position.pixels;
      final threshold = maxScroll - 200; // 200px before bottom

      if (currentScroll >= threshold && !_hasScrolledToBottom) {
        setState(() {
          _hasScrolledToBottom = true;
        });
      }
    }
  }

  Future<void> _approveAndClose() async {
    setState(() => _isApproving = true);
    try {
      await TermsService.approveTerms();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isApproving = false);
        final errorMessage = ErrorMessageHelper.getUserFriendlyMessage(e, 'approving terms');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        // If required, prevent closing without approval
        if (widget.isRequired) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('You must accept the Terms of Service to continue'),
              duration: Duration(seconds: 2),
            ),
          );
          return false;
        }
        return true;
      },
      child: Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Container(
          constraints: const BoxConstraints(maxHeight: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.primary.withValues(alpha: 0.8),
                    ],
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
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
                        Icons.description,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title ?? 'Terms of Service',
                            style: GoogleFonts.sora(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.message ?? 'Please read and accept to continue',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Content
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSection(
                        context,
                        '1. Acceptance of Terms',
                        'By accessing and using this restaurant coupon application, you accept and agree to be bound by the terms and provision of this agreement. If you do not agree to these terms, please do not use our service.',
                      ),
                      _buildSection(
                        context,
                        '2. Use License',
                        'Permission is granted to temporarily download one copy of the materials on our app for personal, non-commercial transitory viewing only. This is the grant of a license, not a transfer of title, and under this license you may not modify or copy the materials, use them for commercial purposes, or attempt to reverse engineer any software.',
                      ),
                      _buildSection(
                        context,
                        '3. User Accounts',
                        'To use certain features of our service, you must register for an account. You agree to provide accurate and complete information, maintain the security of your account credentials, accept responsibility for all activities under your account, and notify us immediately of any unauthorized access.',
                      ),
                      _buildSection(
                        context,
                        '4. Coupon Usage',
                        'Coupons are subject to specific terms and expiration dates. Each coupon cannot be transferred or sold. We reserve the right to modify or cancel coupons, and coupons are subject to availability. Restaurant partners may have additional restrictions.',
                      ),
                      _buildSection(
                        context,
                        '5. Prohibited Activities',
                        'You agree not to use the service for any illegal purpose, attempt to gain unauthorized access to the system, interfere with or disrupt the service, collect user information without consent, use automated systems to access the service, or impersonate any person or entity.',
                      ),
                      _buildSection(
                        context,
                        '6. Intellectual Property',
                        'The service and its original content, features, and functionality are owned by us and are protected by international copyright, trademark, patent, trade secret, and other intellectual property laws.',
                      ),
                      _buildSection(
                        context,
                        '7. Disclaimer',
                        'The materials on our app are provided on an "as is" basis. We make no warranties, expressed or implied, and hereby disclaim and negate all other warranties including, without limitation, implied warranties or conditions of merchantability, fitness for a particular purpose, or non-infringement of intellectual property.',
                      ),
                      _buildSection(
                        context,
                        '8. Limitations',
                        'In no event shall we or our suppliers be liable for any damages (including, without limitation, damages for loss of data or profit, or due to business interruption) arising out of the use or inability to use the materials on our app.',
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),

              // Footer with approval button
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  border: Border(
                    top: BorderSide(color: Colors.grey.shade200),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_hasScrolledToBottom)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Colors.orange.shade700,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Please scroll to the bottom to review all terms',
                                style: TextStyle(
                                  color: Colors.orange.shade700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: (_hasScrolledToBottom && !_isApproving)
                            ? _approveAndClose
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        child: _isApproving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.check_circle, size: 18),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'I Agree to the Terms',
                                        style: GoogleFonts.sora(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    if (!widget.isRequired) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context, String title, String content) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.circle,
                  size: 6,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.sora(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            content,
            style: GoogleFonts.inter(
              fontSize: 14,
              height: 1.5,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

