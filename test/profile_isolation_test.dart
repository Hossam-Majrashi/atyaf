import 'dart:io';

import 'package:atyaf/core/l10n/app_localizations.dart';
import 'package:atyaf/features/profiles/services/profile_service.dart';
import 'package:atyaf/platform/linux/linux_archives.dart';
import 'package:atyaf/platform/linux/linux_backup.dart';
import 'package:atyaf/platform/linux/linux_processes.dart';
import 'package:atyaf/platform/linux/linux_repository.dart';
import 'package:atyaf/platform/linux/linux_runtime.dart';
import 'package:atyaf/screens/desktop/profile_editor.dart';
import 'package:atyaf/shared/models/library_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in ['en', 'ar']) {
    for (final apply in [false, true]) {
      testWidgets(
        'Isolate HOME $language confirm=$apply warns about sign-in, .gitconfig and .ssh',
        (tester) async {
          tester.view.physicalSize = const Size(800, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const profile = Profile(
            id: 'profile',
            applicationId: 'app',
            name: 'Work',
            arguments: ['--existing'],
            environment: {'CUSTOM': '1'},
            paths: {'data': '/custom/data'},
            trustedFingerprint: 'approved',
          );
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
                        profile: profile,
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
          final button = find.widgetWithText(
            OutlinedButton,
            language == 'en' ? 'Isolate HOME folder' : 'عزل مجلد HOME',
          );
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(saved, isNull);
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.textContaining('.gitconfig'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.textContaining('.ssh'),
            ),
            findsOneWidget,
          );
          await tester.tap(
            find
                .text(
                  apply
                      ? (language == 'en' ? 'Continue' : 'متابعة')
                      : (language == 'en' ? 'Cancel' : 'إلغاء'),
                )
                .last,
          );
          await tester.pumpAndSettle();
          expect(saved, isNull);
          await tester.tap(find.text(language == 'en' ? 'Save' : 'حفظ'));
          await tester.pumpAndSettle();
          expect(saved?.paths['home'], apply ? '{profile}/home' : '');
          expect(saved?.paths['data'], '/custom/data');
          expect(saved?.arguments, profile.arguments);
          expect(saved?.environment, profile.environment);
          expect(saved?.trustedFingerprint, 'approved');
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'Basic password store $language confirm=$apply warns about Keyring loss',
        (tester) async {
          tester.view.physicalSize = const Size(800, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const profile = Profile(
            id: 'profile',
            applicationId: 'app',
            name: 'Work',
            arguments: [
              '--user-data-dir={data}',
              '--password-store=gnome-libsecret',
              '--',
              '--password-store=keep',
            ],
            environment: {'CUSTOM': '1'},
            paths: {'home': '{profile}/home'},
            trustedFingerprint: 'approved',
          );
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
                        profile: profile,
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
          final button = find.widgetWithText(
            OutlinedButton,
            language == 'en'
                ? 'Electron/Chromium: use basic password store'
                : 'Electron/Chromium: استخدام مخزن كلمات المرور الأساسي',
          );
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.textContaining('Keyring'),
            ),
            findsOneWidget,
          );
          await tester.tap(
            find
                .text(
                  apply
                      ? (language == 'en' ? 'Continue' : 'متابعة')
                      : (language == 'en' ? 'Cancel' : 'إلغاء'),
                )
                .last,
          );
          await tester.pumpAndSettle();
          expect(saved, isNull);
          await tester.tap(find.text(language == 'en' ? 'Save' : 'حفظ'));
          await tester.pumpAndSettle();
          expect(
            saved?.arguments,
            apply
                ? [
                    '--user-data-dir={data}',
                    '--password-store=basic',
                    '--',
                    '--password-store=keep',
                  ]
                : profile.arguments,
          );
          expect(saved?.paths['home'], '{profile}/home');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test(
    '{profile}/home resolves, secures mode 0700, rejects traversal, preserves legacy profiles and survives backup/restore',
    () async {
      final temp = await Directory.systemTemp.createTemp('atyaf-home-iso-');
      try {
        final runtime = LinuxRuntime(environment: {'HOME': temp.path});
        await Directory(runtime.root).create(recursive: true);
        final repo = LinuxRepository('${runtime.root}/library.sqlite');
        final processes = LinuxProcesses(runtime, repo);
        final service = ProfileService(repo, runtime);
        final archives = LinuxArchives(
          runtime,
          File('assets/linux/archive_helper.py').absolute.path,
        );
        final backup = LinuxBackup(runtime, repo, archives, processes);

        final script = File('${temp.path}/write_home_state.sh');
        await script.writeAsString(
          '#!/bin/sh\nmkdir -p "\$HOME/.gemini/antigravity"\nprintf "%s" "\$1" > "\$HOME/.gemini/antigravity/account.txt"\n',
        );
        await Process.run('/usr/bin/chmod', ['755', script.path]);
        final review = await runtime.inspect(script.path);

        repo.saveApplication(
          Application(id: 'app', name: 'Agy', executable: review.path),
        );
        const legacy = Profile(id: 'legacy', applicationId: 'app', name: 'Old');
        final acct1 = Profile(
          id: 'acct1',
          applicationId: 'app',
          name: 'Account 1',
          arguments: ['first'],
          paths: {'home': '{profile}/home'},
          trustedFingerprint: review.fingerprint,
        );
        final acct2 = Profile(
          id: 'acct2',
          applicationId: 'app',
          name: 'Account 2',
          arguments: ['second'],
          paths: {'home': '{profile}/home'},
          trustedFingerprint: review.fingerprint,
        );
        await service.save(legacy);
        await service.save(acct1);
        await service.save(acct2);

        expect(runtime.environmentFor(legacy)['HOME'], temp.path);
        expect(
          runtime.environmentFor(acct1)['HOME'],
          '${runtime.profileRoot('acct1')}/home',
        );
        expect(
          () => service.save(
            const Profile(
              id: 'bad',
              applicationId: 'app',
              name: 'Bad',
              paths: {'home': '{profile}/../escape'},
            ),
          ),
          throwsArgumentError,
        );

        await processes.launch(
          repo.applications.single,
          repo.profiles.firstWhere((p) => p.id == 'acct1'),
        );
        await processes.launch(
          repo.applications.single,
          repo.profiles.firstWhere((p) => p.id == 'acct2'),
        );
        await processes.waitForPendingExits();

        final stat1 = await FileStat.stat('${runtime.profileRoot('acct1')}/home');
        final stat2 = await FileStat.stat('${runtime.profileRoot('acct2')}/home');
        expect(stat1.mode & 0x1FF, 0x1C0);
        expect(stat2.mode & 0x1FF, 0x1C0);
        expect(
          await File(
            '${runtime.profileRoot('acct1')}/home/.gemini/antigravity/account.txt',
          ).readAsString(),
          'first',
        );
        expect(
          await File(
            '${runtime.profileRoot('acct2')}/home/.gemini/antigravity/account.txt',
          ).readAsString(),
          'second',
        );
        expect(await Directory('${temp.path}/.gemini').exists(), isFalse);

        final archive = '${temp.path}/backup.tar.gz';
        await backup.export(archive);
        await backup.restore(archive);
        final restored = repo.profiles.firstWhere((p) => p.id == 'acct1');
        expect(restored.paths['home'], '{profile}/home');
        expect(
          runtime.environmentFor(restored)['HOME'],
          '${runtime.profileRoot('acct1')}/home',
        );

        repo.close();
      } finally {
        await temp.delete(recursive: true);
      }
    },
  );
}
