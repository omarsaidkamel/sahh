class LayoutMapper {
  LayoutMapper._();

  static const Map<String, String> _enToAr = <String, String>{
    '`': 'ذ', '~': 'ذ',
    'q': 'ض', 'Q': 'ض', 'w': 'ص', 'W': 'ص', 'e': 'ث', 'E': 'ث',
    'r': 'ق', 'R': 'ق', 't': 'ف', 'T': 'ف', 'y': 'غ', 'Y': 'غ',
    'u': 'ع', 'U': 'ع', 'i': 'ه', 'I': 'ه', 'o': 'خ', 'O': 'خ',
    'p': 'ح', 'P': 'ح', '[': 'ج', '{': 'ج', ']': 'د', '}': 'د',
    'a': 'ش', 'A': 'ش', 's': 'س', 'S': 'س', 'd': 'ي', 'D': 'ي',
    'f': 'ب', 'F': 'ب', 'g': 'ل', 'G': 'ل', 'h': 'ا', 'H': 'ا',
    'j': 'ت', 'J': 'ت', 'k': 'ن', 'K': 'ن', 'l': 'م', 'L': 'م',
    ';': 'ك', ':': 'ك', "'": 'ط', '"': 'ط',
    'z': 'ئ', 'Z': 'ئ', 'x': 'ء', 'X': 'ء', 'c': 'ؤ', 'C': 'ؤ',
    'v': 'ر', 'V': 'ر', 'b': 'لا', 'B': 'لا', 'n': 'ى', 'N': 'ى',
    'm': 'ة', 'M': 'ة', ',': 'و', '<': 'و', '.': 'ز', '>': 'ز',
    '/': 'ظ', '?': 'ظ',
  };

  static const Map<String, String> _arToEn = <String, String>{
    'ذ': '`', 'ض': 'q', 'ص': 'w', 'ث': 'e', 'ق': 'r', 'ف': 't',
    'غ': 'y', 'ع': 'u', 'ه': 'i', 'خ': 'o', 'ح': 'p', 'ج': '[',
    'د': ']', 'ش': 'a', 'س': 's', 'ي': 'd', 'ب': 'f', 'ل': 'g',
    'ا': 'h', 'ت': 'j', 'ن': 'k', 'م': 'l', 'ك': ';', 'ط': "'",
    'ئ': 'z', 'ء': 'x', 'ؤ': 'c', 'ر': 'v', 'ى': 'n', 'ة': 'm',
    'و': ',', 'ز': '.', 'ظ': '/',
    'ﻻ': 'b', 'ﻷ': 'b', 'ﻹ': 'b', 'ﻵ': 'b',
  };

  static bool containsArabic(String input) =>
      RegExp(r'[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]').hasMatch(input);

  static String englishToArabic(String input) {
    final StringBuffer out = StringBuffer();
    for (final int rune in input.runes) {
      final String char = String.fromCharCode(rune);
      out.write(_enToAr[char] ?? char);
    }
    return out.toString();
  }

  static String arabicToEnglish(String input) {
    final StringBuffer out = StringBuffer();
    for (final int rune in input.runes) {
      final String char = String.fromCharCode(rune);
      out.write(_arToEn[char] ?? char);
    }
    return out.toString();
  }

  static String autoFix(String input) {
    return containsArabic(input) ? arabicToEnglish(input) : englishToArabic(input);
  }

  static String directionLabel(String input) {
    if (input.trim().isEmpty) return 'اكتب نصًا أولًا';
    return containsArabic(input) ? 'العربية → English' : 'English → العربية';
  }
}
