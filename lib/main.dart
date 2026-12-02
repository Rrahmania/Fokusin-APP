import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/app_theme.dart';
import 'services/timer_service.dart';
import 'services/music_service.dart';
import 'services/notification_service.dart';
import 'screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("Info: .env file tidak ditemukan/kosong: $e");
  }

  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('isDarkMode') ?? false;
  final colorIndex = prefs.getInt('theme_color_index') ?? 0;

  AppTheme.setDarkMode(isDark);
  AppTheme.setThemeColorIndex(colorIndex);

  runApp(const FokusinApp());
}

class FokusinApp extends StatefulWidget {
  const FokusinApp({super.key});

  @override
  State<FokusinApp> createState() => _FokusinAppState();
}

class _FokusinAppState extends State<FokusinApp> {
  @override
  void initState() {
    super.initState();

    AppTheme.themeNotifier.addListener(_refresh);
    AppTheme.colorNotifier.addListener(_refresh);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        TimerService.instance.init(); // <--- TAMBAHKAN INI
        MusicService.instance.init();
        await NotificationService.instance.init();
      } catch (e) {
        debugPrint("Gagal inisialisasi service: $e");
      }
    });
  }

  @override
  void dispose() {
    AppTheme.themeNotifier.removeListener(_refresh);
    AppTheme.colorNotifier.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDarkMode;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Fokusin',
      navigatorKey: TimerService.instance.navigatorKey,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      themeAnimationDuration: Duration.zero,
      themeAnimationCurve: Curves.linear,
      home: const LoginScreen(),
    );
  }
}