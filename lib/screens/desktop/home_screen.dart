import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/l10n/app_localizations.dart';
import '../../features/archives/services/archive_service.dart';
import '../../features/home/services/library_controller.dart';
import '../../shared/services/managed_storage_service.dart';
import '../../shared/services/process_service.dart';
import '../../shared/services/library_repository.dart';
import '../../features/updates/services/update_service.dart';
import '../../features/settings/services/preferences_service.dart';
import '../../shared/models/library_models.dart';
import '../../shared/widgets/desktop_content.dart';
import 'logs_screen.dart';
import 'errors_screen.dart';
import 'application_editor.dart';
import 'application_icon_image.dart';
import 'application_icon_picker.dart';
import 'application_browser.dart';
import 'profile_editor.dart';
import 'settings_screen.dart';
import 'terminal_command_dialog.dart';
import 'autostart_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.library,
    required this.preferences,
    this.launchProfileId,
    this.loginArguments = const [],
  });
  final LibraryController library;
  final PreferencesService preferences;
  final String? launchProfileId;
  final List<String> loginArguments;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool active = false;
  bool busy = false;
  bool get locked => active || busy;
  LibraryController get library => widget.library;
  @override
  void initState() {
    super.initState();
    if (widget.launchProfileId != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => perform(() async {
          final profile = library.repository.profiles
              .where((v) => v.id == widget.launchProfileId)
              .firstOrNull;
          if (profile == null) {
            throw StateError('Profile not found: ${widget.launchProfileId}');
          }
          library.select(profile.applicationId);
          await launch(profile, loginArguments: widget.loginArguments);
        }),
      );
    }
  }

  Future<T> runBusy<T>(Future<T> Function() operation) async {
    if (mounted) {
      setState(() => busy = true);
    }
    try {
      return await operation();
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> perform(
    Future<void> Function() operation, {
    bool showProgress = false,
  }) async {
    if (locked) {
      return;
    }
    setState(() {
      active = true;
      if (showProgress) {
        busy = true;
      }
    });
    try {
      await operation();
      library.refresh();
    } on LibraryBusy {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).libraryBusyAdvice),
          ),
        );
      }
    } on ProfileAlreadyRunning {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).profileAlreadyRunning),
          ),
        );
      }
    } on OutputStreamsPending {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).outputStreamsPending),
          ),
        );
      }
    } on ApplicationRunning {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).updateRunning)),
        );
      }
    } on UnsupportedArchiveFormat {
      if (mounted) {
        final l = AppLocalizations.of(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.unsupportedPortableArchive)));
      }
    } on KeyringIsolationUnavailable {
      if (mounted) {
        final l = AppLocalizations.of(context);
        await showDialog<void>(
          context: context,
          builder: (context) => DesktopDialog(
            title: l.isolateKeyringLabel,
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.close),
              ),
            ],
            children: [Text(l.keyringProxyMissingLaunchError)],
          ),
        );
      }
    } catch (error, stack) {
      library.reportError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).error(error.toString())),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          active = false;
          busy = false;
        });
      }
    }
  }

  Future<bool> confirm(String title, String message) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(title),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<String?> nameDialog(String initial) => showDialog<String>(
    context: context,
    builder: (_) => _ApplicationNameDialog(initial: initial),
  );

  String? appImageIconNotice(ManagedSource? source) {
    final l = AppLocalizations.of(context);
    return switch (source?.appImageIconStatus) {
      'missing_tool' => l.appImageIconToolMissing,
      'unsupported' => l.appImageIconUnsupported,
      'no_icon' || 'unavailable' => l.appImageIconUnavailable,
      _ => null,
    };
  }

  Future<String?> chooseExecutable(ManagedSource source) async {
    final files = source.executables;
    final reviews = await runBusy(() async {
      final list = <ExecutableReview>[];
      for (final relative in files) {
        list.add(await library.storage.review(source, relative));
      }
      return list;
    });
    if (!mounted) {
      return null;
    }
    final l = AppLocalizations.of(context);
    if (files.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.noExecutables)));
      return null;
    }
    return showDialog<String>(
      context: context,
      builder: (context) => DesktopDialog(
        title: l.chooseExecutable,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
        ],
        children: [
          Text(l.managedLinksHelp),
          if (source.isExecutable) ...[
            const SizedBox(height: 12),
            Text(l.executableImportHelp),
          ],
          if (source.isAppImage) ...[
            const SizedBox(height: 12),
            Text(l.appImageHelp),
          ],
          const SizedBox(height: 16),
          for (var index = 0; index < files.length; index++)
            ListTile(
              leading: const Icon(Icons.terminal_rounded),
              title: Text(files[index]),
              subtitle: Text(
                l.executableCandidate(
                  files[index],
                  reviews[index].size,
                  reviews[index].mode,
                ),
              ),
              onTap: () => Navigator.pop(context, files[index]),
            ),
        ],
      ),
    );
  }

  Future<String?> pickAppImage() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: AppLocalizations.of(context).appImage,
      type: FileType.custom,
      allowedExtensions: const ['AppImage', 'appimage', 'APPIMAGE'],
      allowMultiple: false,
      withData: false,
    );
    return result?.files.single.path;
  }

  Future<String?> pickArchive() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: AppLocalizations.of(context).archive,
      type: FileType.custom,
      allowedExtensions: ArchiveFormat.pickerExtensions,
      allowMultiple: false,
      withData: false,
    );
    return result?.files.single.path;
  }

  Future<String?> pickExecutable() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: AppLocalizations.of(context).executable,
      allowMultiple: false,
      withData: false,
    );
    return result?.files.single.path;
  }

  Future<void> add(String kind) async {
    final l = AppLocalizations.of(context);
    String? executable;
    ManagedSource? staged;
    try {
      if (kind == 'folder') {
        final directory = await FilePicker.platform.getDirectoryPath(
          dialogTitle: l.folder,
        );
        if (directory == null) {
          return;
        }
        final source = await runBusy(
          () => library.storage.stage(directory, archive: false),
        );
        staged = source;
        executable = await chooseExecutable(source);
      } else if (kind == 'appimage') {
        final path = await pickAppImage();
        if (path == null) {
          return;
        }
        final source = await runBusy(() => library.storage.stageAppImage(path));
        staged = source;
        executable = await chooseExecutable(source);
      } else {
        final path = kind == 'archive'
            ? await pickArchive()
            : await pickExecutable();
        if (path == null) {
          return;
        }
        if (kind == 'archive') {
          final source = await runBusy(
            () => library.storage.stage(path, archive: true),
          );
          staged = source;
          executable = await chooseExecutable(source);
        } else {
          final source = await runBusy(
            () => library.storage.stageExecutable(path),
          );
          staged = source;
          executable = await chooseExecutable(source);
        }
      }
      if (executable == null || !mounted) {
        return;
      }
      final source = staged;
      final selectedIcon = await showDialog<String>(
        context: context,
        builder: (_) => ApplicationIconPicker(
          root: source.root,
          entries: library.entries,
          notice: appImageIconNotice(source),
        ),
      );
      if (selectedIcon == null || !mounted) {
        return;
      }
      final iconPng = selectedIcon.isEmpty ? null : selectedIcon;
      final name = await nameDialog(
        kind == 'appimage'
            ? p.basenameWithoutExtension(source.source)
            : p.basename(executable),
      );
      if (name == null) {
        return;
      }
      final app = await runBusy(
        () => library.applicationsService.addManaged(
          name,
          staged!,
          executable!,
          iconPng: iconPng,
        ),
      );
      library.select(app.id);
    } finally {
      if (staged != null) {
        await runBusy(() => library.storage.discard(staged!));
      }
    }
  }

  Future<void> updateApplication(Application app) async {
    final l = AppLocalizations.of(context);
    if (library.updates.isRunning(app)) {
      if (!await confirm(l.stop, l.updateRunning)) {
        return;
      }
      await runBusy(() async {
        for (final profile in library.repository.profiles.where(
          (item) => item.applicationId == app.id,
        )) {
          if (library.processes.isRunning(profile.id)) {
            await library.processes.stop(profile.id);
          }
        }
      });
      if (library.updates.isRunning(app)) {
        throw ApplicationRunning();
      }
    }
    if (!mounted) {
      return;
    }
    final kind = await showDialog<String>(
      context: context,
      builder: (context) => DesktopDialog(
        title: l.updateSource,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
        ],
        children: [
          Text(l.updateHelp),
          const SizedBox(height: 20),
          ListTile(
            leading: const Icon(Icons.terminal_rounded),
            title: Text(l.executable),
            subtitle: Text(l.executableFormats),
            onTap: () => Navigator.pop(context, 'executable'),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open_rounded),
            title: Text(l.folder),
            subtitle: Text(l.folderFormats),
            onTap: () => Navigator.pop(context, 'folder'),
          ),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(l.archive),
            subtitle: Text(l.archiveFormats),
            onTap: () => Navigator.pop(context, 'archive'),
          ),
          ListTile(
            leading: const Icon(Icons.apps_rounded),
            title: Text(l.appImage),
            subtitle: Text(l.appImageFormats),
            onTap: () => Navigator.pop(context, 'appimage'),
          ),
        ],
      ),
    );
    if (kind == null) {
      return;
    }
    final String? path;
    if (kind == 'folder') {
      path = await FilePicker.platform.getDirectoryPath(dialogTitle: l.folder);
    } else if (kind == 'appimage') {
      path = await pickAppImage();
    } else {
      path = kind == 'archive' ? await pickArchive() : await pickExecutable();
    }
    if (path == null) {
      return;
    }
    final sourcePath = path;
    final staged = await runBusy(
      () => kind == 'appimage'
          ? library.storage.stageAppImage(sourcePath)
          : kind == 'executable'
          ? library.storage.stageExecutable(sourcePath)
          : library.storage.stage(sourcePath, archive: kind == 'archive'),
    );
    try {
      final relative =
          library.updates.preferredExecutable(app, staged) ??
          await chooseExecutable(staged);
      if (relative == null || !mounted) {
        return;
      }
      await runBusy(() => library.storage.review(staged, relative));
      if (!mounted) {
        return;
      }
      final allowed = await showDialog<bool>(
        context: context,
        builder: (context) => DesktopDialog(
          title: l.updateSummary,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.update),
            ),
          ],
          children: [
            Text(l.source, style: Theme.of(context).textTheme.titleMedium),
            SelectableText(p.basename(sourcePath)),
            SelectableText(sourcePath),
            const SizedBox(height: 20),
            Text(l.executable, style: Theme.of(context).textTheme.titleMedium),
            SelectableText(relative),
            const SizedBox(height: 20),
            Text(l.updateHelp),
            if (staged.isExecutable) ...[
              const SizedBox(height: 12),
              Text(l.executableImportHelp),
            ],
            if (appImageIconNotice(staged) case final notice?) ...[
              const SizedBox(height: 12),
              Text(notice),
            ],
          ],
        ),
      );
      if (allowed != true) {
        return;
      }
      final updated = await runBusy(
        () => library.updates.update(app, staged, relative),
      );
      if (app.iconPng != updated.iconPng || app.iconPng == null) {
        await runBusy(
          () => library.repository.withExclusiveLock(() async {
            final current = library.repository.applications
                .where((item) => item.id == updated.id)
                .firstOrNull;
            if (current != null) {
              await library.entries.refreshIcons(
                current,
                library.repository.profiles
                    .where((profile) => profile.applicationId == current.id)
                    .toList(),
              );
            }
          }),
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.updateSuccess)));
      }
    } finally {
      await runBusy(() => library.storage.discard(staged));
    }
  }

  Future<void> editProfile([Profile? existing]) async {
    final app = library.selected;
    if (app == null) {
      return;
    }
    await showDialog<Profile>(
      context: context,
      builder: (context) => ProfileEditor(
        applicationId: app.id,
        hasX11Display: library.runtime.hasX11Display,
        hasDbusProxy: library.runtime.hasDbusProxy,
        profile: existing,
        saveProfile: (profile) async {
          await library.profilesService.save(profile);
          await library.entries.create(app, profile);
        },
        onError: library.reportError,
      ),
    );
  }

  Future<void> launch(
    Profile profile, {
    bool restart = false,
    List<String> loginArguments = const [],
  }) async {
    final app = library.repository.applications
        .where((v) => v.id == profile.applicationId)
        .firstOrNull;
    if (app == null) {
      return;
    }
    final review = await runBusy(() => library.launcher.approval(profile, app));
    if (!mounted) {
      return;
    }
    if (review != null) {
      final l = AppLocalizations.of(context);
      final allowed = await showDialog<bool>(
        context: context,
        builder: (context) => DesktopDialog(
          title: l.securityTitle,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.trustLaunch),
            ),
          ],
          children: [
            Text(l.securityWarning),
            const SizedBox(height: 24),
            SelectableText(
              l.fileReview(review.path, review.owner, review.size, review.mode),
            ),
          ],
        ),
      );
      if (allowed != true) {
        return;
      }
    }
    await runBusy(
      () => library.launcher.launch(
        profile,
        app,
        approval: review,
        restart: restart,
        loginArguments: loginArguments,
      ),
    );
  }

  Widget applicationList(List<Application> applications) => ApplicationBrowser(
    applications: applications,
    selectedId: library.selected?.id,
    onSelected: library.select,
  );

  Future<void> chooseApplication(List<Application> applications) async {
    final l = AppLocalizations.of(context);
    final id = await showDialog<String>(
      context: context,
      builder: (context) => DesktopDialog(
        title: l.library,
        body: ApplicationBrowser(
          applications: applications,
          selectedId: library.selected?.id,
          onSelected: (id) => Navigator.pop(context, id),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
        ],
      ),
    );
    if (id != null && mounted) library.select(id);
  }

  Future<void> enableIsolation(Profile profile) async {
    final l = AppLocalizations.of(context);
    if (!await confirm(l.enableIsolation, l.enableIsolationConfirm) ||
        !mounted) {
      return;
    }
    final home = profile.paths['home'];
    final updated = Profile.fromJson({
      ...profile.toJson(),
      'paths': {
        ...profile.paths,
        'home': home != null && home.trim().isNotEmpty
            ? home
            : '{profile}/home',
      },
      'isolateKeyring': true,
    });
    await runBusy(() async {
      await library.profilesService.save(updated);
      final app = library.repository.applications
          .where((v) => v.id == updated.applicationId)
          .firstOrNull;
      if (app != null) {
        await library.entries.create(app, updated);
      }
    });
    notifyDone();
  }

  Widget profileCard(Profile profile, AppLocalizations l) {
    final running = library.processes.isRunning(profile.id);
    final pending = running && library.processes.pidFor(profile.id) == null;
    final needsIsolation =
        profile.paths['home']?.trim().isNotEmpty != true ||
        !profile.isolateKeyring;
    final missingProxyWarning =
        profile.isolateKeyring && !library.runtime.hasDbusProxy;
    final scheme = Theme.of(context).colorScheme;
    final lightButtonStyle = OutlinedButton.styleFrom(
      backgroundColor: scheme.surface.withValues(alpha: 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      profile.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    tooltip: l.edit,
                    enabled: !locked,
                    onSelected: (action) {
                      if (action == 'logs') {
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                LogsScreen(library: library, profile: profile),
                          ),
                        );
                        return;
                      }
                      perform(() async {
                        switch (action) {
                          case 'edit':
                            await editProfile(profile);
                          case 'delete':
                            if (await confirm(l.delete, l.deleteConfirm)) {
                              await runBusy(
                                () => library.deleteProfile(profile),
                              );
                            }
                          case 'shortcut':
                            await runBusy(() => createShortcut(profile));
                          case 'terminal':
                            await terminalCommand(profile);
                          case 'autostart':
                            await autostart(profile);
                          case 'removeShortcut':
                            await runBusy(
                              () => library.entries.remove(profile.id),
                            );
                            notifyDone();
                          case 'force':
                            if (await confirm(l.forceKill, l.forceConfirm)) {
                              await runBusy(
                                () => library.processes.stop(
                                  profile.id,
                                  force: true,
                                ),
                              );
                            }
                        }
                      });
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text(l.edit)),
                      PopupMenuItem(value: 'logs', child: Text(l.logs)),
                      PopupMenuItem(value: 'shortcut', child: Text(l.shortcut)),
                      if (library.terminalCommands != null)
                        PopupMenuItem(
                          value: 'terminal',
                          child: Text(l.terminalCommand),
                        ),
                      if (library.autostart != null)
                        PopupMenuItem(
                          value: 'autostart',
                          child: Text(l.autostart),
                        ),
                      PopupMenuItem(
                        value: 'removeShortcut',
                        child: Text(l.removeShortcut),
                      ),
                      if (running && !pending)
                        PopupMenuItem(value: 'force', child: Text(l.forceKill)),
                      if (!running)
                        PopupMenuItem(value: 'delete', child: Text(l.delete)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: running
                        ? scheme.primary.withValues(alpha: 0.14)
                        : Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: running
                          ? scheme.primary.withValues(alpha: 0.4)
                          : scheme.outline,
                    ),
                  ),
                  child: Text(
                    pending
                        ? l.supervisionPending
                        : (running ? l.running : l.stopped),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: running
                          ? scheme.primary
                          : scheme.onSurface.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ),
              if (missingProxyWarning) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l.keyringProxyMissingWarning,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: locked || pending
                        ? null
                        : () => perform(
                            () => running
                                ? runBusy(
                                    () => library.processes.stop(profile.id),
                                  )
                                : launch(profile),
                          ),
                    icon: Icon(
                      running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    ),
                    label: Text(running ? l.stop : l.launch),
                  ),
                  OutlinedButton.icon(
                    style: lightButtonStyle,
                    onPressed: locked
                        ? null
                        : () => perform(
                            () => createShortcut(profile),
                            showProgress: true,
                          ),
                    icon: const Icon(Icons.app_shortcut_rounded),
                    label: Text(l.shortcut),
                  ),
                  if (library.terminalCommands != null)
                    OutlinedButton.icon(
                      style: lightButtonStyle,
                      onPressed: locked
                          ? null
                          : () => perform(() => terminalCommand(profile)),
                      icon: const Icon(Icons.terminal_rounded),
                      label: Text(l.terminalCommand),
                    ),
                  if (library.autostart != null)
                    OutlinedButton.icon(
                      style: lightButtonStyle,
                      onPressed: locked
                          ? null
                          : () => perform(() => autostart(profile)),
                      icon: const Icon(Icons.power_settings_new_rounded),
                      label: Text(l.autostart),
                    ),
                  if (needsIsolation)
                    OutlinedButton.icon(
                      style: lightButtonStyle,
                      onPressed: locked || running
                          ? null
                          : () => perform(() => enableIsolation(profile)),
                      icon: const Icon(Icons.shield_outlined),
                      label: Text(l.enableIsolation),
                    ),
                  if (running && !pending)
                    OutlinedButton.icon(
                      style: lightButtonStyle,
                      onPressed: locked
                          ? null
                          : () => perform(() => launch(profile, restart: true)),
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: Text(l.restart),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> autostart(Profile profile) => showDialog<void>(
    context: context,
    builder: (_) => AutostartDialog(library: library, profile: profile),
  );

  Future<void> terminalCommand(Profile profile) => showDialog<void>(
    context: context,
    builder: (_) => TerminalCommandDialog(library: library, profile: profile),
  );

  Future<void> createShortcut(Profile profile) async {
    final application = library.repository.applications
        .where((application) => application.id == profile.applicationId)
        .firstOrNull;
    if (application == null) {
      return;
    }
    await library.entries.create(application, profile);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).shortcutUpdated)),
      );
    }
  }

  void notifyDone() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).done)),
      );
    }
  }

  Widget profilePanel(AppLocalizations l) {
    final app = library.selected;
    if (app == null) {
      return Center(child: Text(l.selectApplication));
    }
    final profiles = library.profiles;
    final scheme = Theme.of(context).colorScheme;
    final mutedStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: scheme.onSurface.withValues(alpha: 0.72));
    return CustomScrollView(
      key: ValueKey(app.id),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: app.iconPng == null
                        ? Icon(
                            app.portableRoot == null
                                ? Icons.apps_rounded
                                : Icons.inventory_2_outlined,
                          )
                        : ApplicationIconImage(
                            encoded: app.iconPng!,
                            width: 36,
                            height: 36,
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      app.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    tooltip: l.edit,
                    enabled: !locked,
                    onSelected: (value) => perform(() async {
                      if (value == 'delete') {
                        if (await confirm(
                          l.delete,
                          l.deleteApplicationConfirm,
                        )) {
                          await runBusy(() => library.deleteApplication(app));
                        }
                      } else if (value == 'update') {
                        await updateApplication(app);
                      } else {
                        final updated = await showDialog<Application>(
                          context: context,
                          builder: (context) => ApplicationEditor(
                            application: app,
                            entries: library.entries,
                          ),
                        );
                        if (updated != null) {
                          await runBusy(() async {
                            final review = await library.runtime.inspect(
                              updated.executable,
                            );
                            final saved = Application(
                              id: updated.id,
                              name: updated.name,
                              executable: review.path,
                              portableRoot: updated.portableRoot,
                              executableRelative: updated.executableRelative,
                              wmClass: updated.wmClass,
                              iconPng:
                                  updated.iconPng ??
                                  (updated.iconAutomatic &&
                                          updated.portableRoot != null
                                      ? await library.entries.readImage(
                                          p.join(
                                            updated.portableRoot!,
                                            '.DirIcon',
                                          ),
                                        )
                                      : null),
                              iconAutomatic: updated.iconAutomatic,
                            );
                            await library.repository.withExclusiveLock(
                              () async {
                                library.repository.saveApplication(saved);
                                if (app.iconPng != saved.iconPng) {
                                  await library.entries.refreshIcons(
                                    saved,
                                    library.repository.profiles
                                        .where(
                                          (profile) =>
                                              profile.applicationId == saved.id,
                                        )
                                        .toList(),
                                  );
                                }
                              },
                            );
                          });
                        }
                      }
                    }),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'update', child: Text(l.update)),
                      PopupMenuItem(value: 'edit', child: Text(l.edit)),
                      PopupMenuItem(value: 'delete', child: Text(l.delete)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                app.executable,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: mutedStyle,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outline),
                  ),
                  child: Text(
                    app.portableRoot == null
                        ? l.externalApplication
                        : l.managedApplication,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: mutedStyle,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 12,
                spacing: 16,
                children: [
                  Text(
                    l.profiles,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  OutlinedButton.icon(
                    onPressed: locked
                        ? null
                        : () => perform(() => editProfile()),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(l.newProfile),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l.desktopIntegrationHelp, style: mutedStyle),
              const SizedBox(height: 16),
            ],
          ),
        ),
        if (profiles.isEmpty)
          SliverToBoxAdapter(child: Center(child: Text(l.emptyProfiles)))
        else
          SliverList.builder(
            itemCount: profiles.length,
            itemBuilder: (context, index) => KeyedSubtree(
              key: ValueKey(profiles[index].id),
              child: profileCard(profiles[index], l),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'assets/icon/icon.png',
              width: 36,
              height: 36,
              semanticLabel: l.appName,
            ),
            const SizedBox(width: 12),
            Flexible(child: Text(l.appName)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l.errors,
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: locked
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ErrorsScreen(library: library),
                    ),
                  ),
          ),
          IconButton(
            tooltip: l.settings,
            onPressed: locked
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(
                        preferences: widget.preferences,
                        library: library,
                      ),
                    ),
                  ),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: DesktopContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 20,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.library,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(l.isolationNotice),
                  ],
                ),
                PopupMenuButton<String>(
                  enabled: !locked,
                  tooltip: l.addApplication,
                  onSelected: (kind) => perform(() => add(kind)),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'executable',
                      child: ListTile(
                        title: Text(l.executable),
                        subtitle: Text(l.executableFormats),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'folder',
                      child: ListTile(
                        title: Text(l.folder),
                        subtitle: Text(l.folderFormats),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: ListTile(
                        title: Text(l.archive),
                        subtitle: Text(l.archiveFormats),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'appimage',
                      child: ListTile(
                        title: Text(l.appImage),
                        subtitle: Text(l.appImageFormats),
                      ),
                    ),
                  ],
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l.addApplication,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 4,
              child: busy
                  ? LinearProgressIndicator(semanticsLabel: l.busy)
                  : null,
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: library,
                builder: (context, _) => LayoutBuilder(
                  builder: (context, constraints) {
                    final applications = library.applications;
                    if (applications.isEmpty) {
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.layers_outlined,
                                size: 72,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(height: 20),
                              Text(
                                l.emptyLibrary,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l.emptyLibraryDetail,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    if (constraints.maxWidth >= 940) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 250,
                            child: applicationList(applications),
                          ),
                          const SizedBox(width: 32),
                          Expanded(child: profilePanel(l)),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => chooseApplication(applications),
                            child: InputDecorator(
                              decoration: InputDecoration(labelText: l.library),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      library.selected!.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const Icon(Icons.arrow_drop_down_rounded),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Expanded(child: profilePanel(l)),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplicationNameDialog extends StatefulWidget {
  const _ApplicationNameDialog({required this.initial});
  final String initial;
  @override
  State<_ApplicationNameDialog> createState() => _ApplicationNameDialogState();
}

class _ApplicationNameDialogState extends State<_ApplicationNameDialog> {
  late final controller = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.name),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: l.name),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (controller.text.trim().isNotEmpty) {
              Navigator.pop(context, controller.text.trim());
            }
          },
          child: Text(l.save),
        ),
      ],
    );
  }
}
