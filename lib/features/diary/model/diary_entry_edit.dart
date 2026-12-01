import 'mood.dart';

class DiaryEntryEdit {
  const DiaryEntryEdit({
    required this.title,
    required this.description,
    required this.rating,
    required this.moods,
    this.date,
  });

  final String title;
  final String description;
  final int? rating;
  final List<Mood> moods;
  final DateTime? date;
}
