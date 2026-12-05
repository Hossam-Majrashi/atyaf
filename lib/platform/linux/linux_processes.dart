import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../shared/services/process_service.dart';
import '../../features/process_manager/services/process_journal.dart';
import '../../shared/models/library_models.dart';
import '../../shared/services/library_repository.dart';
import 'linux_commands.dart';
import 'linux_profile_windows.dart';
import 'linux_runtime.dart';
import '../../features/process_manager/services/profile_window_service.dart';

class LinuxProcesses implements ProcessService, ProfileWindowService {
  LinuxProcesses(this.runtime, this.repository, {this.windows})
    : journal = ProcessJournal(repository);
  final LinuxProfileWindows? windows;
  final ProcessJournal journal;
  final LinuxRuntime runtime;
  final LibraryRepository repository;
  final Map<String, Process> children = {};
  final Map<String, Future<int>> exits = {};
  final Set<Future<void>> pendingLaunches = {};
  bool get flatpak => Platform.environment.containsKey('FLATPAK_ID');
  String statusPath(String id) =>
      '${runtime.profileRoot(id)}/host-process.json';
  Map<String, dynamic>? hostState(String id) {
    try {
      return jsonDecode(File(statusPath(id)).readAsStringSync())
          as Map<String, dynamic>;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  bool matches(String id, Map<String, dynamic> record) {
    if (!flatpak) {
      return identity(record['pid'] as int) == record['identity'] &&
          record['identity'] != null;
    }
    final state = hostState(id);
    return state?['running'] == true &&
        state?['pid'] == record['pid'] &&
        state?['identity'] == record['identity'] &&
        DateTime.now().millisecondsSinceEpoch / 1000 -
                (state?['heartbeat'] as num? ?? 0) <
            10;
  }

  static final String? _bootId = _readBootId();

  static String? _readBootId() {
    try {
      return File('/proc/sys/kernel/random/boot_id').readAsStringSync().trim();
    } on FileSystemException {
      return null;
    }
  }

  static String? identity(int pid) {
    final boot = _bootId;
    if (boot == null) {
      return null;
    }
    try {
      final stat = File('/proc/$pid/stat').readAsStringSync();
      final fields = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
      if (fields.first == 'Z') {
        return null;
      }
      return '$boot:${fields[19]}';
    } on FileSystemException {
      return null;
    }
  }

  Map<String, dynamic>? active(String id) {
    for (final record in repository.openLaunches(id)) {
      if (record['stop'] == null && matches(id, record)) {
        return record;
      }
    }
    return null;
  }

  @override
  Future<void> activateWindow(String profileId) async {
    final record = active(profileId);
    if (record == null) return;
    await windows?.update(
      profileId,
      record['pid'] as int,
      record['identity'] as String,
      activate: true,
    );
  }

  bool ownsPendingStreams(Map<String, dynamic> record) =>
      record['supervisionPending'] == true &&
      record['supervisorPid'] is int &&
      record['supervisorIdentity'] is String &&
      identity(record['supervisorPid'] as int) == record['supervisorIdentity'];

  bool supervisionPending(String profileId) =>
      repository.openLaunches(profileId).any(ownsPendingStreams);

  @override
  bool isRunning(String profileId) =>
      active(profileId) != null || supervisionPending(profileId);
  @override
  int? pidFor(String profileId) => active(profileId)?['pid'] as int?;
  @override
  void reconcile() {
    final profileIds = repository.profiles.map((p) => p.id).toSet();
    for (final r in repository.openLaunches()) {
      final profileId = r['profileId'];
      if (profileId is! String || !profileIds.contains(profileId)) {
        continue;
      }
      if (r['stop'] == null &&
          !children.containsKey(profileId) &&
          !ownsPendingStreams(r) &&
          !matches(profileId, r)) {
        journal.interrupted(r['id'] as String);
      }
    }
  }

  @override
  Future<void> launch(Application application, Profile profile) => trackLaunch(
    () => repository.withExclusiveLock(() => _launch(application, profile)),
  );

  // Register before awaiting locks/preparation: closing during an in-flight
  // launch or restart must not destroy the supervisor before its pipes exist.
  Future<void> trackLaunch(Future<void> Function() action) async {
    final finished = Completer<void>();
    pendingLaunches.add(finished.future);
    try {
      await action();
    } finally {
      pendingLaunches.remove(finished.future);
      // Launch failures belong to their caller, not the shutdown waiter.
      finished.complete();
    }
  }

  Future<void> _launch(Application application, Profile profile) async {
    final review = await runtime.inspect(application.executable);
    if (profile.trustedFingerprint != review.fingerprint) {
      throw StateError('Executable approval required');
    }
    await runtime.prepare(profile);
    final lock = await File('${runtime.profileRoot(profile.id)}/launch.lock')
        .open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.exclusive);
      if (active(profile.id) != null) {
        throw ProfileAlreadyRunning();
      }
      if (children.containsKey(profile.id) || supervisionPending(profile.id)) {
        throw OutputStreamsPending();
      }
      final environment = runtime.environmentFor(profile);
      Process? dbusProxy;
      String? dbusSocketPath;
      Future<void> cleanupDbusProxy() async {
        final proxy = dbusProxy;
        dbusProxy = null;
        if (proxy != null) {
          try {
            await proxy.stdin.close();
          } catch (_) {}
          try {
            final exited = await proxy.exitCode
                .then((_) => true)
                .timeout(
                  const Duration(milliseconds: 500),
                  onTimeout: () => false,
                );
            if (!exited) {
              proxy.kill(ProcessSignal.sigterm);
              final terminated = await proxy.exitCode
                  .then((_) => true)
                  .timeout(
                    const Duration(milliseconds: 500),
                    onTimeout: () => false,
                  );
              if (!terminated) {
                proxy.kill(ProcessSignal.sigkill);
                await proxy.exitCode.timeout(
                  const Duration(milliseconds: 300),
                  onTimeout: () => -1,
                );
              }
            }
          } catch (_) {}
        }
        final sock = dbusSocketPath;
        dbusSocketPath = null;
        if (sock != null) {
          try {
            if (await FileSystemEntity.type(sock, followLinks: false) !=
                FileSystemEntityType.notFound) {
              await File(sock).delete();
            }
          } catch (_) {}
          try {
            final directory = Directory(p.dirname(sock));
            if (await FileSystemEntity.type(
                  directory.path,
                  followLinks: false,
                ) ==
                FileSystemEntityType.directory) {
              await directory.delete();
            }
          } catch (_) {}
        }
      }

      Map<String, dynamic>? dbusProxyRequest;
      try {
        if (profile.isolateKeyring) {
          final executable = await runtime.resolveDbusProxy();
          if (executable == null) {
            throw KeyringIsolationUnavailable();
          }
          final upstreamBus = environment['DBUS_SESSION_BUS_ADDRESS'] ?? '';
          if (upstreamBus.isNotEmpty) {
            final socketPath = runtime.dbusProxySocket(profile.id);
            if (flatpak) {
              dbusProxyRequest = {
                'executable': executable,
                'upstream': upstreamBus,
                'socket': socketPath,
                'arguments': LinuxRuntime.dbusProxyFilterArguments,
              };
            } else {
              dbusSocketPath = await runtime.prepareDbusProxySocket(profile.id);
              final startedProxy = await Process.start(executable, [
                upstreamBus,
                dbusSocketPath!,
                ...LinuxRuntime.dbusProxyFilterArguments,
              ], environment: runtime.host);
              dbusProxy = startedProxy;
              final proxyStderr = StringBuffer();
              var proxyExited = false;
              unawaited(startedProxy.stdout.drain<void>().catchError((_) {}));
              unawaited(
                startedProxy.stderr
                    .transform(utf8.decoder)
                    .listen(proxyStderr.write)
                    .asFuture<void>()
                    .catchError((_) {}),
              );
              unawaited(startedProxy.exitCode.then((_) => proxyExited = true));
              for (var i = 0; i < 250; i++) {
                if (await FileSystemEntity.type(
                      dbusSocketPath!,
                      followLinks: false,
                    ) !=
                    FileSystemEntityType.notFound) {
                  break;
                }
                if (proxyExited) {
                  throw StateError(
                    'xdg-dbus-proxy failed to start: ${proxyStderr.toString().trim()}',
                  );
                }
                await Future<void>.delayed(const Duration(milliseconds: 20));
              }
              if (await FileSystemEntity.type(
                    dbusSocketPath!,
                    followLinks: false,
                  ) ==
                  FileSystemEntityType.notFound) {
                throw StateError('Timed out waiting for xdg-dbus-proxy socket');
              }
              environment['DBUS_SESSION_BUS_ADDRESS'] =
                  'unix:path=$dbusSocketPath';
            }
          }
        }
        final workingDirectory = profile.workingDirectory.isEmpty
            ? File(review.path).parent.path
            : profile.workingDirectory;
        final requestPath =
            '${runtime.profileRoot(profile.id)}/host-request.json';
        if (flatpak) {
          if (await File(statusPath(profile.id)).exists()) {
            await File(statusPath(profile.id)).delete();
          }
          await LinuxCommands.writePrivateFile(
            requestPath,
            jsonEncode({
              'executable': review.path,
              'arguments': runtime.argumentsFor(profile),
              'environment': environment,
              'workingDirectory': workingDirectory,
              'status': statusPath(profile.id),
              'dbusProxy': ?dbusProxyRequest,
            }),
          );
        }
        final process = flatpak
            ? await Process.start('/usr/bin/flatpak-spawn', [
                '--host',
                '/usr/bin/python3',
                '${runtime.root}/process_helper.py',
                'launch',
                requestPath,
              ])
            : await Process.start(
                review.path,
                runtime.argumentsFor(profile),
                environment: environment,
                includeParentEnvironment: false,
                workingDirectory: workingDirectory,
              );
        process.stdin.close();
        children[profile.id] = process;
        final id = const Uuid().v4();
        final directory = Directory('${runtime.profileRoot(profile.id)}/logs');
        await directory.create(recursive: true);
        final outPath = '${directory.path}/$id.stdout.log';
        final errPath = '${directory.path}/$id.stderr.log';
        final streams = [
          capture(process.stdout, outPath),
          capture(process.stderr, errPath),
        ];
        if (flatpak) {
          for (var i = 0; i < 100 && hostState(profile.id) == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          if (hostState(profile.id) == null) {
            process.kill();
            await Future.wait(streams)
                .timeout(const Duration(seconds: 2), onTimeout: () => <void>[])
                .catchError((_) => <void>[]);
            children.remove(profile.id);
            throw StateError(
              'Host bridge failed to launch; inspect logs in $directory',
            );
          }
        }
        final state = flatpak ? hostState(profile.id) : null;
        journal.start(
          id: id,
          profileId: profile.id,
          pid: state?['pid'] as int? ?? process.pid,
          identity: state?['identity'] as String? ?? identity(process.pid),
          stdoutPath: outPath,
          stderrPath: errPath,
          executable: review.path,
          supervisorPid: pid,
          supervisorIdentity: identity(pid),
        );
        final windowBinding = windows?.update(
          profile.id,
          state?['pid'] as int? ?? process.pid,
          state?['identity'] as String? ?? identity(process.pid) ?? '',
          activate: false,
        );
        final completion = process.exitCode.then((code) async {
          await Future.wait([...streams, ?windowBinding]);
          await cleanupDbusProxy();
          journal.finish(
            id,
            flatpak ? (hostState(profile.id)?['exitCode'] as int? ?? code) : code,
          );
          children.remove(profile.id);
          exits.remove(profile.id);
          return code;
        });
        exits[profile.id] = completion;
        unawaited(completion);
      } catch (_) {
        await cleanupDbusProxy();
        rethrow;
      }
    } finally {
      await lock.unlock();
      await lock.close();
    }
  }

  Future<void> capture(Stream<List<int>> stream, String path) async {
    final sink = File(path).openWrite();
    try {
      await for (final chunk in stream) {
        sink.add(chunk);
        await sink.flush();
      }
    } finally {
      await sink.close();
    }
  }

  @override
  Future<void> stop(String profileId, {bool force = false}) async {
    final record = active(profileId);
    if (record == null) {
      return;
    }
    final pid = record['pid'] as int;
    if (!matches(profileId, record)) {
      throw StateError('Process identity changed');
    }
    if (flatpak) {
      final result = await Process.run('/usr/bin/flatpak-spawn', [
        '--host',
        '/usr/bin/python3',
        '${runtime.root}/process_helper.py',
        'signal',
        '$pid',
        record['identity'] as String,
        force ? 'force' : 'graceful',
      ]);
      if (result.exitCode != 0) {
        throw StateError(result.stderr.toString());
      }
    } else if (!Process.killPid(
      pid,
      force ? ProcessSignal.sigkill : ProcessSignal.sigterm,
    )) {
      throw StateError('Unable to signal process');
    }
    for (var i = 0; i < 50; i++) {
      if (!matches(profileId, record)) {
        // Stream persistence is awaited separately before supervisor shutdown.
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (force) {
      throw StateError('Process did not terminate');
    }
  }

  @override
  Future<void> waitForPendingExits({
    Duration? timeout = const Duration(seconds: 5),
  }) async {
    final pending = drainLocalSupervision();
    if (timeout == null) {
      await pending;
    } else {
      await pending.timeout(
        timeout,
        onTimeout: () => throw OutputStreamsPending(),
      );
    }
  }

  Future<void> drainLocalSupervision() async {
    while (pendingLaunches.isNotEmpty || exits.isNotEmpty) {
      await Future.wait<void>([
        ...pendingLaunches,
        ...exits.values.map((exit) => exit.then<void>((_) {})),
      ]);
    }
  }

  @override
  Future<void> restart(Application application, Profile profile) =>
      trackLaunch(() => restartLocal(application, profile));

  Future<void> restartLocal(Application application, Profile profile) async {
    await stop(profile.id);
    if (isRunning(profile.id)) {
      throw StateError(
        'Graceful stop timed out; force kill is a separate action',
      );
    }
    if (exits[profile.id] != null) {
      await exits[profile.id];
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await launch(application, profile);
  }
}
