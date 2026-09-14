import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../../auth/providers/auth_provider.dart';

class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  bool _isDeleting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleDelete() async {
    if (_passwordCtrl.text.trim().isEmpty) return;
    
    setState(() {
      _isDeleting = true;
      _errorMsg = null;
    });

    try {
      await ref.read(authProvider.notifier).deleteAccount();
      
      if (mounted) {
        // Pop the dialog
        context.pop();
        // Send user to login
        context.go(AppRoutes.login);
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Account successfully deleted.'),
            backgroundColor: context.appColors.primaryContainer,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _errorMsg = ref.read(authProvider).errorMessage ?? 'Failed to delete account';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    
    return AlertDialog(
      backgroundColor: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      scrollable: true,
      title: Text('Delete Account', style: AppTextStyles.titleMd(color: colors.error)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This action is permanent and cannot be undone.',
            style: AppTextStyles.bodyLg(color: colors.onSurface).copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'All your expenses, ledger entries, categories, budgets, subscriptions, and receipts will be permanently wiped.',
            style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          GestureDetector(
            onTap: () => launchUrl(Uri.parse('https://artha-website-devkumar.vercel.app/support')),
            child: Text(
              'If your problem is minor, we can help you. Contact Support.',
              style: AppTextStyles.bodySm(color: colors.primary).copyWith(
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Type \'confirm\' to proceed:',
            style: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _passwordCtrl,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            style: AppTextStyles.bodyLg(color: colors.onSurface),
            decoration: InputDecoration(
              filled: true,
              fillColor: colors.surfaceContainerLowest,
              errorText: _errorMsg,
              border: OutlineInputBorder(
                borderRadius: AppRadius.smAll,
                borderSide: BorderSide(color: colors.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadius.smAll,
                borderSide: BorderSide(color: colors.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadius.smAll,
                borderSide: BorderSide(color: colors.error),
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (_isDeleting)
          const Padding(
            padding: EdgeInsets.only(right: AppSpacing.md),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: AppTextStyles.bodyLg(color: colors.onSurfaceVariant)),
          ),
          TextButton(
            onPressed: _passwordCtrl.text.trim().toLowerCase() != 'confirm' ? null : _handleDelete,
            child: Text('Delete Permanently', 
                style: AppTextStyles.bodyLg(
                  color: _passwordCtrl.text.trim().toLowerCase() != 'confirm'
                    ? colors.onSurfaceVariant.withValues(alpha: 0.5) 
                    : colors.error,
                )),
          ),
        ]
      ],
    );
  }
}
