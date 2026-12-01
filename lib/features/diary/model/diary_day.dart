DateTime diaryDay(DateTime date) => DateTime(date.year, date.month, date.day);

String diaryDayKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}
