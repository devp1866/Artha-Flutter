import '../../features/expenses/models/expense.dart';
import '../../features/incomes/models/income.dart';
import 'money.dart';

class ParsedTransactionAlert {
  final Money amount;
  final String? note;
  final String? categoryHint; // Keyword like 'food', 'transport', 'shopping'
  final bool isBankAlert;
  final bool isCredit;
  final bool isUpiScreenshot;

  const ParsedTransactionAlert({
    required this.amount,
    this.note,
    this.categoryHint,
    this.isBankAlert = false,
    this.isCredit = false,
    this.isUpiScreenshot = false,
  });
}

/// Returns `true` when [raw] looks like an OTP, login alert, or promotional
/// spam message that Share-to-Artha must reject.
bool isRejectedNonTransactionMessage(String raw) {
  final lower = raw.trim().toLowerCase();
  if (lower.isEmpty) return true;

  final hasStrongDebitOrCredit = RegExp(
    r'\b(debited|credited|spent|paid to|received from|withdrawn|payment successful|transaction successful|sent to|transferred)\b',
  ).hasMatch(lower);

  if (RegExp(
    r'\b(otp|one[\s-]?time[\s-]?password|verification code|do not share|cvv|login code|auth code)\b',
  ).hasMatch(lower) &&
      !hasStrongDebitOrCredit) {
    return true;
  }

  if (RegExp(
    r'\b(pre[\s-]?approved|apply now|get instant loan|flat\s+\d+%|up to\s+\d+%\s+off|exclusive offer|limited period|coupon|promo code|cashback up to|win\s+rs|congratulations|unsubscribe|click here)\b',
  ).hasMatch(lower) &&
      !hasStrongDebitOrCredit) {
    return true;
  }

  return false;
}

/// Parses shared bank SMS alerts, credit alerts, and UPI success screenshot
/// OCR text (GPay, PhonePe, Paytm, BHIM). Always returns `null` for OTPs and
/// promotional spam.
ParsedTransactionAlert? parseSharedTransaction(String raw) {
  final text = raw.trim();
  if (text.isEmpty || text.length > 2000) return null;
  if (isRejectedNonTransactionMessage(text)) return null;

  final lower = text.toLowerCase();
  final isUpiShot = RegExp(
    r'\b(payment successful|transaction successful|paid to|money sent|upi transaction id|upi ref|utr|google pay|phonepe|paytm|bhim|completed)\b',
  ).hasMatch(lower);

  final hasCreditSignal = RegExp(
    r'\b(credited|salary|received from|received rs|received inr|received ₹|deposited|refund|cashback credited|payment received)\b',
  ).hasMatch(lower);

  final hasDebitSignal = RegExp(
    r'\b(debited|spent|paid to|paid rs|paid inr|paid ₹|withdrawn|charged|sent to|purchase|payment successful|money sent)\b',
  ).hasMatch(lower);

  final isCredit = hasCreditSignal && !RegExp(r'\b(debited|paid to|sent to|withdrawn|charged)\b').hasMatch(lower);
  if (!hasCreditSignal && !hasDebitSignal && !isUpiShot) {
    return parseTransactionText(text, requireAlertSignals: true);
  }

  // Extract amount (handles Rs., INR, ₹, and standalone decimal line on UPI shots)
  Money? amount;
  final currencyMatch = RegExp(
    r'(?:rs\.?|inr|usd|eur|gbp|[₹$€£])\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  ).firstMatch(text);
  if (currencyMatch != null) {
    amount = Money.tryParse(currencyMatch.group(1));
  }

  if (amount == null && isUpiShot) {
    final standaloneAmount = RegExp(
      r'(?:^|\n)\s*([0-9][0-9,]*\.[0-9]{2}|[1-9][0-9,]{0,7})\s*(?:\n|$)',
    ).firstMatch(text);
    if (standaloneAmount != null) {
      amount = Money.tryParse(standaloneAmount.group(1));
    }
  }

  if (amount == null ||
      !amount.isPositive ||
      amount > Money.fromMajor(100000000)) {
    return null;
  }

  final merchant = _extractMerchant(text) ??
      (isCredit && lower.contains('salary') ? 'Salary' : null);
  final hint = isCredit ? null : _inferCategoryHint('${merchant ?? ''} $lower');

  return ParsedTransactionAlert(
    amount: amount,
    note: merchant,
    categoryHint: hint,
    isBankAlert: true,
    isCredit: isCredit,
    isUpiScreenshot: isUpiShot,
  );
}

/// Checks whether [amount] on [date] likely duplicates an existing expense
/// recorded within ±1 calendar day.
Expense? findLikelyDuplicateExpense({
  required List<Expense> existing,
  required Money amount,
  required DateTime date,
}) {
  final target = DateTime(date.year, date.month, date.day);
  for (final e in existing) {
    if (e.amount != amount) continue;
    final day = DateTime(e.date.year, e.date.month, e.date.day);
    if (day.difference(target).inDays.abs() <= 1) {
      return e;
    }
  }
  return null;
}

/// Checks whether [amount] on [date] likely duplicates an existing income
/// recorded within ±1 calendar day.
Income? findLikelyDuplicateIncome({
  required List<Income> existing,
  required Money amount,
  required DateTime date,
}) {
  final target = DateTime(date.year, date.month, date.day);
  for (final i in existing) {
    if (i.amount != amount) continue;
    final day = DateTime(i.date.year, i.date.month, i.date.day);
    if (day.difference(target).inDays.abs() <= 1) {
      return i;
    }
  }
  return null;
}

/// Industry-safe local parser for bank/UPI SMS transaction alerts and concise
/// natural-language expense snippets (e.g., "450 lunch swiggy").
/// Rejects OTPs, URLs, and arbitrary prose to avoid false clipboard triggers.
ParsedTransactionAlert? parseTransactionText(
  String raw, {
  bool requireAlertSignals = false,
}) {
  final text = raw.trim();
  if (text.isEmpty || text.length > 420) return null;

  final lower = text.toLowerCase();

  // Never trigger on URLs or OTP / verification messages
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return null;
  }
  if (RegExp(r'\b(otp|one[\s-]?time[\s-]?password|verification code|cvv|pin)\b')
          .hasMatch(lower) &&
      !RegExp(r'\b(debited|spent|paid|withdrawn|charged)\b').hasMatch(lower)) {
    return null;
  }

  final hasAlertKeywords = RegExp(
    r'\b(debited|spent|paid|sent|withdrawn|charged|upi|vpa|a/c|acct|card|txn|rs\.?|inr|usd|eur|gbp)\b|[₹$€£]',
  ).hasMatch(lower);

  if (requireAlertSignals && !hasAlertKeywords) {
    return null;
  }

  // Extract primary monetary amount
  Money? amount;
  final currencyAmountRegex = RegExp(
    r'(?:rs\.?|inr|usd|eur|gbp|[₹$€£])\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  final currencyMatch = currencyAmountRegex.firstMatch(text);
  if (currencyMatch != null) {
    amount = Money.tryParse(currencyMatch.group(1));
  }

  if (amount == null && !requireAlertSignals) {
    // Allow concise NL snippets like "450 dinner" or "coffee 180"
    final words = text.split(RegExp(r'\s+'));
    if (words.length <= 8) {
      final nlRegex = RegExp(r'(?:^|\s)([0-9][0-9,]*(?:\.[0-9]{1,2})?)(?:\s|$)');
      final nlMatch = nlRegex.firstMatch(text);
      if (nlMatch != null) {
        amount = Money.tryParse(nlMatch.group(1));
      }
    }
  }

  if (amount == null || !amount.isPositive || amount > Money.fromMajor(100000000)) {
    return null;
  }

  // Extract merchant / payee / clean note
  String? merchant = _extractMerchant(text);
  if (merchant == null && !requireAlertSignals) {
    // Strip the parsed numeric token from concise NL input to preserve clean note
    final cleaned = text
        .replaceFirst(
          RegExp(
            r'(?:rs\.?|inr|usd|eur|gbp|[₹$€£])?\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\b(for|yesterday|today)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isNotEmpty) {
      merchant = _toTitleCase(cleaned);
    }
  }

  final hint = _inferCategoryHint('${merchant ?? ''} $lower');

  return ParsedTransactionAlert(
    amount: amount,
    note: merchant,
    categoryHint: hint,
    isBankAlert: hasAlertKeywords,
  );
}

String? _extractMerchant(String text) {
  // Look for patterns like "at Zomato", "to Swiggy", "VPA uber@axisbank", "for Coffee"
  final patterns = [
    RegExp(
      r'\b(?:received from|paid to|sent to|from|at|to|towards|merchant|info:?)\s+([A-Za-z0-9&._\-\s]{2,36}?)(?=\s+(?:on|via|from|ref|upi|utr|avl|bal|using|by|with|not|for|completed|successful)\b|[.,;\n(]|$)',
      caseSensitive: false,
    ),
    RegExp(
      r'\bvpa\s+([A-Za-z0-9._\-]+)@[A-Za-z]+',
      caseSensitive: false,
    ),
  ];

  for (final p in patterns) {
    final m = p.firstMatch(text);
    if (m != null) {
      var candidate = m.group(1)!.trim();
      candidate = candidate
          .replaceAll(RegExp(r'@[A-Za-z0-9]+'), '')
          .replaceAll(RegExp(r'^(?:vpa|upi|mr|ms)\s+', caseSensitive: false), '')
          .replaceAll(RegExp(r'[.*]+$'), '')
          .trim();
      // Ignore pure account/reference digits like XX1234
      if (candidate.length >= 2 &&
          !RegExp(r'^(?:xx?\d+|\d+|a/c)$', caseSensitive: false)
              .hasMatch(candidate)) {
        return _toTitleCase(candidate);
      }
    }
  }
  return null;
}

String? _inferCategoryHint(String haystack) {
  final h = haystack.toLowerCase();
  if (RegExp(r'\b(swiggy|zomato|starbucks|cafe|coffee|restaurant|dining|pizza|burger|bakery|blinkit|zepto|instamart|grocer|lunch|dinner|breakfast)\b')
      .hasMatch(h)) {
    return 'food';
  }
  if (RegExp(r'\b(uber|ola|rapido|metro|irctc|fuel|petrol|diesel|shell|hpcl|bpcl|fastag|toll|parking|flight|indigo|train|cab|auto)\b')
      .hasMatch(h)) {
    return 'transport';
  }
  if (RegExp(r'\b(amazon|flipkart|myntra|ajio|nykaa|mall|ikea|decathlon|shopping|store)\b')
      .hasMatch(h)) {
    return 'shopping';
  }
  if (RegExp(r'\b(netflix|spotify|prime|hotstar|youtube|apple|cinema|pvr|inox|bookmyshow|movie|gaming|steam)\b')
      .hasMatch(h)) {
    return 'entertainment';
  }
  if (RegExp(r'\b(apollo|pharmacy|medplus|1mg|pharmeasy|hospital|clinic|doctor|dental|health|gym|cult)\b')
      .hasMatch(h)) {
    return 'health';
  }
  if (RegExp(r'\b(electricity|water|broadband|jio|airtel|vi|wifi|bescom|tata power|gas|bill|recharge|rent|maintenance)\b')
      .hasMatch(h)) {
    return 'bills';
  }
  return null;
}

String _toTitleCase(String input) {
  final words = input.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.map((w) {
    if (w.length == 1) return w.toUpperCase();
    return '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';
  }).join(' ');
}
