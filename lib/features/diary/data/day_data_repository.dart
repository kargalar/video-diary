import 'package:hive_flutter/hive_flutter.dart';

import '../model/day_data.dart';
import '../model/diary_day.dart';
import '../model/mood.dart';

class DayDataRepository {
  static const _boxName = 'day_data';
  Future<Box<dynamic>>? _openingBox;

  Future<Box<dynamic>> _openBox() async {
    await Hive.initFlutter();
    return Hive.openBox(_boxName);
  }

  Future<Box<dynamic>> get _box => _openingBox ??= _openBox();

  Future<void> init() async {
    await _box;
  }

  Future<Map<String, DayData>> getAll() async {
    final box = await _box;
    return {
      for (final entry in box.toMap().entries)
        if (entry.value case final Map<Object?, Object?> data)
          entry.key.toString(): DayData.fromJson(data),
    };
  }

  Future<void> updateSummary(
    DateTime day, {
    int? Function()? rating,
    List<Mood>? moods,
  }) async {
    final box = await _box;
    final key = diaryDayKey(day);
    final raw = box.get(key);
    final current = raw is Map ? DayData.fromJson(raw) : const DayData();
    final updated = DayData(
      rating: rating == null ? current.rating : rating(),
      moods: moods ?? current.moods,
      inStreak: current.inStreak,
    );
    await box.put(key, updated.toJson());
  }

  Future<void> saveAll(Map<String, DayData> data) async {
    final box = await _box;
    await box.putAll(data.map((key, value) => MapEntry(key, value.toJson())));
  }

  Future<void> restore(
    Map<String, DayData> data, {
    required bool replace,
  }) async {
    final box = await _box;
    if (replace) await box.clear();
    await box.putAll({
      for (final entry in data.entries)
        if (replace || !box.containsKey(entry.key))
          entry.key: entry.value.toJson(),
    });
  }

  Future<void> clearAll() async {
    final box = await _box;
    await box.clear();
  }
}
