import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/currency_provider.dart';
import '../../../core/providers/privacy_provider.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../analytics/providers/budget_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../expenses/providers/expense_provider.dart';
import '../../ledger/providers/ledger_provider.dart';
import '../../settings/providers/recurring_expense_provider.dart';
import '../../subscriptions/providers/subscription_provider.dart';
import '../models/insight_data.dart';
import '../providers/gemini_service.dart';
import '../services/ask_artha_engine.dart';

class _ChatMessage {
  final bool isUser;
  final String text;
  final String? secondaryCommentary;
  final bool isGuardrailWarning;
  final String? sourceLabel;

  const _ChatMessage({
    required this.isUser,
    required this.text,
    this.secondaryCommentary,
    this.isGuardrailWarning = false,
    this.sourceLabel,
  });
}

Future<void> showAskArthaSheet(
  BuildContext context, {
  required DateTime selectedMonth,
  required InsightData insight,
  String? initialPrompt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.appColors.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _AskArthaSheetBody(
      selectedMonth: selectedMonth,
      insight: insight,
      initialPrompt: initialPrompt,
    ),
  );
}

class _AskArthaSheetBody extends ConsumerStatefulWidget {
  final DateTime selectedMonth;
  final InsightData insight;
  final String? initialPrompt;

  const _AskArthaSheetBody({
    required this.selectedMonth,
    required this.insight,
    this.initialPrompt,
  });

  @override
  ConsumerState<_AskArthaSheetBody> createState() =>
      _AskArthaSheetBodyState();
}

class _AskArthaSheetBodyState extends ConsumerState<_AskArthaSheetBody> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isThinking = false;

  static const _starterPrompts = [
    'Where did my money go?',
    'How much budget is left?',
    'Compare this month vs last month',
    'What are my upcoming bills?',
    'How is my health score?',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialPrompt != null &&
        widget.initialPrompt!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _submitQuery(widget.initialPrompt!);
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _submitQuery(String raw) async {
    final query = raw.trim();
    if (query.isEmpty || _isThinking) return;

    _ctrl.clear();
    AppHaptics.selectionClick();
    setState(() {
      _messages.add(_ChatMessage(isUser: true, text: query));
      _isThinking = true;
    });
    _scrollToBottom();

    final isMasked = ref.read(privacyModeProvider);
    if (isMasked) {
      setState(() {
        _isThinking = false;
        _messages.add(
          const _ChatMessage(
            isUser: false,
            text:
                'Privacy Mode is active — disable Privacy Masking briefly to inspect exact currency amounts in Ask Artha.',
            isGuardrailWarning: true,
            sourceLabel: 'Privacy Guard',
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    final allExpenses = ref.read(allExpensesProvider).valueOrNull ?? const [];
    final budgets = ref.read(monthlyBudgetsProvider).valueOrNull ?? const [];
    final subs = ref.read(subscriptionsProvider).valueOrNull ?? const [];
    final recurring =
        ref.read(recurringExpensesProvider).valueOrNull ?? const [];
    final ledgerPeople = ref.read(ledgerPeopleProvider).valueOrNull ?? const [];
    final categories = ref.read(categoryProvider);
    final currencyCode = ref.read(currencyProvider);

    final resolution = AskArthaSolver.solve(
      query: query,
      referenceMonth: widget.selectedMonth,
      allExpenses: allExpenses,
      budgets: budgets,
      subscriptions: subs,
      recurringExpenses: recurring,
      ledgerPeople: ledgerPeople,
      categories: categories,
      insight: widget.insight,
      currencyCode: currencyCode,
    );

    if (resolution.isGuardrailBlocked) {
      if (!mounted) return;
      setState(() {
        _isThinking = false;
        _messages.add(
          _ChatMessage(
            isUser: false,
            text: resolution.text,
            isGuardrailWarning: true,
            sourceLabel: 'Scope Guardrail',
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    String? commentary;
    final isAiOptedIn = ref.read(aiInsightsOptInProvider);
    if (resolution.allowGeminiEnrichment && isAiOptedIn) {
      commentary = await ref.read(geminiServiceProvider).askArthaCommentary(
            question: query,
            deterministicAnswer: resolution.text,
            metrics: resolution.anonymizedMetrics,
          );
    }

    if (!mounted) return;
    setState(() {
      _isThinking = false;
      _messages.add(
        _ChatMessage(
          isUser: false,
          text: resolution.text,
          secondaryCommentary:
              (commentary != null && commentary != resolution.text)
                  ? commentary
                  : null,
          sourceLabel: commentary != null ? 'Artha AI' : 'On-device',
        ),
      );
    });
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (context, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: colors.outlineVariant,
                        borderRadius: AppRadius.pill,
                      ),
                    ),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                              colors.primary.withValues(alpha: 0.14),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ask Artha',
                                style:
                                    AppTextStyles.titleMd(color: colors.onSurface),
                              ),
                              Text(
                                'Direct figures • On-device fallback • Unrelated queries blocked',
                                style: AppTextStyles.bodyXs(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              Expanded(
                child: _messages.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        children: [
                          Text(
                            'Ask about your spend, budgets, bills, or ledger:',
                            style: AppTextStyles.bodyMd(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _starterPrompts.map((p) {
                              return ActionChip(
                                label: Text(p),
                                onPressed: () => _submitQuery(p),
                              );
                            }).toList(),
                          ),
                        ],
                      )
                    : ListView.separated(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: _messages.length + (_isThinking ? 1 : 0),
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          if (_isThinking && index == _messages.length) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainer,
                                  borderRadius: AppRadius.lgAll,
                                ),
                                child: Text(
                                  'Calculating figures...',
                                  style: AppTextStyles.bodySm(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            );
                          }

                          final msg = _messages[index];
                          if (msg.isUser) {
                            return Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.78,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: AppRadius.lgAll,
                                ),
                                child: Text(
                                  msg.text,
                                  style: AppTextStyles.bodyMd(
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            );
                          }

                          final isWarn = msg.isGuardrailWarning;
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.88,
                              ),
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: isWarn
                                    ? Colors.amber.shade700.withValues(alpha: 0.1)
                                    : colors.surfaceContainer,
                                borderRadius: AppRadius.lgAll,
                                border: Border.all(
                                  color: isWarn
                                      ? Colors.amber.shade700
                                          .withValues(alpha: 0.45)
                                      : colors.cardBorder,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (isWarn) ...[
                                        Icon(
                                          Icons.gpp_maybe_outlined,
                                          size: 16,
                                          color: Colors.amber.shade700,
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        msg.sourceLabel ?? 'On-device',
                                        style: AppTextStyles.labelCaps(
                                          color: isWarn
                                              ? Colors.amber.shade700
                                              : colors.primary,
                                        ),
                                      ),
                                      const Spacer(),
                                      InkWell(
                                        onTap: () {
                                          Clipboard.setData(
                                            ClipboardData(text: msg.text),
                                          );
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text('Copied'),
                                              duration: Duration(seconds: 1),
                                            ),
                                          );
                                        },
                                        child: Icon(
                                          Icons.copy_rounded,
                                          size: 15,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    msg.text,
                                    style: AppTextStyles.bodyMd(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  if (msg.secondaryCommentary != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      msg.secondaryCommentary!,
                                      style: AppTextStyles.bodySm(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),

              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _submitQuery,
                          decoration: InputDecoration(
                            hintText: 'Ask about spend, budget, bills...',
                            filled: true,
                            fillColor: colors.surfaceContainer,
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.pill,
                              borderSide: BorderSide(color: colors.cardBorder),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed:
                            _isThinking ? null : () => _submitQuery(_ctrl.text),
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Compact launcher card on Insights Overview tab.
class AskArthaLauncherCard extends StatelessWidget {
  final VoidCallback onOpen;
  final void Function(String presetQuery) onQuickPrompt;

  const AskArthaLauncherCard({
    super.key,
    required this.onOpen,
    required this.onQuickPrompt,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: colors.primary.withValues(alpha: 0.28)),
      ),
      child: InkWell(
        borderRadius: AppRadius.lgAll,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: colors.primary.withValues(alpha: 0.14),
                    child: Icon(
                      Icons.forum_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ask Artha',
                          style: AppTextStyles.titleMd(color: colors.onSurface),
                        ),
                        Text(
                          'Instant answers from your spend, budgets & bills',
                          style: AppTextStyles.bodyXs(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.primary),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('Where did my money go?'),
                    onPressed: () => onQuickPrompt('Where did my money go?'),
                  ),
                  ActionChip(
                    label: const Text('Budget remaining?'),
                    onPressed: () => onQuickPrompt('How much budget is left?'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
