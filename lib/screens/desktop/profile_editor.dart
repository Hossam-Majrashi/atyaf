import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_localizations.dart';
import '../../shared/models/library_models.dart';
import '../../shared/widgets/desktop_content.dart';

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({
    super.key,
    required this.applicationId,
    required this.saveProfile,
    this.profile,
    this.onError,
    this.hasX11Display = false,
    this.hasDbusProxy = true,
  });
  final String applicationId;
  final Future<void> Function(Profile) saveProfile;
  final Profile? profile;
  final bool hasX11Display;
  final bool hasDbusProxy;
  final void Function(Object, StackTrace)? onError;
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final name = TextEditingController(text: widget.profile?.name);
  late final arguments = TextEditingController(
    text: jsonEncode(widget.profile?.arguments ?? []),
  );
  late final environment = TextEditingController(
    text: jsonEncode(widget.profile?.environment ?? {}),
  );
  late final working = TextEditingController(
    text: widget.profile?.workingDirectory,
  );
  late final paths = {
    for (final key in ['config', 'data', 'cache', 'state', 'temp', 'home'])
      key: TextEditingController(
        text:
            widget.profile?.paths[key] ??
            (key == 'home' && widget.profile == null ? '{profile}/home' : ''),
      ),
  };
  late bool isolateKeyring = widget.profile?.isolateKeyring ?? true;
  String? error;

  void _onHomeChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    paths['home']!.addListener(_onHomeChanged);
  }

  @override
  void dispose() {
    paths['home']!.removeListener(_onHomeChanged);
    for (final controller in [
      name,
      arguments,
      environment,
      working,
      ...paths.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    try {
      final args = List<String>.from(jsonDecode(arguments.text) as List);
      final env = Map<String, String>.from(jsonDecode(environment.text) as Map);
      if (name.text.trim().isEmpty) {
        throw const FormatException();
      }
      final profile = Profile(
        id: widget.profile?.id ?? const Uuid().v4(),
        applicationId: widget.applicationId,
        name: name.text.trim(),
        arguments: args,
        environment: env,
        workingDirectory: working.text,
        paths: {for (final e in paths.entries) e.key: e.value.text},
        trustedFingerprint: widget.profile?.trustedFingerprint ?? '',
        isolateKeyring: isolateKeyring,
      );
      await widget.saveProfile(profile);
      if (mounted) {
        Navigator.pop(context, profile);
      }
    } catch (failure, stack) {
      if (failure is! FormatException &&
          failure is! TypeError &&
          failure is! ArgumentError) {
        widget.onError?.call(failure, stack);
      }
      if (mounted) {
        setState(() => error = AppLocalizations.of(context).invalidInput);
      }
    }
  }

  Future<bool> _confirmOption(String title, String message) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(child: Text(message)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.next),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _setPasswordStore(
    String title,
    String message,
    String store,
  ) async {
    final l = AppLocalizations.of(context);
    if (!await _confirmOption(title, message) || !mounted) return;
    try {
      final args = List<String>.from(jsonDecode(arguments.text) as List);
      final kept = <String>[];
      final separator = args.indexOf('--');
      final options = separator < 0 ? args : args.sublist(0, separator);
      final positional = separator < 0 ? <String>[] : args.sublist(separator);
      for (var index = 0; index < options.length; index++) {
        if (options[index] == '--password-store') {
          // Replace both supported command-line forms, not unrelated flags.
          if (index + 1 < options.length &&
              !options[index + 1].startsWith('--')) {
            index++;
          }
        } else if (!options[index].startsWith('--password-store=')) {
          kept.add(options[index]);
        }
      }
      arguments.text = jsonEncode([
        ...kept,
        '--password-store=$store',
        ...positional,
      ]);
      setState(() => error = null);
    } catch (_) {
      setState(() => error = l.invalidInput);
    }
  }

  Future<void> useSecretService() {
    final l = AppLocalizations.of(context);
    return _setPasswordStore(
      l.useSecretService,
      l.secretServiceConfirm,
      'gnome-libsecret',
    );
  }

  Future<void> useBasicPasswordStore() {
    final l = AppLocalizations.of(context);
    return _setPasswordStore(
      l.useBasicPasswordStore,
      l.basicPasswordStoreConfirm,
      'basic',
    );
  }

  Future<void> useIsolatedHome() async {
    final l = AppLocalizations.of(context);
    if (!await _confirmOption(l.useIsolatedHome, l.isolatedHomeConfirm) ||
        !mounted) {
      return;
    }
    paths['home']!.text = '{profile}/home';
    setState(() => error = null);
  }

  Future<void> useShadps4BigPicture() async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.useShadps4BigPicture),
        content: SingleChildScrollView(child: Text(l.shadps4BigPictureConfirm)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.next),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final args = List<String>.from(jsonDecode(arguments.text) as List);
      final separator = args.indexOf('--');
      final options = separator < 0 ? args : args.sublist(0, separator);
      final positional = separator < 0 ? <String>[] : args.sublist(separator);
      arguments.text = jsonEncode([
        ...options.where((arg) => arg != '-b' && arg != '--big-picture'),
        '--big-picture',
        ...positional,
      ]);
      setState(() => error = null);
    } catch (_) {
      setState(() => error = l.invalidInput);
    }
  }

  Future<void> useMisterDownloadManagerBrowser() async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.useMisterDownloadManagerBrowser),
        content: SingleChildScrollView(
          child: Text(l.misterDownloadManagerBrowserConfirm),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.next),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final env = Map<String, String>.from(jsonDecode(environment.text) as Map);
      env['MDM_DATA_DIR'] = '{hostData}/misterdownloadmanager';
      environment.text = jsonEncode(env);
      setState(() => error = null);
    } catch (_) {
      setState(() => error = l.invalidInput);
    }
  }

  Future<void> useX11WindowControls() async {
    if (!widget.hasX11Display) return;
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.useX11WindowControls),
        content: SingleChildScrollView(child: Text(l.x11WindowControlsConfirm)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.next),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final env = Map<String, String>.from(jsonDecode(environment.text) as Map);
      env['GDK_BACKEND'] = 'x11';
      environment.text = jsonEncode(env);
      setState(() => error = null);
    } catch (_) {
      setState(() => error = l.invalidInput);
    }
  }

  Future<void> useNvidiaPrime() async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.useNvidiaPrime),
        content: SingleChildScrollView(child: Text(l.nvidiaPrimeConfirm)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.next),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final env = Map<String, String>.from(jsonDecode(environment.text) as Map);
      env.addAll({
        '__NV_PRIME_RENDER_OFFLOAD': '1',
        '__GLX_VENDOR_LIBRARY_NAME': 'nvidia',
      });
      environment.text = jsonEncode(env);
      setState(() => error = null);
    } catch (_) {
      setState(() => error = l.invalidInput);
    }
  }

  Widget field(
    TextEditingController controller,
    String label, {
    int lines = 1,
    double bottomPadding = 16,
  }) => Padding(
    padding: EdgeInsets.only(bottom: bottomPadding),
    child: TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines + 2,
      decoration: InputDecoration(labelText: label),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final mutedStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: scheme.onSurface.withValues(alpha: 0.72));
    final labels = {
      'config': l.configPath,
      'data': l.dataPath,
      'cache': l.cachePath,
      'state': l.statePath,
      'temp': l.tempPath,
      'home': l.homePath,
    };
    return DesktopDialog(
      title: widget.profile == null ? l.newProfile : l.edit,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: save, child: Text(l.save)),
      ],
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.profileHelp, style: mutedStyle),
              const SizedBox(height: 8),
              Text(l.tempHelp, style: mutedStyle),
              const SizedBox(height: 8),
              Text(l.windowControlsHelp, style: mutedStyle),
            ],
          ),
        ),
        const SizedBox(height: 20),
        field(name, l.name),
        field(arguments, l.arguments, lines: 3, bottomPadding: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: useSecretService,
              icon: const Icon(Icons.lock_outline_rounded),
              label: Text(l.useSecretService),
            ),
            OutlinedButton.icon(
              onPressed: useBasicPasswordStore,
              icon: const Icon(Icons.key_off_outlined),
              label: Text(l.useBasicPasswordStore),
            ),
            OutlinedButton.icon(
              onPressed: useShadps4BigPicture,
              icon: const Icon(Icons.sports_esports_outlined),
              label: Text(l.useShadps4BigPicture),
            ),
          ],
        ),
        const SizedBox(height: 20),
        field(environment, l.environment, lines: 3, bottomPadding: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: useMisterDownloadManagerBrowser,
              icon: const Icon(Icons.download_outlined),
              label: Text(l.useMisterDownloadManagerBrowser),
            ),
            Tooltip(
              message: widget.hasX11Display
                  ? l.windowControlsHelp
                  : l.x11Unavailable,
              child: OutlinedButton.icon(
                onPressed: widget.hasX11Display ? useX11WindowControls : null,
                icon: const Icon(Icons.desktop_windows_outlined),
                label: Text(l.useX11WindowControls),
              ),
            ),
            OutlinedButton.icon(
              onPressed: useNvidiaPrime,
              icon: const Icon(Icons.memory_outlined),
              label: Text(l.useNvidiaPrime),
            ),
          ],
        ),
        const SizedBox(height: 20),
        field(working, l.workingDirectory),
        SwitchListTile(
          value: paths['home']!.text.trim().isNotEmpty,
          onChanged: (enabled) {
            setState(() {
              paths['home']!.text = enabled ? '{profile}/home' : '';
              error = null;
            });
          },
          title: Text(l.isolateHomeSwitchTitle),
          subtitle: Text(l.isolateHomeSwitchHelp),
          contentPadding: EdgeInsets.zero,
        ),
        SwitchListTile(
          value: isolateKeyring,
          onChanged: (enabled) => setState(() => isolateKeyring = enabled),
          title: Text(l.isolateKeyringLabel),
          subtitle: Text(l.isolateKeyringHelp),
          contentPadding: EdgeInsets.zero,
        ),
        if (isolateKeyring && !widget.hasDbusProxy)
          Container(
            margin: const EdgeInsets.only(top: 6, bottom: 16),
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
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.keyringProxyMissingWarning,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        for (final e in paths.entries) field(e.value, labels[e.key]!),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: useIsolatedHome,
            icon: const Icon(Icons.home_outlined),
            label: Text(l.useIsolatedHome),
          ),
        ),
        const SizedBox(height: 16),
        if (error != null) Text(error!, style: TextStyle(color: scheme.error)),
      ],
    );
  }
}
