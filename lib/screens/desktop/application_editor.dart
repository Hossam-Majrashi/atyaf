import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';

import '../../core/l10n/app_localizations.dart';
import '../../shared/models/library_models.dart';
import '../../features/desktop_entries/services/desktop_entry_service.dart';
import 'application_icon_picker.dart';
import 'application_icon_image.dart';
import '../../shared/widgets/desktop_content.dart';

class ApplicationEditor extends StatefulWidget {
  const ApplicationEditor({
    super.key,
    required this.application,
    required this.entries,
  });
  final Application application;
  final DesktopEntryService entries;
  @override
  State<ApplicationEditor> createState() => _ApplicationEditorState();
}

class _ApplicationEditorState extends State<ApplicationEditor> {
  late final name = TextEditingController(text: widget.application.name);
  late final executable = TextEditingController(
    text: widget.application.executable,
  );
  late final wmClass = TextEditingController(text: widget.application.wmClass);
  late String? iconPng = widget.application.iconPng;
  late bool iconAutomatic = widget.application.iconAutomatic;
  @override
  void dispose() {
    name.dispose();
    executable.dispose();
    wmClass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return DesktopDialog(
      title: l.edit,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (name.text.trim().isEmpty || !executable.text.startsWith('/')) {
              return;
            }
            Navigator.pop(
              context,
              Application(
                id: widget.application.id,
                name: name.text.trim(),
                executable: executable.text,
                portableRoot: widget.application.portableRoot,
                executableRelative: widget.application.executableRelative,
                wmClass: wmClass.text.trim(),
                iconPng: iconPng,
                iconAutomatic: iconAutomatic,
              ),
            );
          },
          child: Text(l.save),
        ),
      ],
      children: [
        TextField(
          controller: name,
          decoration: InputDecoration(labelText: l.name),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: executable,
          readOnly: widget.application.portableRoot != null,
          decoration: InputDecoration(
            labelText: l.executable,
            suffixIcon: widget.application.portableRoot != null
                ? null
                : IconButton(
                    tooltip: l.chooseExecutable,
                    icon: const Icon(Icons.folder_open_rounded),
                    onPressed: () async {
                      final result = await FilePicker.platform.pickFiles(
                        dialogTitle: l.chooseExecutable,
                      );
                      final path = result?.files.single.path;
                      if (path != null) {
                        executable.text = path;
                      }
                    },
                  ),
          ),
        ),
        const SizedBox(height: 22),
        Text(l.applicationIcon, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            if (iconPng != null)
              Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
                child: ApplicationIconImage(
                  encoded: iconPng!,
                  width: 56,
                  height: 56,
                ),
              )
            else
              Text(
                l.automaticIcon,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.72),
                ),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.image_search_rounded),
                  label: Text(l.chooseApplicationIcon),
                  onPressed: () async {
                    final result = await showDialog<String>(
                      context: context,
                      builder: (_) => ApplicationIconPicker(
                        root:
                            widget.application.portableRoot ??
                            p.dirname(executable.text),
                        entries: widget.entries,
                      ),
                    );
                    if (result != null && mounted) {
                      setState(() {
                        iconPng = result.isEmpty ? null : result;
                        iconAutomatic = result.isEmpty;
                      });
                    }
                  },
                ),
                if (iconPng != null)
                  TextButton(
                    onPressed: () => setState(() {
                      iconPng = null;
                      iconAutomatic = true;
                    }),
                    child: Text(l.automaticIcon),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 22),
        TextField(
          controller: wmClass,
          decoration: InputDecoration(labelText: l.wmClass),
        ),
        const SizedBox(height: 10),
        Text(
          l.wmClassHelp,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.72),
          ),
        ),
      ],
    );
  }
}
