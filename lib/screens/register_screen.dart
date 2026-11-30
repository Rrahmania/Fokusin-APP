import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../widgets/bottom_nav.dart';
import 'login_screen.dart';
import 'admin_dashboard_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();

  bool hidePassword = true;
  bool hideConfirm = true;
  bool isLoading = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  String? validateName(String? value) {
    if (value == null || value.trim().isEmpty) return 'The name cannot be empty.';
    if (value.trim().length < 2) return 'Name must be at least 2 characters long.';
    return null;
  }

  String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email tidak boleh kosong.';
    final email = value.trim().toLowerCase();
    final regex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    if (!regex.hasMatch(email)) return 'Gunakan format email asli yang valid (contoh: nama@gmail.com)';

    final domain = email.split('@').last;
    if (domain == 'test.com' || domain == 'example.com' || domain == 'temp.com' || domain == 'fake.com' || domain.length < 4) {
      return 'Gunakan penyedia email asli yang valid.';
    }
    return null;
  }

  String? validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password cannot be empty.';
    if (value.length < 6) return 'Password must be at least 6 characters long.';
    return null;
  }

  String? validateConfirm(String? value) {
    if (value == null || value.isEmpty) return 'Confirmation password cannot be empty';
    if (value != passwordController.text) return 'Passwords do not match';
    return null;
  }

  void register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => isLoading = true);

    final userEmail = emailController.text.trim().toLowerCase();

    if (await StorageService.isEmailBlacklisted(userEmail)) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Email ini telah DIHAPUS oleh Admin dan tidak dapat mendaftar kembali.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (await StorageService.isUserBlocked(userEmail)) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🚫 Email ini DIBLOKIR oleh Admin.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
        email: userEmail,
        password: passwordController.text,
      );

      await userCredential.user?.updateDisplayName(nameController.text.trim());

      final userRole = (userEmail == 'admin@fokusin.app' || userEmail.contains('admin')) ? 'admin' : 'user';

      await FirebaseFirestore.instance.collection('users').doc(userCredential.user!.uid).set({
        'uid': userCredential.user!.uid,
        'name': nameController.text.trim(),
        'email': userEmail,
        'role': userRole,
        'xp': 0,
        'streak': 0,
        'created_at': FieldValue.serverTimestamp(),
      });

      await StorageService.registerUser(
        name: nameController.text.trim(),
        email: userEmail,
        password: passwordController.text,
      );
      await StorageService.setCurrentUser(
        name: nameController.text.trim(),
        email: userEmail,
      );

      if (!mounted) return;
      setState(() => isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Registration successful! Please log in.'), backgroundColor: AppTheme.darkTeal),
      );

      Future.delayed(const Duration(milliseconds: 500), () {
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      });

    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);

      String message = 'Terjadi kesalahan.';
      if (e.code == 'weak-password') {
        message = 'Password terlalu lemah (minimal 6 karakter).';
      } else if (e.code == 'email-already-in-use') {
        message = 'Email sudah terdaftar. Silakan gunakan email lain.';
      } else if (e.code == 'invalid-email') {
        message = 'Format email tidak valid.';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Image.asset(
                    'assets/images/fokusin.png',
                    width: 130,
                    height: 130,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(color: AppTheme.lightTeal, borderRadius: BorderRadius.circular(25)),
                        child: Center(child: Icon(Icons.image_not_supported, size: 40, color: AppTheme.primary)),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 15),
                Text('Create your account', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                const SizedBox(height: 8),
                Text('Buat akun untuk mulai membangun kebiasaan fokusmu.', style: TextStyle(color: AppTheme.txtGrey)),
                const SizedBox(height: 30),
                TextFormField(
                  controller: nameController,
                  validator: validateName,
                  decoration: const InputDecoration(labelText: 'Full Name', prefixIcon: Icon(Icons.person_outline)),
                ),
                const SizedBox(height: 16),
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
                const SizedBox(height: 16),
                TextFormField(
                  controller: confirmController,
                  obscureText: hideConfirm,
                  validator: validateConfirm,
                  decoration: InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => hideConfirm = !hideConfirm),
                      icon: Icon(hideConfirm ? Icons.visibility_off : Icons.visibility),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : register,
                    child: isLoading
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('CREATE ACCOUNT'),
                  ),
                ),
                const SizedBox(height: 20),
                Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Sudah punya akun?', style: TextStyle(color: AppTheme.txt)),
                      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Login')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
