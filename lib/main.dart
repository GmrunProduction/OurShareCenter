import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_info.dart';
import 'core/config/env.dart';
import 'core/router/app_router.dart';
import 'core/theme/theme_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? initError;
  try {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
    ).timeout(const Duration(seconds: 10));
  } catch (e) {
    initError = e.toString();
    debugPrint('Supabase init error: $e');
  }

  runApp(
    ProviderScope(
      child: initError != null
          ? MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('เชื่อมต่อระบบหลังบ้านไม่สำเร็จ:\n$initError'),
                  ),
                ),
              ),
            )
          : const OurShareCenterApp(),
    ),
  );
}

class OurShareCenterApp extends ConsumerWidget {
  const OurShareCenterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    const seed = Color(0xFF5865F2);

    return MaterialApp.router(
      title: AppInfo.shortName,
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      routerConfig: router,
    );
  }
}
