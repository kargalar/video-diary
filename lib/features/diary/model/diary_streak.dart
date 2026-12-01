import 'dart:math';

import 'diary_day.dart';
import 'diary_entry.dart';

class DiaryStreak {
  const DiaryStreak({this.current = 0, this.longest = 0, this.lastRecordedDay});

  final int current;
  final int longest;
  final DateTime? lastRecordedDay;

  factory DiaryStreak.calculate(Iterable<DiaryEntry> entries, DateTime now) {
    DateTime calendarDate(DateTime date) =>
        DateTime.utc(date.year, date.month, date.day);

    final days =
        entries.map((entry) => calendarDate(entry.date)).toSet().toList()
          ..sort();
    if (days.isEmpty) return const DiaryStreak();

    final today = calendarDate(now);
    final yesterday = today.subtract(const Duration(days: 1));
    var current = 0;
    var longest = 0;
    var consecutive = 0;
    DateTime? previous;
    for (final day in days) {
      consecutive = previous != null && day.difference(previous).inDays == 1
          ? consecutive + 1
          : 1;
      longest = max(longest, consecutive);
      if (day == today || day == yesterday) current = consecutive;
      previous = day;
    }

    return DiaryStreak(
      current: current,
      longest: longest,
      lastRecordedDay: diaryDay(days.last),
    );
  }
}
