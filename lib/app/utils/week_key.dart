class WeekKey {
  /// Returns a stable key like `2026-W08`.
  static String nowKey() => fromDate(DateTime.now());

  static String fromDate(DateTime date) {
    final iso = _isoWeekNumber(date);
    final year = iso.$1;
    final week = iso.$2.toString().padLeft(2, '0');
    return '$year-W$week';
  }

  // Returns (isoYear, isoWeek).
  static (int, int) _isoWeekNumber(DateTime date) {
    final d = DateTime.utc(date.year, date.month, date.day);
    final weekday = d.weekday; // Mon=1..Sun=7
    final thursday = d.add(Duration(days: 4 - weekday));
    final isoYear = thursday.year;
    final jan4 = DateTime.utc(isoYear, 1, 4);
    final week1Thursday = jan4.add(Duration(days: 4 - jan4.weekday));
    final diffDays = thursday.difference(week1Thursday).inDays;
    final isoWeek = 1 + (diffDays ~/ 7);
    return (isoYear, isoWeek);
  }
}
