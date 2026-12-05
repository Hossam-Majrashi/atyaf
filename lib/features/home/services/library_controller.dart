import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/services/crash_diagnostics.dart';

import '../../../shared/models/library_models.dart';
import '../../../shared/services/library_repository.dart';
import '../../../shared/services/runtime_service.dart';
import '../../applications/services/application_service.dart';
import '../../profiles/services/profile_service.dart';
import '../../archives/services/archive_service.dart';
import '../../backup/services/backup_service.dart';
import '../../desktop_entries/services/autostart_service.dart';
import '../../desktop_entries/services/desktop_entry_service.dart';
import '../../desktop_entries/services/terminal_command_service.dart';
import '../../launcher/services/launcher_service.dart';
import '../../logs/services/log_service.dart';
import '../../../shared/services/managed_storage_service.dart';
import '../../updates/services/update_service.dart';
import '../../../shared/services/process_service.dart';

class LibraryController extends ChangeNotifier {
  LibraryController({
    required this.repository,
    required this.runtime,
    required this.archives,
    required this.backup,
    required this.entries,
    required this.processes,
    required this.storage,
    CrashDiagnostics? diagnostics,
  }) {
    applicationsService = ApplicationService(repository, runtime, storage);
    updates = UpdateService(repository, runtime, processes, storage);
    profilesService = ProfileService(repository, runtime);
    launcher = LauncherService(repository, runtime, processes);
    logs = LogService(runtime, diagnostics: diagnostics);
    _lastSnapshot = _captureSnapshot();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      processes.reconcile();
      final next = _captureSnapshot();
      if (next != _lastSnapshot) {
        notifyListeners();
      }
    });
  }
  final LibraryRepository repository;
  final RuntimeService runtime;
  final ArchiveService archives;
  final BackupService backup;
  final DesktopEntryService entries;
  TerminalCommandService? get terminalCommands =>
      entries is TerminalCommandService
      ? entries as TerminalCommandService
      : null;
  AutostartService? get autostart =>
      entries is AutostartService ? entries as AutostartService : null;
  final ProcessService processes;
  final ManagedStorageService storage;
  late final UpdateService updates;
  late final ApplicationService applicationsService;
  late final ProfileService profilesService;
  late final LauncherService launcher;
  late final LogService logs;
  late final Timer timer;
  String? selectedId;
  late String _lastSnapshot;
  bool _disposed = false;

  String _captureSnapshot() {
    final openIds = repository
        .openLaunches()
        .map((record) => record['profileId'])
        .whereType<String>()
        .toSet()
        .toList()
      ..sort();
    final active = [
      for (final id in openIds)
        '$id:${processes.isRunning(id)}:${processes.pidFor(id)}',
    ].join(',');
    return '${repository.stateVersion}|$selectedId|$active';
  }

  @override
  void notifyListeners() {
    if (_disposed) {
      return;
    }
    _lastSnapshot = _captureSnapshot();
    super.notifyListeners();
  }
  List<Application> get applications => repository.applications;
  Application? get selected {
    final items = applications;
    return items.where((a) => a.id == selectedId).firstOrNull ??
        items.firstOrNull;
  }

  List<Profile> get profiles {
    final applicationId = selected?.id;
    return repository.profiles
        .where((v) => v.applicationId == applicationId)
        .toList();
  }

  void select(String? id) {
    selectedId = id;
    notifyListeners();
  }

  List<(Profile, Map<String, dynamic>)> get failedDiagnostics =>
      [
        for (final profile in repository.profiles)
          for (final record in repository.history(profile.id))
            if (record['stop'] != null &&
                record['diagnosticsDismissed'] != true &&
                (record['crashed'] == true || record['interrupted'] == true))
              (profile, record),
      ]..sort(
        (a, b) => (b.$2['start'] as String? ?? '').compareTo(
          a.$2['start'] as String? ?? '',
        ),
      );

  Future<void> clearDiagnostics({
    required List<String> errorIds,
    required List<Map<String, dynamic>> failedLaunches,
  }) async {
    await repository.withExclusiveLock(() async {
      repository.clearDiagnostics(
        errorIds: errorIds,
        failedLaunches: failedLaunches,
      );
    });
    notifyListeners();
  }

  void refresh() => notifyListeners();
  void reportError(Object error, StackTrace stack) {
    try {
      repository.recordError({
        'id': const Uuid().v4(),
        'time': DateTime.now().toIso8601String(),
        'detail': error.toString(),
        'stack': stack.toString(),
      });
    } catch (failure) {
      debugPrint('$error\n$stack\nError journal failure: $failure');
    }
  }

  Future<void> deleteProfile(Profile profile) =>
      repository.withExclusiveLock(() => _deleteProfile(profile));
  Future<void> _deleteProfile(Profile profile) async {
    if (processes.isRunning(profile.id)) {
      throw StateError('Stop profile before deletion');
    }
    await autostart?.removeAutostart(profile.id);
    await entries.remove(profile.id);
    await terminalCommands?.removeTerminalCommands(profile.id);
    await runtime.cleanupTemporary(profile.id);
    await runtime.deleteManaged(runtime.profileRoot(profile.id));
    repository.removeProfile(profile.id);
    notifyListeners();
  }

  Future<void> deleteApplication(Application application) =>
      repository.withExclusiveLock(() => _deleteApplication(application));
  Future<void> _deleteApplication(Application application) async {
    final items = repository.profiles
        .where((p) => p.applicationId == application.id)
        .toList();
    if (items.any((p) => processes.isRunning(p.id))) {
      throw StateError('Stop all profiles before deletion');
    }
    for (final profile in items) {
      await _deleteProfile(profile);
    }
    await runtime.deleteApplicationFiles(application);
    repository.removeApplication(application.id);
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    timer.cancel();
    super.dispose();
  }
}
