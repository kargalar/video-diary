import '../model/diary_entry.dart';
import '../model/diary_streak.dart';
import '../model/mood.dart';

enum DiaryStatus { initial, loading, success, error }

class DiaryState {
  const DiaryState({
    this.status = DiaryStatus.initial,
    this.entries = const [],
    this.availableMoods = const [],
    this.dailyRatings = const {},
    this.dailyMoods = const {},
    this.streak = const DiaryStreak(),
    this.errorMessage,
  });

  final DiaryStatus status;
  final List<DiaryEntry> entries;
  final List<Mood> availableMoods;
  final Map<String, int> dailyRatings;
  final Map<String, List<Mood>> dailyMoods;
  final DiaryStreak streak;
  final String? errorMessage;

  DiaryState copyWith({
    DiaryStatus? status,
    List<DiaryEntry>? entries,
    List<Mood>? availableMoods,
    Map<String, int>? dailyRatings,
    Map<String, List<Mood>>? dailyMoods,
    DiaryStreak? streak,
    String? errorMessage,
  }) {
    return DiaryState(
      status: status ?? this.status,
      entries: entries == null ? this.entries : List.unmodifiable(entries),
      availableMoods: availableMoods == null
          ? this.availableMoods
          : List.unmodifiable(availableMoods),
      dailyRatings: dailyRatings == null
          ? this.dailyRatings
          : Map.unmodifiable(dailyRatings),
      dailyMoods: dailyMoods == null
          ? this.dailyMoods
          : Map.unmodifiable(
              dailyMoods.map(
                (key, moods) => MapEntry(key, List<Mood>.unmodifiable(moods)),
              ),
            ),
      streak: streak ?? this.streak,
      errorMessage: errorMessage ?? (status == null ? this.errorMessage : null),
    );
  }
}
