import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/auth_service.dart'; // <-- TAMBAHKAN IMPORT INI
import '../widgets/bottom_nav.dart';
import 'register_screen.dart';
import 'admin_dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool hidePassword = true;
  bool isLoading = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email tidak boleh kosong.';
    if (!value.contains('@') || !value.contains('.')) return 'Format email tidak valid.';
    return null;
  }

  String? validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password tidak boleh kosong.';
    if (value.length < 6) return 'Password minimal 6 karakter.';
    return null;
  }

  // ==========================================
  // FUNGSI LOGIN EMAIL & PASSWORD (KODE ASLIMU)
  // ==========================================
  Future<void> login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => isLoading = true);

    final emailInput = emailController.text.trim().toLowerCase();

    try {
      if (await StorageService.isEmailBlacklisted(emailInput)) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠️ Email ini telah DIHAPUS oleh Admin dan tidak dapat mendaftar/login kembali.'), backgroundColor: Colors.red),
        );
        return;
      }

      if (await StorageService.isUserBlocked(emailInput)) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('🚫 Akun Anda DIBLOKIR oleh Admin.'), backgroundColor: Colors.red),
        );
        return;
      }

      UserCredential userCredential = await _auth.signInWithEmailAndPassword(
        email: emailInput,
        password: passwordController.text,
      );

      String name = userCredential.user?.displayName ?? 'User';

      // Panggil fungsi yang sama untuk menyimpan dan navigasi
      await _handleSuccessfulLogin(userCredential, emailInput, name);

    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);

      String message = 'Terjadi kesalahan.';
      if (e.code == 'user-not-found') {
        message = 'Email belum terdaftar.';
      } else if (e.code == 'wrong-password') {
        message = 'Password salah.';
      } else if (e.code == 'invalid-credential') {
        message = 'Email atau password salah.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ==========================================
  // FUNGSI LOGIN GOOGLE (BARU)
  // ==========================================
  Future<void> signInWithGoogle() async {
    setState(() => isLoading = true);

    try {
      // Memanggil fungsi dari AuthService
      UserCredential? userCredential = await AuthService.signInWithGoogle();

      if (userCredential == null) {
        // User menutup pop-up Google
        setState(() => isLoading = false);
        return;
      }

      final emailInput = userCredential.user?.email?.toLowerCase() ?? '';
      final name = userCredential.user?.displayName ?? 'User';

      if (emailInput.isEmpty) {
        throw Exception("Email Google tidak ditemukan.");
      }

      // Cek Blacklist & Block (sama seperti login email)
      if (await StorageService.isEmailBlacklisted(emailInput)) {
        await _auth.signOut(); // Logout paksa jika di-blacklist
        setState(() => isLoading = false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠️ Email ini telah DIHAPUS oleh Admin.'), backgroundColor: Colors.red),
        );
        return;
      }

      if (await StorageService.isUserBlocked(emailInput)) {
        await _auth.signOut(); // Logout paksa jika diblokir
        setState(() => isLoading = false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('🚫 Akun Anda DIBLOKIR oleh Admin.'), backgroundColor: Colors.red),
        );
        return;
      }

      // Panggil fungsi yang sama untuk menyimpan dan navigasi
      await _handleSuccessfulLogin(userCredential, emailInput, name);

    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal login dengan Google: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ==========================================
  // FUNGSI PENYELAMAT (Agar tidak duplikat kode)
  // ==========================================
  Future<void> _handleSuccessfulLogin(UserCredential userCredential, String emailInput, String name) async {
    await StorageService.setCurrentUser(
      name: name,
      email: emailInput,
    );

    await StorageService.syncUserStatsWithFirestore();

    if (!mounted) return;
    setState(() => isLoading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Welcome, $name! 👋'), backgroundColor: AppTheme.darkTeal),
    );

    bool isAdmin = false;
    try {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .get();
      if (userDoc.exists && userDoc.data() != null) {
        final data = userDoc.data() as Map<String, dynamic>;
        if (data['role'] == 'admin') {
          isAdmin = true;
        }
      }
    } catch (e) {
      debugPrint("Error checking admin role: $e");
    }

    if (!mounted) return;
    if (emailInput == 'admin@fokusin.app' || isAdmin) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminDashboardScreen()));
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const BottomNav()));
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppTheme.darkTeal),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                Center(
                  child: Image.asset(
                    'assets/images/fokusin.png',
                    width: 180,
                    height: 180,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        width: 180,
                        height: 180,
                        decoration: BoxDecoration(color: AppTheme.lightTeal, borderRadius: BorderRadius.circular(30)),
                        child: Center(child: Icon(Icons.image_not_supported, size: 60, color: AppTheme.primary)),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Center(child: Text('Focus better. Live better.', style: TextStyle(color: AppTheme.txtGrey, fontSize: 14))),
                const SizedBox(height: 40),
                Text('Welcome back!', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                const SizedBox(height: 8),
                Text('Log in to continue focusing...', style: TextStyle(color: AppTheme.txtGrey)),
                const SizedBox(height: 30),
                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  validator: validateEmail,
                  decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: passwordController,
                  obscureText: hidePassword,
                  validator: validatePassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => hidePassword = !hidePassword),
                      icon: Icon(hidePassword ? Icons.visibility_off : Icons.visibility),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => showMessage('Fitur lupa password akan segera hadir.'),
                    child: const Text('Forgot Password?'),
                  ),
                ),
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : login,
                    child: isLoading
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('LOGIN'),
                  ),
                ),

                // ==========================================
                // TOMBOL LOGIN GOOGLE (UI BARU)
                // ==========================================
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text("ATAU", style: TextStyle(color: AppTheme.txtGrey, fontSize: 12)),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton.icon(
                    onPressed: isLoading ? null : signInWithGoogle,
                    icon: Image.network(
                      'https://upload.wikimedia.org/wikipedia/commons/thumb/5/53/Google_%22G%22_Logo.svg/512px-Google_%22G%22_Logo.svg.png',
                      height: 24,
                      errorBuilder: (context, error, stackTrace) => const Icon(Icons.login),
                    ),
                    label: const Text(
                      'LOGIN DENGAN GOOGLE',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.txt,
                      side: BorderSide(color: AppTheme.border, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),

                const SizedBox(height: 25),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Don't have an account?", style: TextStyle(color: AppTheme.txt)),
                    TextButton(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                      child: const Text('Register'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}