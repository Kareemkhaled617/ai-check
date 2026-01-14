const Map<String, String> arabicIpaMap = {
  'أ': 'ʔ', 'ب': 'b', 'ت': 't', 'ث': 'θ', 'ج': 'dʒ', 'ح': 'ħ', 'خ': 'x',
  'د': 'd', 'ذ': 'ð', 'ر': 'r', 'ز': 'z', 'س': 's', 'ش': 'ʃ', 'ص': 'sˤ',
  'ض': 'dˤ', 'ط': 'tˤ', 'ظ': 'ðˤ', 'ع': 'ʕ', 'غ': 'ɣ', 'ف': 'f', 'ق': 'q',
  'ك': 'k', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ه': 'h', 'و': 'w', 'ي': 'j',
  'ا': 'aː', 'ة': 'a', 'ى': 'a', ' ': ' '
};

const Map<String, List<String>> phoneticDict = {
  "نعم": ["ن [n]", "ع [ʕ]", "م [m]"],
  "رجل": ["ر [r]", "ج [dʒ]", "ل [l]"],
  "بخير": ["ب [b]", "خ [x]", "ي [j]", "ر [r]"],
  "مرحباً": ["م [m]", "ر [r]", "ح [ħ]", "ب [b]", "ا [a]"],
};

String toPhonetic(String? text) {
  if (text == null || text.trim().isEmpty) return "/ - /";
  final chars = text.split('');
  final mapped = chars.map((c) => arabicIpaMap[c] ?? c).join(' ');
  return "/ $mapped /";
}
