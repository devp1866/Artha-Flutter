part of 'person_detail_screen.dart';

extension _PersonDetailSections on _PersonDetailScreenState {
  Widget _buildHeroHeader({
    required AppColorsExtension colors,
    required Money net,
    required List<LedgerEntry> activeEntries,
    required String currencyCode,
    required Color positiveColor,
    required Color negativeColor,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: colors.cardBorder),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      child: Column(
        children: [
          MonogramAvatar(
            name: widget.personName,
            radius: 38,
            fontSize: 24,
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          InkWell(
            onTap: _editPhoneFromHeader,
            borderRadius: AppRadius.pill,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: AppRadius.pill,
                border: Border.all(color: colors.cardBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.phone_outlined,
                    size: 13,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _storedPhone ?? 'Add phone number',
                    style: AppTextStyles.bodySm(
                      color: _storedPhone != null
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ).copyWith(fontSize: 12),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.edit_rounded,
                    size: 12,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: (net.isPositive ? positiveColor : negativeColor)
                  .withValues(alpha: 0.14),
              borderRadius: AppRadius.pill,
              border: Border.all(
                color: (net.isPositive ? positiveColor : negativeColor)
                    .withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  net.isPositive
                      ? Icons.trending_up_rounded
                      : net.isNegative
                          ? Icons.trending_down_rounded
                          : Icons.check_circle_outline_rounded,
                  size: 14,
                  color: net.isPositive
                      ? positiveColor
                      : net.isNegative
                          ? negativeColor
                          : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  net.isPositive
                      ? '${widget.personName} owes you'
                      : net.isNegative
                          ? 'You owe ${widget.personName}'
                          : 'All settled up',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: net.isPositive
                        ? positiveColor
                        : net.isNegative
                            ? negativeColor
                            : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            net.isZero
                ? formatCurrency(Money.zero, currencyCode)
                : '${net.isPositive ? '+' : '-'}${formatCurrency(net.abs(), currencyCode)}',
            style: AppTextStyles.displayLg(
              color: net.isPositive
                  ? positiveColor
                  : net.isNegative
                      ? negativeColor
                      : colors.onSurface,
            ).copyWith(
              fontSize: 38,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _QuickActionPill(
                icon: Icons.phone_rounded,
                label: 'Call',
                onTap: _makeCall,
              ),
              _QuickActionPill(
                icon: Icons.message_rounded,
                label: 'SMS',
                onTap: _sendSms,
              ),
              _QuickActionPill(
                icon: Icons.chat_bubble_rounded,
                label: 'WhatsApp',
                color: const Color(0xFF25D366),
                onTap: () => _openWhatsAppReminder(activeEntries, net),
              ),
              _QuickActionPill(
                icon: Icons.share_outlined,
                label: 'Statement',
                onTap: () => _shareSummary(activeEntries, net),
              ),
              if (net.isNegative)
                _QuickActionPill(
                  icon: Icons.qr_code_scanner_rounded,
                  label: 'Pay via UPI',
                  color: negativeColor,
                  onTap: () => _launchPayViaUpi(net.abs()),
                ),
              if (net.isPositive)
                _QuickActionPill(
                  icon: Icons.qr_code_rounded,
                  label: 'Receive QR',
                  color: positiveColor,
                  onTap: () => _showReceiveQrModal(activeEntries, net),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistorySection({
    required AppColorsExtension colors,
    required List<LedgerEntry> allEntries,
    required List<LedgerEntry> sorted,
    required String currencyCode,
    required Color positiveColor,
    required Color negativeColor,
  }) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Transaction History',
                style: AppTextStyles.bodyLg(color: colors.onSurface)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '${allEntries.length} ${allEntries.length == 1 ? 'entry' : 'entries'}',
                style: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final f in const ['All', 'Gave', 'Received', 'Unsettled'])
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: InkWell(
                      onTap: () {
                        AppHaptics.selectionClick();
                        _rebuild(() => _entryFilter = f);
                      },
                      borderRadius: AppRadius.pill,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs + 1,
                        ),
                        decoration: BoxDecoration(
                          color: _entryFilter == f
                              ? colors.secondaryContainer
                                  .withValues(alpha: 0.16)
                              : colors.surfaceContainerHigh,
                          borderRadius: AppRadius.pill,
                          border: Border.all(
                            color: _entryFilter == f
                                ? colors.secondaryContainer
                                : colors.cardBorder,
                          ),
                        ),
                        child: Text(
                          f,
                          style: AppTextStyles.bodySm(
                            color: _entryFilter == f
                                ? colors.secondaryContainer
                                : colors.onSurfaceVariant,
                          ).copyWith(
                            fontWeight: _entryFilter == f
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (sorted.isEmpty)
            _EmptyHistory()
          else
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: AppRadius.lgAll,
                border: Border.all(color: colors.cardBorder),
              ),
              child: ClipRRect(
                borderRadius: AppRadius.lgAll,
                child: Column(
                  children: List.generate(sorted.length, (i) {
                    final entry = sorted[i];
                    final isLast = i == sorted.length - 1;
                    return Column(
                      children: [
                        Dismissible(
                          key: ValueKey(entry.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: colors.errorContainer,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: Icon(
                              Icons.delete_outline,
                              color: colors.onErrorContainer,
                            ),
                          ),
                          confirmDismiss: (_) async {
                            _deleteEntry(entry);
                            return false;
                          },
                          child: _EntryRow(
                            entry: entry,
                            currencyCode: currencyCode,
                            positiveColor: positiveColor,
                            negativeColor: negativeColor,
                            onTap: () => context.push(
                              '${AppRoutes.ledgerAddEntry}?personId=${widget.personId}',
                              extra: entry,
                            ),
                            onSettle: () => _toggleSettleEntry(entry),
                            onDelete: () => _deleteEntry(entry),
                          ),
                        ),
                        if (!isLast)
                          Divider(
                            height: 1,
                            indent: AppSpacing.md,
                            endIndent: AppSpacing.md,
                            color:
                                colors.outlineVariant.withValues(alpha: 0.25),
                          ),
                      ],
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBottomActionBar({
    required AppColorsExtension colors,
    required bool hasUnsettled,
    required List<LedgerEntry> activeEntries,
    required Money net,
  }) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow.withValues(alpha: 0.92),
              border: Border(
                top: BorderSide(color: colors.cardBorder),
              ),
            ),
            padding: EdgeInsets.only(
              top: AppSpacing.md,
              left: AppSpacing.md,
              right: AppSpacing.md,
              bottom: MediaQuery.of(context).padding.bottom + AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      AppHaptics.lightImpact();
                      context.push(
                        '${AppRoutes.ledgerAddEntry}?personId=${widget.personId}',
                      );
                    },
                    icon: Icon(
                      Icons.add_rounded,
                      color: colors.onSurface,
                      size: 20,
                    ),
                    label: Text(
                      'Add Entry',
                      style: AppTextStyles.bodyLg(color: colors.onSurface),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md - 2,
                      ),
                      side: BorderSide(color: colors.outlineVariant),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.lgAll,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: hasUnsettled && !_isSettlingAll
                        ? () => _showRecordPaymentSheet(activeEntries, net)
                        : null,
                    icon: _isSettlingAll
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.payment_rounded, size: 18),
                    label: Text(
                      hasUnsettled ? 'Record Payment' : 'All Settled',
                      style: AppTextStyles.bodyLg(
                        color: hasUnsettled
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: hasUnsettled
                          ? colors.secondaryContainer
                          : colors.surfaceContainerHigh,
                      disabledBackgroundColor: colors.surfaceContainerHigh,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md - 2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.lgAll,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
