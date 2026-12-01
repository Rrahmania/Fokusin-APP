import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/material.dart'; // Untuk debugPrint

class AuthService {
  // Fungsi untuk login dengan Google
  static Future<UserCredential?> signInWithGoogle() async {
    try {
      // 1. Memunculkan pop-up pilih akun Google
      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();

      // Jika user menekan tombol "Batal" di pop-up
      if (googleUser == null) {
        return null;
      }

      // 2. Mendapatkan token autentikasi dari Google
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      // 3. Membuat kredensial untuk Firebase
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // 4. Login ke Firebase Authentication
      return await FirebaseAuth.instance.signInWithCredential(credential);

    } catch (e) {
      debugPrint("Error saat login Google: $e");
      return null;
    }
  }

  // Fungsi untuk logout
  static Future<void> signOut() async {
    await GoogleSignIn().signOut();
    await FirebaseAuth.instance.signOut();
  }
}