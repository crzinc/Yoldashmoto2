import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/geo.dart';
import 'core/router.dart';
import 'core/store.dart';
import 'core/theme.dart';

class YoldashApp extends ConsumerStatefulWidget {
  const YoldashApp({super.key});
  @override
  ConsumerState<YoldashApp> createState() => _YoldashAppState();
}

class _YoldashAppState extends ConsumerState<YoldashApp> {
  late final SessionRefresh refresh;
  late final GoRouter router;

  @override
  void initState() {
    super.initState();
    refresh = SessionRefresh(ref.read(sessionProvider));
    ref.listenManual(sessionProvider, (prev, next) => refresh.value = next);
    router = buildRouter(refresh);
  }

  @override
  void dispose() {
    refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    unitsLang = settings.lang;
    return MaterialApp.router(
      title: 'YoldashMoto',
      debugShowCheckedModeBanner: false,
      theme: YmTheme.light,
      darkTheme: YmTheme.dark,
      themeMode: settings.themeMode,
      locale: Locale(settings.lang),
      supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Respect accessibility text size, but keep layouts intact.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.3)),
          child: child!,
        );
      },
      routerConfig: router,
    );
  }
}
