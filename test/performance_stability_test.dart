import 'dart:io';

import 'package:atyaf/features/home/services/library_controller.dart';
import 'package:atyaf/platform/linux/linux_archives.dart';
import 'package:atyaf/platform/linux/linux_backup.dart';
import 'package:atyaf/platform/linux/linux_desktop_entries.dart';
import 'package:atyaf/platform/linux/linux_managed_storage.dart';
import 'package:atyaf/platform/linux/linux_processes.dart';
import 'package:atyaf/platform/linux/linux_repository.dart';
import 'package:atyaf/platform/linux/linux_runtime.dart';
import 'package:atyaf/screens/desktop/shortcut_launch.dart';
import 'package:atyaf/shared/models/library_models.dart';
import 'package:flutter_test/flutter_test.dart';

class HistoryCountingRepository extends LinuxRepository {
  HistoryCountingRepository(super.path);
  int historyCalls = 0;
  @override
  List<Map<String, dynamic>> history(String profileId) {
    historyCalls++;
    return super.history(profileId);
  }
}

void main() {
  test(
    'openLaunches uses non-destructive index and reconcile avoids decoding closed history',
    () async {
      final temp = await Directory.systemTemp.createTemp('atyaf-perf-');
      try {
        final runtime = LinuxRuntime(environment: {'HOME': temp.path});
        await Directory(runtime.root).create(recursive: true);
        final repo = HistoryCountingRepository('${runtime.root}/library.sqlite');
        final processes = LinuxProcesses(runtime, repo);

        repo.saveApplication(
          const Application(
            id: 'app',
            name: 'App',
            executable: '/usr/bin/true',
          ),
        );
        repo.saveProfile(
          const Profile(id: 'p1', applicationId: 'app', name: 'P1'),
        );
        repo.db.execute('BEGIN IMMEDIATE');
        for (var i = 0; i < 200; i++) {
          repo.recordLaunch({
            'id': 'closed-$i',
            'profileId': 'p1',
            'pid': 999999,
            'identity': 'stale',
            'start': '2026-01-01T00:00:00Z',
            'stop': '2026-01-01T00:01:00Z',
            'exitCode': 0,
          });
        }
        repo.recordLaunch({
          'id': 'open-1',
          'profileId': 'p1',
          'pid': 99999999,
          'identity': 'dead-boot:1',
          'start': '2026-01-01T00:02:00Z',
          'stop': null,
        });
        repo.db.execute('COMMIT');

        final indexes = repo.db
            .select(
              "SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='launches'",
            )
            .map((r) => r['name'] as String)
            .toSet();
        expect(indexes, contains('launches_open'));

        repo.historyCalls = 0;
        expect(repo.openLaunches().length, 1);
        expect(processes.isRunning('p1'), isFalse);
        expect(processes.pidFor('p1'), isNull);
        processes.reconcile();
        expect(repo.historyCalls, 0);
        expect(repo.openLaunches(), isEmpty);
        expect(repo.history('p1').first['interrupted'], isTrue);
        repo.close();
      } finally {
        await temp.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'LibraryController timer skips notifyListeners when unchanged and notifies on DB change',
    (tester) async {
      late Directory temp;
      late LinuxRuntime runtime;
      late LinuxRepository repo;
      late LinuxProcesses processes;
      late LinuxArchives archives;
      late dynamic iconBytes;
      await tester.runAsync(() async {
        temp = await Directory.systemTemp.createTemp('atyaf-timer-');
        runtime = LinuxRuntime(environment: {'HOME': temp.path});
        await Directory(runtime.root).create(recursive: true);
        repo = LinuxRepository('${runtime.root}/library.sqlite');
        processes = LinuxProcesses(runtime, repo);
        archives = LinuxArchives(
          runtime,
          File('assets/linux/archive_helper.py').absolute.path,
        );
        iconBytes = await File('assets/icon/icon.png').readAsBytes();
      });
      final controller = LibraryController(
        repository: repo,
        runtime: runtime,
        archives: archives,
        storage: LinuxManagedStorage(runtime, archives),
        backup: LinuxBackup(runtime, repo, archives, processes),
        entries: LinuxDesktopEntries(runtime, iconBytes),
        processes: processes,
      );
      try {
        var notifications = 0;
        controller.addListener(() => notifications++);

        await tester.pump(const Duration(seconds: 5));
        expect(controller.timer.tick, 5);
        expect(notifications, 0);

        final external = LinuxRepository(repo.path);
        external.saveApplication(
          const Application(
            id: 'app',
            name: 'App',
            executable: '/usr/bin/true',
          ),
        );
        external.close();

        await tester.pump(const Duration(seconds: 1));
        expect(controller.timer.tick, 6);
        expect(notifications, 1);

        await tester.pump(const Duration(seconds: 3));
        expect(controller.timer.tick, 9);
        expect(notifications, 1);

        controller.dispose();
        // Calling refresh after dispose must not throw.
        controller.refresh();
      } finally {
        controller.dispose();
        repo.close();
        await tester.runAsync(() => temp.delete(recursive: true));
      }
    },
  );

  test('Missing shortcut profile or application throws clear StateError', () async {
    final temp = await Directory.systemTemp.createTemp('atyaf-missing-');
    try {
      final runtime = LinuxRuntime(environment: {'HOME': temp.path});
      await Directory(runtime.root).create(recursive: true);
      final repo = LinuxRepository('${runtime.root}/library.sqlite');
      final processes = LinuxProcesses(runtime, repo);
      final archives = LinuxArchives(
        runtime,
        File('assets/linux/archive_helper.py').absolute.path,
      );
      final controller = LibraryController(
        repository: repo,
        runtime: runtime,
        archives: archives,
        storage: LinuxManagedStorage(runtime, archives),
        backup: LinuxBackup(runtime, repo, archives, processes),
        entries: LinuxDesktopEntries(
          runtime,
          await File('assets/icon/icon.png').readAsBytes(),
        ),
        processes: processes,
      );
      await expectLater(
        launchDesktopShortcut(controller, 'missing-profile'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('Profile not found'),
          ),
        ),
      );
      repo.saveProfile(
        const Profile(
          id: 'orphan',
          applicationId: 'missing-app',
          name: 'Orphan',
        ),
      );
      await expectLater(
        launchDesktopShortcut(controller, 'orphan'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('Application not found'),
          ),
        ),
      );
      controller.dispose();
      repo.close();
    } finally {
      await temp.delete(recursive: true);
    }
  });
}
