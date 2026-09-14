import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class InfoTooltipButton extends StatelessWidget {
  final String text;
  final String? title;

  const InfoTooltipButton({
    super.key,
    required this.text,
    this.title,
  });

  void _showInfo(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surfaceContainerLow,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            top: AppSpacing.xl,
            bottom: MediaQuery.of(ctx).padding.bottom + AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: context.appColors.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      title ?? 'Information',
                      style: AppTextStyles.titleMd(color: context.appColors.onSurface),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                text,
                style: AppTextStyles.bodyLg(color: context.appColors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.info_outline_rounded, color: context.appColors.onSurfaceVariant, size: 20),
      tooltip: 'More info',
      onPressed: () => _showInfo(context),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      splashRadius: 20,
    );
  }
}
