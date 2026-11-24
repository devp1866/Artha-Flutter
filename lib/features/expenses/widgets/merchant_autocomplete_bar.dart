import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/providers/category_provider.dart';
import '../../tags/models/tag.dart';
import '../providers/expense_provider.dart';

class MerchantSuggestion {
  final String name;
  final String categoryId;
  final List<Tag> tags;
  final int count;

  const MerchantSuggestion({
    required this.name,
    required this.categoryId,
    required this.tags,
    required this.count,
  });
}

/// Horizontal predictive chip strip that presents frequent & matching merchants
/// with their historical category and tags for instant 1-tap logging.
class MerchantAutocompleteBar extends ConsumerWidget {
  final String query;
  final ValueChanged<MerchantSuggestion> onSelected;

  const MerchantAutocompleteBar({
    super.key,
    required this.query,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final allExpenses = ref.watch(allExpensesProvider).valueOrNull ?? [];

    if (allExpenses.isEmpty) return const SizedBox.shrink();

    // Group expenses by cleaned note text to compute merchant frequencies
    final Map<String, _MerchantTracker> trackers = {};
    for (final exp in allExpenses) {
      final note = exp.note?.trim();
      if (note == null || note.isEmpty) continue;
      // Skip automated split summaries or long sentences
      if (note.startsWith('[Split Bill') || note.length > 32) continue;

      final key = note.toLowerCase();
      final tracker = trackers.putIfAbsent(
        key,
        () => _MerchantTracker(name: note, categoryId: exp.categoryId, tags: exp.tags),
      );
      tracker.count++;
      // Bias category towards most recent
      tracker.categoryId = exp.categoryId;
      if (exp.tags.isNotEmpty) tracker.tags = exp.tags;
    }

    final queryClean = query.trim().toLowerCase();

    // Filter and sort suggestions by frequency
    final suggestions = trackers.values
        .where((t) {
          if (queryClean.isEmpty) return true;
          return t.name.toLowerCase().contains(queryClean) &&
              t.name.toLowerCase() != queryClean;
        })
        .map((t) => MerchantSuggestion(
              name: t.name,
              categoryId: t.categoryId,
              tags: t.tags,
              count: t.count,
            ))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    if (suggestions.isEmpty) return const SizedBox.shrink();

    final displayList = suggestions.take(6).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, size: 14, color: colors.primaryContainer),
                const SizedBox(width: 4),
                Text(
                  queryClean.isEmpty ? 'FREQUENT MERCHANTS' : 'MATCHING MERCHANTS',
                  style: AppTextStyles.labelCaps(color: colors.primaryContainer)
                      .copyWith(fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: displayList.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final item = displayList[i];
                final cat = ref.watch(categoryProvider.notifier).byId(item.categoryId);

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: AppRadius.pill,
                    onTap: () {
                      AppHaptics.selectionClick();
                      onSelected(item);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: AppRadius.pill,
                        border: Border.all(
                          color: cat.color.withValues(alpha: 0.35),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cat.color,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            item.name,
                            style: AppTextStyles.bodySm(color: colors.onSurface)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '• ${cat.name}',
                            style: AppTextStyles.bodyXs(
                              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MerchantTracker {
  final String name;
  String categoryId;
  List<Tag> tags;
  int count = 0;

  _MerchantTracker({
    required this.name,
    required this.categoryId,
    required this.tags,
  });
}
