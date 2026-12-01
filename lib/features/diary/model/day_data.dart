import 'mood.dart';

class DayData {
  const DayData({this.rating, this.moods = const [], this.inStreak = false});

  final int? rating;
  final List<Mood> moods;
  final bool inStreak;

  Map<String, dynamic> toJson() => {
    'rating': rating,
    'moods': moods.map((mood) => mood.toJson()).toList(),
    'inStreak': inStreak,
  };

  factory DayData.fromJson(Map<Object?, Object?> json) {
    final rawMoods = json['moods'];
    final legacyMood = json['mood'];
    final moods = rawMoods is List
        ? rawMoods.map(Mood.fromDynamic).whereType<Mood>().toList()
        : [Mood.fromDynamic(legacyMood)].whereType<Mood>().toList();
    return DayData(
      rating: (json['rating'] as num?)?.toInt(),
      moods: moods,
      inStreak: json['inStreak'] as bool? ?? false,
    );
  }
}
