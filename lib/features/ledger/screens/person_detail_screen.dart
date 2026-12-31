import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/currency_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../widgets/monogram_avatar.dart';
import 'widgets/whatsapp_reminder_sheet.dart';
import '../../../core/services/app_haptics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/router/app_router.dart';
import '../models/ledger_entry.dart';
import '../providers/ledger_provider.dart';
import '../providers/split_reimbursement_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/motion/smooth_state_switcher.dart';
import '../../../core/widgets/shimmer_box.dart';

part 'person_detail_actions.dart';
part 'person_detail_contact_sheets.dart';
part 'person_detail_payment_sheet.dart';
part 'person_detail_sections.dart';
part 'person_detail_widgets.dart';

class PersonDetailScreen extends ConsumerStatefulWidget {
  final String personId;
  final String personName;
  final String personEmoji;

  const PersonDetailScreen({
    super.key,
    required this.personId,
    required this.personName,
    required this.personEmoji,
  });

  @override
  ConsumerState<PersonDetailScreen> createState() =>
      _PersonDetailScreenState();
}

class _PersonDetailScreenState extends ConsumerState<PersonDetailScreen> {
  bool _isSettlingAll = false;
  bool _isProcessing = false;
  String _entryFilter = 'All';
  String? _storedPhone;
  String? _storedContactUpi;
  String? _myUpiId;

  @override
  void initState() {
    super.initState();
    _loadContactMeta();
  }

  void _rebuild(VoidCallback fn) {
    setState(fn);
  }

  void _loadContactMeta() {
    final prefs = ref.read(sharedPreferencesProvider);
    final phone = prefs.getString('ledger_phone_${widget.personId}');
    final contactUpi = prefs.getString('ledger_upi_${widget.personId}');
    final myUpi = prefs.getString('my_upi_id');
    _storedPhone =
        (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null;
    _storedContactUpi = (contactUpi != null && contactUpi.trim().isNotEmpty)
        ? contactUpi.trim()
        : null;
    _myUpiId =
        (myUpi != null && myUpi.trim().isNotEmpty) ? myUpi.trim() : null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entriesAsync = ref.watch(ledgerEntriesProvider(widget.personId));
    final currencyCode = ref.watch(currencyProvider);

    final positiveColor = colors.secondaryContainer; // teal — they owe me
    final negativeColor = colors.error; // red/coral — I owe them

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainerLow,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: colors.onSurface,
            size: 20,
          ),
          tooltip: 'Back to Ledger',
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.personName,
          style: AppTextStyles.titleMd(color: colors.onSurface),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.share_rounded, color: colors.onSurface),
            tooltip: 'Share Summary',
            onPressed: () {
              final entries = entriesAsync.value ?? [];
              final active = entries.where((e) => !e.isSettled).toList();
              Money net = Money.zero;
              for (final e in active) {
                net += e.direction == LedgerDirection.owedToMe
                    ? e.amount
                    : -e.amount;
              }
              _shareSummary(active, net);
            },
          ),
          IconButton(
            icon: Icon(Icons.more_vert_rounded, color: colors.onSurface),
            tooltip: 'More options',
            onPressed: () {
              final entries = entriesAsync.value ?? [];
              Money net = Money.zero;
              for (final e in entries.where((e) => !e.isSettled)) {
                net += e.direction == LedgerDirection.owedToMe
                    ? e.amount
                    : -e.amount;
              }
              _showPersonOptions(context, ref, net);
            },
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SmoothStateSwitcher(
        alignment: Alignment.topCenter,
        child: entriesAsync.when(
          loading: () => const ListShimmer(key: ValueKey('pd_loading')),
          error: (e, _) => AppErrorView(
            key: const ValueKey('pd_error'),
            message: 'Unable to load entries.',
            onRetry: () =>
                ref.invalidate(ledgerEntriesProvider(widget.personId)),
          ),
          data: (allEntries) {
          final sortedAll = [...allEntries]
            ..sort((a, b) => b.date.compareTo(a.date));
          final sorted = sortedAll.where((e) {
            switch (_entryFilter) {
              case 'Gave':
                return e.direction == LedgerDirection.owedToMe;
              case 'Received':
                return e.direction == LedgerDirection.iOwe;
              case 'Unsettled':
                return !e.isSettled;
              default:
                return true;
            }
          }).toList();

          final activeEntries = allEntries.where((e) => !e.isSettled).toList();

          Money net = Money.zero;
          for (final e in activeEntries) {
            net += e.direction == LedgerDirection.owedToMe
                ? e.amount
                : -e.amount;
          }

          final hasUnsettled = activeEntries.isNotEmpty;

          return Stack(
            key: const ValueKey('pd_data'),
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).padding.bottom + 120,
                ),
                child: Column(
                  children: [
                    _buildHeroHeader(
                      colors: colors,
                      net: net,
                      activeEntries: activeEntries,
                      currencyCode: currencyCode,
                      positiveColor: positiveColor,
                      negativeColor: negativeColor,
                    ),
                    _buildHistorySection(
                      colors: colors,
                      allEntries: allEntries,
                      sorted: sorted,
                      currencyCode: currencyCode,
                      positiveColor: positiveColor,
                      negativeColor: negativeColor,
                    ),
                  ],
                ),
              ),
              _buildBottomActionBar(
                colors: colors,
                hasUnsettled: hasUnsettled,
                activeEntries: activeEntries,
                net: net,
              ),
            ],
          );
        },
      ),
      ),
    );
  }
}
