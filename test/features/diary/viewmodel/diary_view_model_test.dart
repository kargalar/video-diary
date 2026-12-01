import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:video_diary/features/diary/data/day_data_repository.dart';
import 'package:video_diary/features/diary/data/diary_repository.dart';
import 'package:video_diary/features/diary/data/mood_repository.dart';
import 'package:video_diary/features/diary/model/diary_day.dart';
import 'package:video_diary/features/diary/model/diary_entry.dart';
import 'package:video_diary/features/diary/model/diary_entry_edit.dart';
import 'package:video_diary/features/diary/model/mood.dart';
import 'package:video_diary/features/diary/viewmodel/diary_view_model.dart';
import 'package:video_diary/features/settings/data/settings_repository.dart';
import 'package:video_diary/services/notification_service.dart';
import 'package:video_diary/services/storage_service.dart';

import '../../../support/diary_test_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'editing preserves the entry ID and clears the old day rating on disk',
    () async {
      final root = await createDiaryTestStorage();
      final video = await File(p.join(root.path, 'original.mp4'))
          .writeAsString('recording');
      final firstDay = DateTime(2026, 7, 10, 10);
      final secondDay = DateTime(2026, 7, 11, 10);
      final mood = Mood.defaults.first;
      final diary = DiaryRepository();
      final days = DayDataRepository();
      await diary.save([
        DiaryEntry(
          id: 'existing-id',
          path: video.path,
          date: firstDay,
          title: 'Old title',
          description: 'Old description',
          rating: 4,
          moods: [mood],
        ),
      ]);
      await days.updateSummary(firstDay, rating: () => 4, moods: [mood]);

      final viewModel = DiaryViewModel(
        diary,
        SettingsRepository(),
        days,
        MoodRepository(),
        _TestNotifications(),
        StorageService(),
      );
      addTearDown(viewModel.dispose);
      await viewModel.load();
      await viewModel.editEntry(
        video.path,
        DiaryEntryEdit(
          title: 'New title',
          description: '',
          rating: null,
          moods: [],
          date: secondDay,
        ),
      );

      final entry = (await diary.load()).single;
      expect(entry.id, 'existing-id');
      expect(entry.title, 'New title');
      expect(entry.description, isNull);
      expect(entry.rating, isNull);
      expect(entry.date, secondDay);
      expect(await File(entry.path).readAsString(), 'recording');
      final storedDays = await days.getAll();
      expect(storedDays[diaryDayKey(firstDay)]!.rating, isNull);
      expect(storedDays[diaryDayKey(firstDay)]!.moods, isEmpty);

      await viewModel.load();
      expect(viewModel.getDailyAverageRating(firstDay), isNull);
      expect(viewModel.entries.single.id, 'existing-id');
    },
  );
}

class _TestNotifications extends NotificationService {
  @override
  Future<void> rescheduleIfNeeded(bool enabled, int hour, int minute) async {}
}
