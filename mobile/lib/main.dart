import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'core/api.dart';
import 'core/i18n.dart';
import 'core/notifier.dart';
import 'core/session.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'features/auth/auth_screens.dart';
import 'features/home/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  await Notifier.init();
  final settings = AppSettings();
  await settings.load();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider(
          create: (_) => Session()
            ..isBangla = (() => settings.locale.languageCode == 'bn')
            ..init(),
        ),
      ],
      child: const BloodDonorApp(),
    ),
  );
}

class BloodDonorApp extends StatelessWidget {
  const BloodDonorApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final session = context.watch<Session>();
    return MaterialApp(
      title: 'Blood Donor Connect',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(Brightness.light, bangla: settings.locale.languageCode == 'bn'),
      darkTheme: buildTheme(Brightness.dark, bangla: settings.locale.languageCode == 'bn'),
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: AppSettings.locales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Respect large system fonts, but cap scaling so layouts stay intact.
      builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child!),
      home: !session.ready
          ? const _Splash()
          : session.offline
          ? const _Offline()
          : session.loggedIn
          ? const HomeShell()
          : const LoginScreen(),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: BrandMark(size: 72)));
}

class _Offline extends StatelessWidget {
  const _Offline();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(actions: const [LanguageToggle(), Gap(8)]),
    body: Column(
      children: [
        Expanded(
          child: StateView(
            icon: Icons.wifi_off_rounded,
            title: context.tr('offline.title'),
            message: context.tr('offline.message'),
            actionLabel: context.tr('common.retry'),
            onAction: () => context.read<Session>().retry(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(apiBase, style: context.text.bodySmall?.copyWith(color: context.palette.muted)),
        ),
      ],
    ),
  );
}
