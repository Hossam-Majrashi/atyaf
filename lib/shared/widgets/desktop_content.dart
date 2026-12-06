import 'package:flutter/material.dart';

class DesktopContent extends StatelessWidget {
  const DesktopContent({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: Padding(
          padding: EdgeInsets.all(constraints.maxWidth < 900 ? 20 : 32),
          child: child,
        ),
      ),
    ),
  );
}

class DesktopDialog extends StatelessWidget {
  const DesktopDialog({
    super.key,
    required this.title,
    this.children = const [],
    this.body,
    required this.actions,
  });
  final String title;
  final Widget? body;
  final List<Widget> children, actions;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.clamp(280.0, 760.0) - 64;
      final maxHeight = (constraints.maxHeight * .86).clamp(240.0, 760.0);
      final content = Column(
        mainAxisSize: body == null ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          if (body != null)
            Expanded(child: body!)
          else
            Flexible(
              fit: FlexFit.loose,
              child: Material(
                type: MaterialType.transparency,
                clipBehavior: Clip.hardEdge,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: actions,
          ),
        ],
      );
      return Dialog(
        child: body != null
            ? SizedBox(
                width: width,
                height: maxHeight,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: content,
                ),
              )
            : ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: width,
                  maxWidth: width,
                  maxHeight: maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: content,
                ),
              ),
      );
    },
  );
}
