part of 'add_expense_screen.dart';

class _TagsSection extends ConsumerStatefulWidget {
  final List<Tag> selectedTags;
  final ValueChanged<List<Tag>> onTagsChanged;

  const _TagsSection({required this.selectedTags, required this.onTagsChanged});

  @override
  ConsumerState<_TagsSection> createState() => _TagsSectionState();
}

class _TagsSectionState extends ConsumerState<_TagsSection> {
  final _newTagCtrl = TextEditingController();

  @override
  void dispose() {
    _newTagCtrl.dispose();
    super.dispose();
  }

  void _addTag(Tag tag) {
    AppHaptics.lightImpact();
    if (!widget.selectedTags.contains(tag)) {
      widget.onTagsChanged([...widget.selectedTags, tag]);
    }
  }

  void _removeTag(Tag tag) {
    AppHaptics.lightImpact();
    widget.onTagsChanged(
      widget.selectedTags.where((t) => t.id != tag.id).toList(),
    );
  }

  Future<void> _createNewTag() async {
    final text = _newTagCtrl.text.trim();
    if (text.isEmpty) return;

    _newTagCtrl.clear();
    final newTag = await ref.read(tagsProvider.notifier).addTag(text);
    _addTag(newTag);
  }

  Future<void> _confirmDeleteTag(Tag tag) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.appColors.surfaceContainerHigh,
        title: Text(
          'Delete Tag?',
          style: AppTextStyles.titleMd(color: context.appColors.onSurface),
        ),
        content: Text(
          'Are you sure you want to permanently delete the "${tag.name}" tag? It will be removed from all history.',
          style: AppTextStyles.bodyLg(
            color: context.appColors.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: AppTextStyles.labelCaps(color: context.appColors.primary),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.appColors.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Delete',
              style: AppTextStyles.labelCaps(color: context.appColors.onError),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      await ref.read(tagsProvider.notifier).deleteTag(tag.id);
      if (widget.selectedTags.contains(tag)) {
        _removeTag(tag);
      }
      ref.read(expenseDataVersionProvider.notifier).state++;
      ref.invalidate(monthlyExpensesProvider);
      ref.invalidate(allExpensesProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allTagsAsync = ref.watch(tagsProvider);

    return Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: context.appColors.cardBorder),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tags',
            style: AppTextStyles.titleMd(color: context.appColors.onSurface),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: widget.selectedTags.map((tag) {
              return Chip(
                label: Text(tag.name),
                onDeleted: () => _removeTag(tag),
                backgroundColor:
                    context.appColors.primaryContainer.withValues(alpha: 0.3),
                deleteIconColor: context.appColors.primary,
                labelStyle:
                    AppTextStyles.labelCaps(color: context.appColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.pill,
                  side: BorderSide(color: context.appColors.primaryContainer),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.sm),
          allTagsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (allTags) {
              final unselectedTags = allTags
                  .where((t) => !widget.selectedTags.contains(t))
                  .toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (allTags.isEmpty && widget.selectedTags.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(
                        'No tags yet. Add tags to categorize your expenses further.',
                        style: AppTextStyles.bodySm(
                          color: context.appColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (unselectedTags.isNotEmpty) ...[
                    Text(
                      'Long-press a tag to delete it permanently',
                      style: AppTextStyles.bodySm(
                        color: context.appColors.onSurfaceVariant
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: unselectedTags.map((tag) {
                        return GestureDetector(
                          onLongPress: () => _confirmDeleteTag(tag),
                          child: ActionChip(
                            label: Text(tag.name),
                            onPressed: () => _addTag(tag),
                            backgroundColor:
                                context.appColors.surfaceContainerLowest,
                            labelStyle: AppTextStyles.labelCaps(
                              color: context.appColors.onSurfaceVariant,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.pill,
                              side: BorderSide(
                                color: context.appColors.outlineVariant,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newTagCtrl,
                          style: AppTextStyles.bodySm(
                            color: context.appColors.onSurface,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Add new tag...',
                            hintStyle: AppTextStyles.bodySm(
                              color: context.appColors.onSurfaceVariant
                                  .withValues(alpha: 0.5),
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.pill,
                              borderSide: BorderSide(
                                color: context.appColors.outlineVariant,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: AppRadius.pill,
                              borderSide: BorderSide(
                                color: context.appColors.outlineVariant,
                              ),
                            ),
                          ),
                          onSubmitted: (_) => _createNewTag(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton(
                        tooltip: 'Add tag',
                        icon: Icon(
                          Icons.add_rounded,
                          color: context.appColors.primary,
                        ),
                        onPressed: _createNewTag,
                        style: IconButton.styleFrom(
                          backgroundColor: context.appColors.primaryContainer,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
