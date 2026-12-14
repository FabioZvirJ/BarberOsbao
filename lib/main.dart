import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:responsive_framework/responsive_framework.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:barber_osbao/apps/client/routes/app_router.dart';
// Carregado sob demanda: na web vira um arquivo .js separado, baixado só quando um admin entra
import 'package:barber_osbao/apps/manager/routes/app_router.dart' deferred as manager;
import 'package:barber_osbao/packages/core/auth/application/auth_controller.dart';
import 'package:barber_osbao/packages/core/auth/presentation/pages/login_page.dart';
import 'package:barber_osbao/packages/core/storage/pref_helper.dart';
import 'package:barber_osbao/packages/design_system/theme/theme_colors.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'pt_BR';
  
  // Initialize SharedPreferences + token (armazenamento seguro no mobile)
  final prefs = await SharedPreferences.getInstance();
  final prefHelper = await PrefHelper.create(prefs);

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        prefHelperProvider.overrideWithValue(prefHelper),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userState = ref.watch(authControllerProvider);

    return userState.when(
      loading: () => const MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale('pt', 'BR'),
        supportedLocales: [Locale('pt', 'BR'), Locale('en', 'US')],
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          backgroundColor: ThemeColors.darkBg,
          body: Center(
            child: CircularProgressIndicator(color: ThemeColors.primary),
          ),
        ),
      ),
      error: (e, s) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          backgroundColor: ThemeColors.darkBg,
          body: Center(
            child: Text('Erro: $e', style: const TextStyle(color: Colors.white)),
          ),
        ),
      ),
      data: (user) {
        if (user == null) {
          return MaterialApp(
            title: 'BarberOsbao - Login',
            debugShowCheckedModeBanner: false,
            locale: const Locale('pt', 'BR'),
            supportedLocales: const [Locale('pt', 'BR'), Locale('en', 'US')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            themeMode: ThemeMode.dark,
            darkTheme: ThemeColors.getDarkTheme(),
            home: const LoginPage(),
          );
        }

        final isClient = user.role != 'admin';
        final themeMode = user.theme == 'light' ? ThemeMode.light : ThemeMode.dark;

        Widget buildRouterApp() => MaterialApp.router(
          title: isClient ? 'BarberOsbao' : 'BarberOsbao Manager',
          debugShowCheckedModeBanner: false,
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          themeMode: themeMode,
          theme: ThemeColors.getLightTheme(),
          darkTheme: ThemeColors.getDarkTheme(),
          routerConfig: isClient ? appRouter : manager.managerRouter,
          builder: (context, child) => ResponsiveBreakpoints.builder(
            child: child!,
            breakpoints: [
              const Breakpoint(start: 0, end: 450, name: MOBILE),
              const Breakpoint(start: 451, end: 800, name: TABLET),
              const Breakpoint(start: 801, end: 1920, name: DESKTOP),
            ],
          ),
        );

        if (!isClient && !_managerLoaded) {
          return FutureBuilder<void>(
            future: _loadManager(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.done && !snapshot.hasError) {
                return buildRouterApp();
              }
              if (snapshot.hasError) {
                return MaterialApp(
                  debugShowCheckedModeBanner: false,
                  home: Scaffold(
                    backgroundColor: ThemeColors.darkBg,
                    body: Center(
                      child: Text(
                        'Erro ao carregar o painel: ${snapshot.error}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                );
              }
              return const MaterialApp(
                debugShowCheckedModeBanner: false,
                home: Scaffold(
                  backgroundColor: ThemeColors.darkBg,
                  body: Center(
                    child: CircularProgressIndicator(color: ThemeColors.primary),
                  ),
                ),
              );
            },
          );
        }

        return buildRouterApp();
      },
    );
  }
}

bool _managerLoaded = false;
Future<void>? _managerLoading;

/// Baixa (uma vez) o código do app gestor e reconstrói a árvore quando termina.
Future<void> _loadManager() {
  return _managerLoading ??= manager.loadLibrary().then((_) {
    _managerLoaded = true;
  }).catchError((Object e) {
    _managerLoading = null; // permite tentar de novo
    throw e;
  });
}
