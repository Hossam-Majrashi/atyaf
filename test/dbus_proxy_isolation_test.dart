import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:atyaf/core/l10n/app_localizations.dart';
import 'package:atyaf/features/home/services/library_controller.dart';
import 'package:atyaf/features/settings/services/preferences_service.dart';
import 'package:atyaf/platform/linux/linux_archives.dart';
import 'package:atyaf/platform/linux/linux_backup.dart';
import 'package:atyaf/platform/linux/linux_desktop_entries.dart';
import 'package:atyaf/platform/linux/linux_managed_storage.dart';
import 'package:atyaf/platform/linux/linux_processes.dart';
import 'package:atyaf/platform/linux/linux_repository.dart';
import 'package:atyaf/platform/linux/linux_runtime.dart';
import 'package:atyaf/screens/desktop/home_screen.dart';
import 'package:atyaf/screens/desktop/profile_editor.dart';
import 'package:atyaf/shared/models/library_models.dart';
import 'package:atyaf/shared/services/process_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _dbusProxyAliveForSocket(String socketPath) {
  final proc = Directory('/proc');
  for (final entity in proc.listSync(followLinks: false)) {
    final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
    if (int.tryParse(name) == null) continue;
    try {
      final bytes = File('/proc/$name/cmdline').readAsBytesSync();
      final args = utf8.decode(bytes, allowMalformed: true).split('\x00');
      if (args.any((a) => a.endsWith('xdg-dbus-proxy')) &&
          args.contains(socketPath)) {
        return true;
      }
    } on FileSystemException {
      continue;
    }
  }
  return false;
}

void main() {
  for (final language in ['en', 'ar']) {
    testWidgets(
      'New profile $language defaults to isolated HOME and Keyring/D-Bus with opt-out and proxy warning',
      (tester) async {
        tester.view.physicalSize = const Size(900, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Profile? saved;

        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showDialog<Profile>(
                    context: context,
                    builder: (_) => ProfileEditor(
                      applicationId: 'app',
                      hasDbusProxy: true,
                      saveProfile: (result) async {
                        saved = result;
                      },
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Profile A');
        await tester.tap(find.text(language == 'en' ? 'Save' : 'حفظ'));
        await tester.pumpAndSettle();
        expect(saved?.paths['home'], '{profile}/home');
        expect(saved?.isolateKeyring, isTrue);

        saved = null;
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Profile B');
        final switches = find.byType(SwitchListTile);
        expect(switches, findsNWidgets(2));
        await tester.ensureVisible(switches.at(0));
        await tester.tap(switches.at(0));
        await tester.pumpAndSettle();
        await tester.ensureVisible(switches.at(1));
        await tester.tap(switches.at(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text(language == 'en' ? 'Save' : 'حفظ'));
        await tester.pumpAndSettle();
        expect(saved?.paths['home'], '');
        expect(saved?.isolateKeyring, isFalse);

        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ProfileEditor(
                applicationId: 'app',
                hasDbusProxy: false,
                saveProfile: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('xdg-dbus-proxy'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HomeScreen $language preserves existing unisolated profiles and enables isolation on click',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        late Directory temp;
        late LinuxRepository repo;
        late LinuxRuntime runtime;
        late LinuxProcesses processes;
        late LinuxArchives archives;
        late Uint8List iconBytes;
        await tester.runAsync(() async {
          temp = await Directory.systemTemp.createTemp('atyaf-home-iso-ui-');
          runtime = LinuxRuntime(environment: {'HOME': temp.path});
          await Directory(runtime.root).create(recursive: true);
          repo = LinuxRepository('${runtime.root}/library.sqlite');
          processes = LinuxProcesses(runtime, repo);
          archives = LinuxArchives(
            runtime,
            File('assets/linux/archive_helper.py').absolute.path,
          );
          repo.saveApplication(
            const Application(
              id: 'app',
              name: 'Antigravity',
              executable: '/usr/bin/true',
            ),
          );
          repo.saveProfile(
            const Profile(
              id: 'old-1',
              applicationId: 'app',
              name: 'Legacy First',
              trustedFingerprint: 'fp',
            ),
          );
          repo.saveProfile(
            const Profile(
              id: 'old-2',
              applicationId: 'app',
              name: 'Legacy Second',
              trustedFingerprint: 'fp',
            ),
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
        )..select('app');
        SharedPreferences.setMockInitialValues({'language': language});
        final prefs = PreferencesService(await SharedPreferences.getInstance());
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: HomeScreen(
              preferences: prefs,
              library: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          repo.profiles.firstWhere((p) => p.id == 'old-1').isolateKeyring,
          isFalse,
        );
        expect(
          repo.profiles.firstWhere((p) => p.id == 'old-2').isolateKeyring,
          isFalse,
        );
        final enableButtons = find.text(
          language == 'en' ? 'Enable isolation' : 'تفعيل العزل',
        );
        expect(enableButtons, findsNWidgets(2));
        await tester.ensureVisible(enableButtons.first);
        await tester.tap(enableButtons.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('.gitconfig'),
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(FilledButton),
          ),
        );
        for (var i = 0; i < 150; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (repo.profiles.firstWhere((p) => p.id == 'old-1').isolateKeyring &&
              find.byType(LinearProgressIndicator).evaluate().isEmpty) {
            break;
          }
        }
        await tester.pump(const Duration(milliseconds: 200));
        final updatedFirst = repo.profiles.firstWhere((p) => p.id == 'old-1');
        final untouchedSecond = repo.profiles.firstWhere(
          (p) => p.id == 'old-2',
        );
        expect(updatedFirst.isolateKeyring, isTrue);
        expect(updatedFirst.paths['home'], '{profile}/home');
        expect(untouchedSecond.isolateKeyring, isFalse);
        expect(untouchedSecond.paths['home'], isNull);

        controller.dispose();
        await tester.runAsync(() async {
          repo.close();
          await temp.delete(recursive: true);
        });
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Missing xdg-dbus-proxy refuses isolated launch and warns loudly in HomeScreen',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Directory temp;
      late File marker;
      late LinuxRepository repo;
      late LinuxRuntime runtime;
      late LinuxProcesses processes;
      late LinuxArchives archives;
      late Uint8List iconBytes;
      await tester.runAsync(() async {
        temp = await Directory.systemTemp.createTemp('atyaf-missing-proxy-ui-');
        marker = File('${temp.path}/should-not-run');
        final script = File('${temp.path}/app.sh');
        await script.writeAsString('#!/bin/sh\ntouch "${marker.path}"\n');
        await Process.run('/usr/bin/chmod', ['755', script.path]);
        runtime = LinuxRuntime(
          environment: {'HOME': temp.path, 'PATH': ''},
          dbusProxyExecutable: '',
        );
        await Directory(runtime.root).create(recursive: true);
        final review = await runtime.inspect(script.path);
        repo = LinuxRepository('${runtime.root}/library.sqlite');
        processes = LinuxProcesses(runtime, repo);
        archives = LinuxArchives(
          runtime,
          File('assets/linux/archive_helper.py').absolute.path,
        );
        repo.saveApplication(
          Application(id: 'app', name: 'Agy', executable: review.path),
        );
        repo.saveProfile(
          Profile(
            id: 'iso-1',
            applicationId: 'app',
            name: 'Isolated',
            paths: {'home': '{profile}/home'},
            trustedFingerprint: review.fingerprint,
            isolateKeyring: true,
          ),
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
      )..select('app');
      SharedPreferences.setMockInitialValues({'language': 'en'});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: HomeScreen(
            preferences: prefs,
            library: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('xdg-dbus-proxy is not installed'), findsOneWidget);
      await tester.ensureVisible(find.text('Launch'));
      await tester.tap(find.text('Launch'));
      for (var i = 0; i < 200; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.textContaining('Cannot launch with Keyring/D-Bus isolation').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(repo.errors, isEmpty);
      expect(
        find.textContaining('Cannot launch with Keyring/D-Bus isolation'),
        findsOneWidget,
      );
      expect(await tester.runAsync(marker.exists), isFalse);

      controller.dispose();
      await tester.runAsync(() async {
        repo.close();
        await temp.delete(recursive: true);
      });
    },
  );

  test(
    'xdg-dbus-proxy filters Secrets/KWallet, allows desktop portals/notifications/tray, and cleans up on exit and SIGKILL crash',
    () async {
      final temp = await Directory.systemTemp.createTemp('atyaf-dbus-iso-');
      Process? dbusDaemon;
      Process? busPeer;
      try {
        dbusDaemon = await Process.start('dbus-daemon', [
          '--session',
          '--nofork',
          '--nopidfile',
          '--address=unix:tmpdir=${temp.path}',
          '--print-address=1',
        ]);
        final busAddress = await dbusDaemon.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first
            .timeout(const Duration(seconds: 5));
        unawaited(dbusDaemon.stderr.drain<void>());

        final peerReady = File('${temp.path}/peer-ready');
        final peerScript = File('${temp.path}/peer.py');
        await peerScript.writeAsString('''
import os, subprocess, sys, time
from gi.repository import Gio, GLib
loop = GLib.MainLoop()
conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)
for name in [
    'org.freedesktop.secrets',
    'org.kde.kwalletd6',
    'org.freedesktop.Notifications',
    'org.kde.StatusNotifierWatcher',
    'org.freedesktop.portal.Desktop',
]:
    Gio.bus_own_name_on_connection(conn, name, Gio.BusNameOwnerFlags.NONE, None, None)
open(sys.argv[1], 'w').write('ready')
loop.run()
''');
        // Fallback mock peer using gdbus / python if PyGObject is absent:
        final pythonGi = await Process.run('python3', [
          '-c',
          'import gi; gi.require_version("Gio", "2.0"); from gi.repository import Gio',
        ]);
        if (pythonGi.exitCode == 0) {
          busPeer = await Process.start(
            'python3',
            [peerScript.path, peerReady.path],
            environment: {...Platform.environment, 'DBUS_SESSION_BUS_ADDRESS': busAddress},
          );
          for (var i = 0; i < 100 && !await peerReady.exists(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          expect(await peerReady.exists(), isTrue);
        }

        final runtime = LinuxRuntime(
          environment: {
            'HOME': temp.path,
            'PATH': Platform.environment['PATH'] ?? '/usr/bin:/bin',
            'DBUS_SESSION_BUS_ADDRESS': busAddress,
          },
        );
        await Directory(runtime.root).create(recursive: true);
        final repo = LinuxRepository('${runtime.root}/library.sqlite');
        final processes = LinuxProcesses(runtime, repo);

        // 1. Missing xdg-dbus-proxy throws explicitly and never executes target.
        final blockedRuntime = LinuxRuntime(
          environment: {
            'HOME': temp.path,
            'PATH': '',
            'DBUS_SESSION_BUS_ADDRESS': busAddress,
          },
          dbusProxyExecutable: '',
        );
        await Directory(blockedRuntime.root).create(recursive: true);
        final blockedRepo = LinuxRepository(
          '${blockedRuntime.root}/library.sqlite',
        );
        final blockedProcesses = LinuxProcesses(blockedRuntime, blockedRepo);

        final probeOut = File('${temp.path}/probe.json');
        final probeScript = File('${temp.path}/probe.py');
        await probeScript.writeAsString('''#!/usr/bin/env python3
import json, os, stat, subprocess, sys
def query(dest):
    res = subprocess.run(
        ['gdbus', 'call', '--session', '--dest', dest, '--object-path', '/', '--method', 'org.freedesktop.DBus.Peer.Ping'],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=3
    )
    return res.returncode, res.stderr.strip()

def check_owner(name):
    res = subprocess.run(
        ['gdbus', 'call', '--session', '--dest', 'org.freedesktop.DBus', '--object-path', '/org/freedesktop/DBus', '--method', 'org.freedesktop.DBus.NameHasOwner', name],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=3
    )
    return res.returncode, res.stdout.strip(), res.stderr.strip()

addr = os.environ.get('DBUS_SESSION_BUS_ADDRESS', '')
sock = addr.removeprefix('unix:path=')
data = {
    'addr': addr,
    'sock_len': len(sock.encode('utf-8')),
    'sock_dir_mode': stat.S_IMODE(os.stat(os.path.dirname(sock)).st_mode),
    'secrets': check_owner('org.freedesktop.secrets'),
    'kwallet': check_owner('org.kde.kwalletd6'),
    'portal': check_owner('org.freedesktop.portal.Desktop'),
    'notifications': check_owner('org.freedesktop.Notifications'),
    'sni': check_owner('org.kde.StatusNotifierWatcher'),
}
open(sys.argv[1], 'w').write(json.dumps(data))
''');
        await Process.run('/usr/bin/chmod', ['755', probeScript.path]);
        final review = await runtime.inspect(probeScript.path);
        const app = Application(
          id: 'app',
          name: 'Probe',
          executable: '',
        );
        final realApp = Application(
          id: app.id,
          name: app.name,
          executable: review.path,
        );
        blockedRepo.saveApplication(realApp);
        await expectLater(
          blockedProcesses.launch(
            realApp,
            Profile(
              id: 'p-blocked',
              applicationId: app.id,
              name: 'Blocked',
              arguments: [probeOut.path],
              paths: const {'home': '{profile}/home'},
              trustedFingerprint: review.fingerprint,
              isolateKeyring: true,
            ),
          ),
          throwsA(isA<KeyringIsolationUnavailable>()),
        );
        expect(await probeOut.exists(), isFalse);
        blockedRepo.close();

        // 2. Active isolation filters Secrets/KWallet, allows portals/tray/notifications, cleans up on exit.
        repo.saveApplication(realApp);
        final profileExit = Profile(
          id: 'p-exit',
          applicationId: app.id,
          name: 'ExitClean',
          arguments: [probeOut.path],
          paths: const {'home': '{profile}/home'},
          trustedFingerprint: review.fingerprint,
          isolateKeyring: true,
        );
        repo.saveProfile(profileExit);
        await processes.launch(realApp, profileExit);
        await processes.waitForPendingExits();

        final result =
            jsonDecode(await probeOut.readAsString()) as Map<String, dynamic>;
        final expectedSock = runtime.dbusProxySocket('p-exit');
        expect(result['addr'], 'unix:path=$expectedSock');
        expect(result['sock_len'] as int, lessThan(108));
        expect(result['sock_dir_mode'], 0x1C0);
        // Secrets and KWallet are blocked (NameHasOwner returns ServiceUnknown or false / rc!=0, never true).
        expect((result['secrets'] as List)[1].toString(), isNot(contains('true')));
        expect((result['kwallet'] as List)[1].toString(), isNot(contains('true')));
        // Portal / Notifications / SNI calls pass through xdg-dbus-proxy (rc == 0).
        expect((result['portal'] as List)[0], 0);
        expect((result['notifications'] as List)[0], 0);
        expect((result['sni'] as List)[0], 0);
        if (busPeer != null) {
          expect((result['portal'] as List)[1], contains('true'));
          expect((result['notifications'] as List)[1], contains('true'));
          expect((result['sni'] as List)[1], contains('true'));
        }
        expect(await File(expectedSock).exists(), isFalse);
        expect(
          await Directory(runtime.dbusProxyDirectory('p-exit')).exists(),
          isFalse,
        );
        expect(_dbusProxyAliveForSocket(expectedSock), isFalse);

        // 3. Crash (SIGKILL) still cleans up xdg-dbus-proxy process and socket.
        final sleepScript = File('${temp.path}/sleep.sh');
        await sleepScript.writeAsString('#!/bin/sh\nexec sleep 30\n');
        await Process.run('/usr/bin/chmod', ['755', sleepScript.path]);
        final sleepReview = await runtime.inspect(sleepScript.path);
        final sleepApp = Application(
          id: 'sleep-app',
          name: 'Sleep',
          executable: sleepReview.path,
        );
        repo.saveApplication(sleepApp);
        final profileCrash = Profile(
          id: 'p-crash',
          applicationId: 'sleep-app',
          name: 'CrashTest',
          paths: const {'home': '{profile}/home'},
          trustedFingerprint: sleepReview.fingerprint,
          isolateKeyring: true,
        );
        repo.saveProfile(profileCrash);
        await processes.launch(sleepApp, profileCrash);
        final crashSock = runtime.dbusProxySocket('p-crash');
        expect(await File(crashSock).exists(), isTrue);
        expect(_dbusProxyAliveForSocket(crashSock), isTrue);
        final childPid = processes.pidFor('p-crash');
        expect(childPid, isNotNull);
        Process.killPid(childPid!, ProcessSignal.sigkill);
        await processes.waitForPendingExits();
        expect(await File(crashSock).exists(), isFalse);
        expect(
          await Directory(runtime.dbusProxyDirectory('p-crash')).exists(),
          isFalse,
        );
        expect(_dbusProxyAliveForSocket(crashSock), isFalse);

        await runtime.cleanupTemporary('p-exit');
        await runtime.cleanupTemporary('p-crash');
        repo.close();
      } finally {
        busPeer?.kill();
        dbusDaemon?.kill();
        await temp.delete(recursive: true);
      }
    },
  );
}
