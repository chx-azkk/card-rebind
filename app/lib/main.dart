import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'core/theme/app_theme.dart';
import 'core/router/app_router.dart';
import 'core/providers/theme_provider.dart';
import 'services/local_store_service.dart';
import 'services/native_config_service.dart';
import 'services/sensitive_data_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await LocalStoreService.initialize();
  await SensitiveDataService.initialize();

  runApp(const ProviderScope(child: CardRebindApp()));
}

class CardRebindApp extends ConsumerStatefulWidget {
  const CardRebindApp({super.key});

  @override
  ConsumerState<CardRebindApp> createState() => _CardRebindAppState();
}

class _CardRebindAppState extends ConsumerState<CardRebindApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NativeConfigService.syncCurrentSettings();
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MaterialApp.router(
          title: 'CardRebind',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('zh', 'CN'),
            Locale('en', 'US'),
          ],
          routerConfig: router,
        );
      },
    );
  }
}
