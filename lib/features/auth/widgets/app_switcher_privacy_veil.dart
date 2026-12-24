import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Overlays a frosted glass privacy veil whenever the application is inactive
/// or backgrounded, preventing the iOS App Switcher and Android Recent Apps
/// carousel from capturing snapshots that expose sensitive financial data.
class AppSwitcherPrivacyVeil extends StatefulWidget {
  final Widget child;

  const AppSwitcherPrivacyVeil({super.key, required this.child});

  @override
  State<AppSwitcherPrivacyVeil> createState() => _AppSwitcherPrivacyVeilState();
}

class _AppSwitcherPrivacyVeilState extends State<AppSwitcherPrivacyVeil>
    with WidgetsBindingObserver {
  bool _isVeiled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only iOS needs veiling on transient `inactive` (App Switcher snapshots).
    // On Android, dialogs and BiometricPrompt trigger `inactive`, which causes
    // full-screen blur flashing; `paused`/`hidden` covers Android Recent Apps.
    final isIosInactive = defaultTargetPlatform == TargetPlatform.iOS &&
        state == AppLifecycleState.inactive;
    if (isIosInactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!_isVeiled) {
        setState(() => _isVeiled = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_isVeiled) {
        setState(() => _isVeiled = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final veilColor = isDark
        ? const Color(0xFF0F0E17).withValues(alpha: 0.94)
        : const Color(0xFFF8F9FA).withValues(alpha: 0.94);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_isVeiled)
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: Container(
                    color: veilColor,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: context.appColors.primaryContainer
                                  .withValues(alpha: 0.15),
                              border: Border.all(
                                color: context.appColors.primaryContainer
                                    .withValues(alpha: 0.4),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              Icons.shield_rounded,
                              size: 34,
                              color: context.appColors.primaryContainer,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'Artha',
                            style: AppTextStyles.titleLg(
                              color: context.appColors.onSurface,
                            ).copyWith(
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Financial Privacy Shield Active',
                            style: AppTextStyles.labelCaps(
                              color: context.appColors.onSurfaceVariant,
                            ).copyWith(
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
