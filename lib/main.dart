import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'core/l10n/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'features/desktop_entries/services/login_arguments.dart';
import 'features/home/services/library_controller.dart';
import 'features/settings/services/preferences_service.dart';
import 'platform/linux/linux_integration.dart';
import 'screens/desktop/home_screen.dart';
import 'screens/desktop/onboarding_screen.dart';
import 'screens/desktop/shortcut_launch.dart';
import 'screens/desktop/window_close.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await windowManager.setMinimumSize(const Size(800, 600));
  await windowManager.setPreventClose(true);
  // Create/relocate the library before the preferences plugin selects its
  // support path. On a fresh native install it can reuse the atyaf directory
  // instead of creating an otherwise unnecessary application-ID directory.
  final library = await LinuxIntegration.initialize();
  final preferences = PreferencesService(await SharedPreferences.getInstance());
  FlutterError.onError = (details) {
    library.reportError(details.exception, details.stack ?? StackTrace.current);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    library.reportError(error, stack);
    debugPrint('$error\n$stack');
    return true;
  };
  String? profileId;
  var loginArguments = const <String>[];
  final isLoginLaunch =
      arguments.length == 4 && arguments[2] == LoginArguments.option;
  if ((arguments.length == 2 || isLoginLaunch) &&
      arguments.first == '--launch-profile') {
    profileId = arguments[1];
    try {
      if (isLoginLaunch) {
        loginArguments = LoginArguments.decode(arguments[3]);
      }
      if (await launchDesktopShortcut(
        library,
        profileId,
        loginArguments: loginArguments,
      )) {
        library.dispose();
        exit(0);
      }
    } catch (error, stack) {
      library.reportError(error, stack);
      // Show the failure without automatically retrying a launch that may
      // already have started. Only missing approval triggers the UI launch flow.
      profileId = null;
    }
  }
  runApp(
    AtyafApp(
      preferences: preferences,
      library: library,
      launchProfileId: profileId,
      loginArguments: loginArguments,
    ),
  );
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(size: Size(1100, 760), center: true),
    () async {
      await windowManager.show();
      await windowManager.focus();
    },
  );
}

class AtyafApp extends StatefulWidget {
  const AtyafApp({
    super.key,
    required this.preferences,
    required this.library,
    this.launchProfileId,
    this.loginArguments = const [],
    this.manageWindow = true,
  });
  final PreferencesService preferences;
  final LibraryController library;
  final String? launchProfileId;
  final List<String> loginArguments;
  final bool manageWindow;
  @override
  State<AtyafApp> createState() => _AtyafAppState();
}

class _DesktopScrollBehavior extends MaterialScrollBehavior {
  const _DesktopScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class _AtyafAppState extends State<AtyafApp> with WindowListener {
  final navigator = GlobalKey<NavigatorState>();
  bool closing = false;
  @override
  void initState() {
    super.initState();
    if (widget.manageWindow) {
      windowManager.addListener(this);
    }
  }

  @override
  void dispose() {
    if (widget.manageWindow) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  Future<void> onWindowClose() async {
    if (closing) {
      return;
    }
    closing = true;
    try {
      await closeDesktopWindow(widget.library.processes);
    } catch (error, stack) {
      widget.library.reportError(error, stack);
      // A genuine supervision/window error needs a visible recovery surface.
      await windowManager.show();
      await windowManager.focus();
      final context = navigator.currentContext;
      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).error(error.toString())),
          ),
        );
      }
    } finally {
      closing = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.preferences,
    builder: (context, _) => MaterialApp(
      navigatorKey: navigator,
      onGenerateTitle: (context) {
        final title = AppLocalizations.of(context).appName;
        if (widget.manageWindow) {
          unawaited(windowManager.setTitle(title));
        }
        return title;
      },
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _DesktopScrollBehavior(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: widget.preferences.language == null
          ? null
          : Locale(widget.preferences.language!),
      localeResolutionCallback: (locale, supported) => supported.firstWhere(
        (v) => v.languageCode == locale?.languageCode,
        orElse: () => const Locale('en'),
      ),
      theme: AppTheme.build(Brightness.light),
      darkTheme: AppTheme.build(Brightness.dark),
      themeMode: widget.preferences.theme,
      home: widget.preferences.onboardingDone || widget.launchProfileId != null
          ? HomeScreen(
              library: widget.library,
              preferences: widget.preferences,
              launchProfileId: widget.launchProfileId,
              loginArguments: widget.loginArguments,
            )
          : OnboardingScreen(preferences: widget.preferences),
    ),
  );
}
