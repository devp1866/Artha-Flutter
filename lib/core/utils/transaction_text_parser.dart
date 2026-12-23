import 'money.dart';

class ParsedTransactionAlert {
  final Money amount;
  final String? note;
  final String? categoryHint; // Keyword like 'food', 'transport', 'shopping'
  final bool isBankAlert;

  const ParsedTransactionAlert({
    required this.amount,
    this.note,
    this.categoryHint,
    this.isBankAlert = false,
  });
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
      r'\b(?:at|to|towards|merchant|info:?)\s+([A-Za-z0-9&._\-\s]{2,36}?)(?=\s+(?:on|via|from|ref|upi|avl|bal|using|by|with|not|for)\b|[.,;\n(]|$)',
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
