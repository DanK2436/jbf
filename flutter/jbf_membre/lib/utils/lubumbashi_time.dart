/// Heure officielle des documents : Africa/Lubumbashi (UTC+2).
class LubumbashiTime {
  static const List<String> moisFr = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];

  static DateTime of(DateTime dt) => dt.toUtc().add(const Duration(hours: 2));

  static String date(DateTime dt) {
    final d = of(dt);
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  static String dateTime(DateTime dt) {
    final d = of(dt);
    return '${date(dt)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} (Lubumbashi, UTC+2)';
  }

  static String monthYear(int year, int month) {
    if (month < 1 || month > 12) return '$year';
    return '${moisFr[month - 1]} $year';
  }

  static DateTime? tryParse(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }
}
