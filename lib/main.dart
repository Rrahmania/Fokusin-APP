import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/app_theme.dart';
import 'services/timer_service.dart';
import 'services/music_service.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'screens/login_screen.dart';
import 'screens/admin_dashboard_screen.dart';
import 'widgets/bottom_nav.dart';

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
        TimerService.instance.init();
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
      home: const AuthWrapper(), // <-- UBAH BAGIAN INI
    );
  }
}

// ==========================================
// TAMBAHAN BARU: Cek Session Login Otomatis
// ==========================================
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: StorageService.isAdmin(),
      builder: (context, snapshot) {
        // Kasih loading screen sebentar selagi ngecek database
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = FirebaseAuth.instance.currentUser;

        // Kalau user udah login (session Firebase masih ada)
        if (user != null) {
          if (snapshot.data == true) {
            return const AdminDashboardScreen(); // Lempar ke Admin
          }
          return const BottomNav(); // Lempar ke Home User
        }

        // Kalau belum login, baru tampilin Login Screen
        return const LoginScreen();
      },
    );
  }
}