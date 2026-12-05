import '../../features/home/services/library_controller.dart';
import '../../features/process_manager/services/profile_window_service.dart';
import '../../shared/services/process_service.dart';

/// Approved desktop shortcuts need no library window. Keep the supervisor alive
/// until output and exit status are persisted; approval still uses the normal UI.
Future<bool> launchDesktopShortcut(
  LibraryController library,
  String profileId, {
  List<String> loginArguments = const [],
}) async {
  final profile = library.repository.profiles
      .where((profile) => profile.id == profileId)
      .firstOrNull;
  if (profile == null) {
    throw StateError('Profile not found: $profileId');
  }
  Future<void> activateExisting() async {
    if (loginArguments.isNotEmpty) return;
    final processes = library.processes;
    if (processes is ProfileWindowService) {
      await (processes as ProfileWindowService).activateWindow(profile.id);
    }
  }

  if (library.processes.isRunning(profile.id)) {
    await activateExisting();
    return true;
  }
  final application = library.repository.applications
      .where((application) => application.id == profile.applicationId)
      .firstOrNull;
  if (application == null) {
    throw StateError('Application not found: ${profile.applicationId}');
  }
  if (await library.launcher.approval(profile, application) != null) {
    return false;
  }
  try {
    await library.launcher.launch(
      profile,
      application,
      loginArguments: loginArguments,
    );
  } on ProfileAlreadyRunning {
    // Another supervisor won the launch race under the library lock.
    await activateExisting();
    return true;
  } on OutputStreamsPending {
    // A local supervisor still owns output from the previous launch.
    await library.processes.waitForPendingExits(timeout: null);
    return true;
  } on KeyringIsolationUnavailable {
    // Open the window to display the explicit Keyring isolation warning.
    return false;
  }
  // Follow our actual completion, not SQLite's stop marker: another instance
  // can reconcile an exited PID before inherited output pipes reach EOF.
  // Hidden supervision has no shutdown deadline and must not retry the launch.
  await library.processes.waitForPendingExits(timeout: null);
  return true;
}
