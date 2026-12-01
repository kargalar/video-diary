import 'package:intl/intl.dart';

import '../model/diary_day.dart';

String formatDiaryDate(DateTime date, {bool includeTimeToday = false}) {
  final today = diaryDay(DateTime.now());
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final day = diaryDay(date);
  if (day == today) {
    return includeTimeToday
        ? 'Today ${DateFormat.Hm('en_US').format(date)}'
        : 'Today';
  }
  if (day == yesterday) return 'Yesterday';
  return DateFormat(
    date.year == today.year ? 'd MMM' : 'd MMM y',
    'en_US',
  ).format(date);
}
