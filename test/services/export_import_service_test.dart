import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:video_diary/features/diary/data/day_data_repository.dart';
import 'package:video_diary/features/diary/data/diary_repository.dart';
import 'package:video_diary/features/diary/model/diary_day.dart';
import 'package:video_diary/features/diary/model/diary_entry.dart';
import 'package:video_diary/features/diary/model/mood.dart';
import 'package:video_diary/services/export_import_service.dart';

import '../support/diary_test_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('ExportImportService', () {
    late ExportImportService service;

    setUp(() {
      service = ExportImportService();
    });

    test('validateJsonFormat returns true for valid version 1 json', () {
      const validJson = '''
      {
        "version": 1,
        "videos": [
          {"path": "videos/test.mp4", "date": "2026-01-01T00:00:00.000Z"}
        ]
      }
      ''';

      expect(service.validateJsonFormat(validJson), isTrue);
    });

    test('validateJsonFormat returns false for invalid json or version', () {
      expect(service.validateJsonFormat('invalid json'), isFalse);
      expect(service.validateJsonFormat('{"version": 2}'), isFalse);
      expect(
        service.validateJsonFormat('{"version": 1, "videos": []}'),
        isFalse,
      );
    });

    test('adds a stable id when reading legacy diary data', () {
      final json = <String, dynamic>{
        'path': 'videos/legacy.mp4',
        'date': '2026-01-01T00:00:00.000Z',
      };

      final first = DiaryEntry.fromJson(json);
      final second = DiaryEntry.fromJson(json);

      expect(first.id, startsWith('legacy-'));
      expect(second.id, first.id);
      expect(first.toJson()['id'], first.id);
    });

    test('preserves an existing diary entry id through JSON', () {
      final entry = DiaryEntry(
        id: 'entry-123',
        path: 'videos/example.mp4',
        date: DateTime.utc(2026, 1, 1),
      );

      expect(DiaryEntry.fromJson(entry.toJson()).id, 'entry-123');
    });
    test(
      'export and merge preserve IDs, binary media, ratings and moods',
      () async {
        final root = await createDiaryTestStorage();
        final video = await File(p.join(root.path, 'input.mp4'))
            .writeAsBytes([0, 1, 2, 3]);
        final thumb = await File(p.join(root.path, 'input.png'))
            .writeAsBytes([4, 5, 6]);
        final day = DateTime(2026, 1, 1);
        final mood = Mood.defaults.first;
        final diary = DiaryRepository();
        final days = DayDataRepository();
        await diary.save([
          DiaryEntry(
            id: 'backup-entry',
            path: video.path,
            thumbnailPath: thumb.path,
            date: day,
            rating: 5,
            moods: [mood],
          ),
        ]);
        await days.updateSummary(day, rating: () => 5, moods: [mood]);

        final backup = ExportImportService(
          diaryRepository: diary,
          dayDataRepository: days,
        );
        final backupPath = p.join(root.path, 'diary.vdbackup');
        await backup.exportData(backupPath);

        final restore = p.join(root.path, 'restore');
        expect(
          await backup.importData(
            File(backupPath),
            restore,
            replaceExisting: false,
          ),
          1,
        );
        expect(
          await backup.importData(
            File(backupPath),
            restore,
            replaceExisting: false,
          ),
          1,
        );
        final entry = (await diary.load()).single;
        expect(entry.id, 'backup-entry');
        expect(entry.rating, 5);
        expect(entry.moods, [mood]);
        expect(await File(entry.path).readAsBytes(), [0, 1, 2, 3]);
        expect(await File(entry.thumbnailPath!).readAsBytes(), [4, 5, 6]);
        expect((await days.getAll())[diaryDayKey(day)]!.rating, 5);
      },
    );

    test(
      'failed replacement leaves the previous diary and media intact',
      () async {
        final root = await createDiaryTestStorage();
        final video = await File(p.join(root.path, 'input.mp4'))
            .writeAsString('video');
        final diary = _FailingDiaryRepository();
        final days = DayDataRepository();
        final day = DateTime(2026, 1, 1);
        await diary.save([
          DiaryEntry(id: 'original', path: video.path, date: day),
        ]);
        await days.updateSummary(day, rating: () => 5);
        final backup = ExportImportService(
          diaryRepository: diary,
          dayDataRepository: days,
        );
        final backupPath = p.join(root.path, 'diary.vdbackup');
        await backup.exportData(backupPath);
        await days.updateSummary(day, rating: () => 3);

        diary.failOnSave = true;
        final restore = p.join(root.path, 'restore');
        await expectLater(
          backup.importData(File(backupPath), restore),
          throwsStateError,
        );

        expect((await diary.load()).single.path, video.path);
        expect(await video.readAsString(), 'video');
        expect((await days.getAll())[diaryDayKey(day)]!.rating, 3);
        expect(
          await Directory(p.join(restore, 'videos')).list().toList(),
          isEmpty,
        );
      },
    );

    test('restores a version 2 ZIP and legacy daily mood', () async {
      final root = await createDiaryTestStorage();
      final archive = ZipFileEncoder();
      final backupPath = p.join(root.path, 'legacy.zip');
      archive.create(backupPath);
      final video = await File(p.join(root.path, 'legacy.mp4'))
          .writeAsString('legacy video');
      await archive.addFile(video, 'videos/legacy.mp4');
      final metadata = await File(p.join(root.path, 'export.json'))
          .writeAsString(
            '{"version":2,"videos":[{"path":"videos/legacy.mp4","date":"2026-01-01"}],'
            '"dayData":{"2026-01-01":{"mood":"happy","rating":4}}}',
          );
      await archive.addFile(metadata, 'export.json');
      await archive.close();

      expect(
        await service.importData(
          File(backupPath),
          p.join(root.path, 'restore'),
        ),
        1,
      );
      final entry = (await DiaryRepository().load()).single;
      expect(entry.id, startsWith('legacy-'));
      expect(await File(entry.path).readAsString(), 'legacy video');
      final day = (await DayDataRepository().getAll())['2026-01-01']!;
      expect(day.rating, 4);
      expect(day.moods, [Mood.defaults.first]);
    });
  });
}

class _FailingDiaryRepository extends DiaryRepository {
  bool failOnSave = false;

  @override
  Future<void> save(List<DiaryEntry> entries) {
    if (failOnSave) throw StateError('Simulated database write failure');
    return super.save(entries);
  }
}
