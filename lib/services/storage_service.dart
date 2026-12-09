import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/music_model.dart';

class StorageService {
  static const String _keyCustomMinutes = 'custom_minutes';
  static const String _keyCustomSeconds = 'custom_seconds';
  static const String _keyLockApp = 'lock_app_when_timer';
  static const String _keyCustomPresets = 'custom_presets';
  static const String _keyXp = 'user_xp';
  static const String _keyCompletedChallenges = 'completed_challenges';
  static const String _keyTotalPomodoro = 'total_pomodoro';
  static const String _keyTodayPomodoro = 'today_pomodoro';
  static const String _keyLastDate = 'last_pomodoro_date';
  static const String _keyStreak = 'user_streak';
  static const String _keyEarlyBirdDone = 'early_bird_done';
  static const String _keyStreakBroken = 'streak_broken';
  static const String _keyLastStreakValue = 'last_streak_value';
  static const String _keyPomodoroHistory = 'pomodoro_history';
  static const String _keySelectedMusic = 'selected_music';
  static const String _keyRegisteredUsers = 'registered_users';
  static const String _keyCurrentUserName = 'current_user_name';
  static const String _keyCurrentUserEmail = 'current_user_email';
  static const String _keyOwnedFrames = 'owned_frames';
  static const String _keyEquippedFrame = 'equipped_frame';
  static const String _keyOwnedThemes = 'owned_theme_colors';
  static const String _keyOwnedMusic = 'owned_music_tracks';

  static const String _keyStreakFreeze = 'streak_freeze_active';
  static const String _keyThemeColor = 'theme_color_index';
  static const String _keyApiKey = 'gemini_api_key';
  static const String _keyBlockedUsers = 'blocked_users';
  static const String _keyCustomMusicTracks = 'custom_music_tracks';

  static const String _keyGangTimerEnd = 'gang_timer_end';
  static const String _keyPomodoroTimerEnd = 'pomodoro_timer_end';

  static const String _keyNotificationsEnabled = 'notifications_enabled';
  static const String _keyFocusReminderEnabled = 'focus_reminder_enabled';
  static const String _keyFocusReminderHour = 'focus_reminder_hour';
  static const String _keyFocusReminderMinute = 'focus_reminder_minute';
  static const String _keyStreakWarningEnabled = 'streak_warning_enabled';
  static const String _keyStreakWarningHour = 'streak_warning_hour';
  static const String _keyStreakWarningMinute = 'streak_warning_minute';
  static const String _keyChallengeReminderEnabled = 'challenge_reminder_enabled';
  static const String _keyChallengeReminderHour = 'challenge_reminder_hour';
  static const String _keyChallengeReminderMinute = 'challenge_reminder_minute';
  static const String _keyLastWeeklyResetDate = 'last_weekly_reset_date';

  static Future<void> fetchAndRestoreUserStatsFromFirestore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString(_keyCurrentUserEmail) ?? '';
      if (email.isEmpty) return;

      final remoteStats = await getUserStatsFromFirestore(email);
      if (remoteStats != null) {
        final remoteXp = remoteStats['xp'] as int? ?? 0;
        final remoteStreak = remoteStats['streak'] as int? ?? 0;
        final remoteTotal = remoteStats['totalPomodoro'] as int? ?? 0;
        final remoteToday = remoteStats['todayPomodoro'] as int? ?? 0;
        final remoteHistory = remoteStats['history'] as Map<String, int>? ?? {};
        final remoteLastDate = remoteStats['lastDate'] as String? ?? '';

        final localXp = prefs.getInt(_keyXp) ?? 0;
        final localStreak = prefs.getInt(_keyStreak) ?? 0;
        final localTotal = prefs.getInt(_keyTotalPomodoro) ?? 0;

        if (remoteXp >= localXp || remoteStreak >= localStreak || remoteTotal >= localTotal) {
          await prefs.setInt(_keyXp, remoteXp);
          await prefs.setInt(_keyStreak, remoteStreak);
          await prefs.setInt(_keyTotalPomodoro, remoteTotal);
          await prefs.setInt(_keyTodayPomodoro, remoteToday);
          if (remoteLastDate.isNotEmpty) {
            await prefs.setString(_keyLastDate, remoteLastDate);
          }
          if (remoteHistory.isNotEmpty) {
            final list = remoteHistory.entries.map((e) => '${e.key}|${e.value}').toList();
            await prefs.setStringList(_keyPomodoroHistory, list);
          }
        }
      }
    } catch (e) {
      debugPrint("Error fetching and restoring user stats from Firestore: $e");
    }
  }

  static Future<void> syncUserStatsWithFirestore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString(_keyCurrentUserEmail) ?? '';
      final name = prefs.getString(_keyCurrentUserName) ?? 'User';
      if (email.isEmpty) return;

      final docId = email.replaceAll('.', '_');
      final localXp = prefs.getInt(_keyXp) ?? 0;
      final localStreak = prefs.getInt(_keyStreak) ?? 0;
      final totalPomodoro = prefs.getInt(_keyTotalPomodoro) ?? 0;
      final todayPomodoro = await loadTodayPomodoro();
      final history = await loadPomodoroHistory();
      final lastDate = prefs.getString(_keyLastDate) ?? '';

      final statsData = {
        'email': email,
        'name': name,
        'xp': localXp,
        'streak': localStreak,
        'totalPomodoro': totalPomodoro,
        'todayPomodoro': todayPomodoro,
        'pomodoroHistory': history,
        'lastPomodoroDate': lastDate,
        'lastSync': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('user_stats').doc(docId).set(statsData, SetOptions(merge: true));

      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set(statsData, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint("Error syncing user stats to Firestore: $e");
    }
  }

  static Future<List<Map<String, dynamic>>> getAllUserStatsFromFirestore() async {
    final registeredUsers = await getAllRegisteredUsers();
    final Map<String, Map<String, dynamic>> combinedUsersMap = {};

    // 1. Ambil daftar terblokir sekaligus dari SharedPreferences untuk performa optimal
    final prefs = await SharedPreferences.getInstance();
    final blockedList = (prefs.getStringList(_keyBlockedUsers) ?? [])
        .map((e) => e.toLowerCase())
        .toSet();

    // Add local registered users first
    for (final u in registeredUsers) {
      final email = (u['email'] as String? ?? '').toLowerCase();
      if (email.isNotEmpty) {
        combinedUsersMap[email] = {
          'email': email,
          'name': u['name'] ?? 'User',
          'role': u['role'] ?? 'user',
          'isBlocked': blockedList.contains(email) || (u['isBlocked'] == true),
          'xp': 0,
          'streak': 0,
          'totalPomodoro': 0,
          'todayPomodoro': 0,
          'history': <String, int>{},
          'lastDate': '',
        };
      }
    }

    // 2. Fetch from Firestore 'users' collection (dengan fallback ke doc.id jika field email tidak ada)
    try {
      final usersSnapshot = await FirebaseFirestore.instance.collection('users').get();
      for (final doc in usersSnapshot.docs) {
        final data = doc.data();
        final rawEmail = data['email']?.toString() ?? doc.id;
        if (rawEmail.isEmpty) continue;
        final email = rawEmail.contains('@') ? rawEmail.toLowerCase() : '$rawEmail@fokusin.app';

        final name = data['name']?.toString() ?? 'User';
        final role = data['role']?.toString() ?? (email.contains('admin') ? 'admin' : 'user');
        final isBlocked = blockedList.contains(email) || (data['isBlocked'] == true);
        final xp = (data['xp'] as num?)?.toInt() ?? 0;
        final streak = (data['streak'] as num?)?.toInt() ?? 0;

        if (combinedUsersMap.containsKey(email)) {
          combinedUsersMap[email]!['name'] = name;
          combinedUsersMap[email]!['role'] = role;
          combinedUsersMap[email]!['isBlocked'] = isBlocked;
          if (xp > (combinedUsersMap[email]!['xp'] as int)) combinedUsersMap[email]!['xp'] = xp;
          if (streak > (combinedUsersMap[email]!['streak'] as int)) combinedUsersMap[email]!['streak'] = streak;
        } else {
          combinedUsersMap[email] = {
            'email': email,
            'name': name,
            'role': role,
            'isBlocked': isBlocked,
            'xp': xp,
            'streak': streak,
            'totalPomodoro': 0,
            'todayPomodoro': 0,
            'history': <String, int>{},
            'lastDate': '',
          };
        }
      }
    } catch (e) {
      debugPrint("Error fetching users from Firestore 'users' collection: $e");
    }

    // 3. Fetch from Firestore 'user_stats' collection (most detailed stats)
    try {
      final statsSnapshot = await FirebaseFirestore.instance.collection('user_stats').get();
      for (final doc in statsSnapshot.docs) {
        final fsData = doc.data();
        final rawEmail = fsData['email']?.toString() ?? doc.id.replaceAll('_', '.');
        if (rawEmail.isEmpty) continue;
        final email = rawEmail.toLowerCase();

        final name = fsData['name']?.toString();
        final xp = (fsData['xp'] as num?)?.toInt() ?? 0;
        final streak = (fsData['streak'] as num?)?.toInt() ?? 0;
        final totalPomodoro = (fsData['totalPomodoro'] as num?)?.toInt() ?? 0;
        final todayPomodoro = (fsData['todayPomodoro'] as num?)?.toInt() ?? 0;
        final lastDate = fsData['lastPomodoroDate']?.toString() ?? '';

        Map<String, int> historyMap = {};
        if (fsData['pomodoroHistory'] is Map) {
          (fsData['pomodoroHistory'] as Map).forEach((k, v) {
            if (v is num) {
              historyMap[k.toString()] = v.toInt();
            } else if (v != null) {
              historyMap[k.toString()] = int.tryParse(v.toString()) ?? 0;
            }
          });
        }

        final isBlocked = blockedList.contains(email) || (fsData['isBlocked'] == true);

        if (combinedUsersMap.containsKey(email)) {
          final existing = combinedUsersMap[email]!;
          if (name != null && name.isNotEmpty) existing['name'] = name;
          existing['isBlocked'] = isBlocked;
          existing['xp'] = xp;
          existing['streak'] = streak;
          existing['totalPomodoro'] = totalPomodoro;
          existing['todayPomodoro'] = todayPomodoro;
          existing['history'] = historyMap;
          existing['lastDate'] = lastDate;
        } else {
          combinedUsersMap[email] = {
            'email': email,
            'name': name ?? email.split('@').first,
            'role': email.contains('admin') ? 'admin' : 'user',
            'isBlocked': isBlocked,
            'xp': xp,
            'streak': streak,
            'totalPomodoro': totalPomodoro,
            'todayPomodoro': todayPomodoro,
            'history': historyMap,
            'lastDate': lastDate,
          };
        }
      }
    } catch (e) {
      debugPrint("Error fetching user stats from Firestore 'user_stats' collection: $e");
    }

    return combinedUsersMap.values.toList();
  }

  static Future<Map<String, dynamic>?> getUserStatsFromFirestore(String email) async {
    if (email.isEmpty) return null;
    try {
      final docId = email.replaceAll('.', '_');
      final doc = await FirebaseFirestore.instance.collection('user_stats').doc(docId).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        Map<String, int> historyMap = {};
        if (data['pomodoroHistory'] is Map) {
          (data['pomodoroHistory'] as Map).forEach((k, v) {
            historyMap[k.toString()] = (v as num).toInt();
          });
        }
        return {
          'email': email,
          'name': data['name'] ?? 'User',
          'xp': (data['xp'] as num?)?.toInt() ?? 0,
          'streak': (data['streak'] as num?)?.toInt() ?? 0,
          'totalPomodoro': (data['totalPomodoro'] as num?)?.toInt() ?? 0,
          'todayPomodoro': (data['todayPomodoro'] as num?)?.toInt() ?? 0,
          'history': historyMap,
          'lastDate': data['lastPomodoroDate'] ?? '',
        };
      }
    } catch (e) {
      debugPrint("Error fetching single user stats: $e");
    }
    return null;
  }

  static Future<void> ensureDefaultAdmin() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    bool hasAdmin = list.any((u) => u.split('|').length >= 2 && u.split('|')[1].toLowerCase() == 'admin@fokusin.app');
    if (!hasAdmin) {
      list.add('Admin Fokusin|admin@fokusin.app|admin123|admin');
      await prefs.setStringList(_keyRegisteredUsers, list);
    }
  }

  static const String _keyBlacklistedEmails = 'blacklisted_emails';

  static Future<bool> isEmailBlacklisted(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;

    final prefs = await SharedPreferences.getInstance();
    final localList = prefs.getStringList(_keyBlacklistedEmails) ?? [];
    if (localList.any((e) => e.toLowerCase() == cleanEmail)) return true;

    try {
      final docId = cleanEmail.replaceAll('.', '_');
      final doc = await FirebaseFirestore.instance.collection('blacklisted_emails').doc(docId).get();
      if (doc.exists) {
        if (!localList.contains(cleanEmail)) {
          localList.add(cleanEmail);
          await prefs.setStringList(_keyBlacklistedEmails, localList);
        }
        return true;
      }
    } catch (e) {
      debugPrint("Error checking blacklisted email in Firestore: $e");
    }

    return false;
  }

  static Future<void> blacklistEmail(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final localList = prefs.getStringList(_keyBlacklistedEmails) ?? [];
    if (!localList.contains(cleanEmail)) {
      localList.add(cleanEmail);
      await prefs.setStringList(_keyBlacklistedEmails, localList);
    }

    try {
      final docId = cleanEmail.replaceAll('.', '_');
      await FirebaseFirestore.instance.collection('blacklisted_emails').doc(docId).set({
        'email': cleanEmail,
        'blacklistedAt': FieldValue.serverTimestamp(),
        'reason': 'Deleted by Admin',
      });
    } catch (e) {
      debugPrint("Error saving blacklisted email to Firestore: $e");
    }
  }

  static Future<bool> deleteUserAccount(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;

    // 1. Blacklist email agar tidak pernah bisa mendaftar kembali
    await blacklistEmail(cleanEmail);

    // 2. Hapus dari SharedPreferences lokal
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    list.removeWhere((item) {
      final parts = item.split('|');
      return parts.length >= 2 && parts[1].toLowerCase() == cleanEmail;
    });
    await prefs.setStringList(_keyRegisteredUsers, list);

    // 3. Hapus dokumen pengguna dari Firestore (users & user_stats)
    try {
      final docId = cleanEmail.replaceAll('.', '_');
      await FirebaseFirestore.instance.collection('user_stats').doc(docId).delete();

      final userSnap = await FirebaseFirestore.instance
          .collection('users')
          .where('email', isEqualTo: cleanEmail)
          .get();

      for (final doc in userSnap.docs) {
        await doc.reference.delete();
      }
    } catch (e) {
      debugPrint("Error deleting user docs from Firestore: $e");
    }

    return true;
  }

  static Future<bool> isUserBlocked(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyBlockedUsers) ?? [];
    if (list.any((e) => e.toLowerCase() == cleanEmail)) return true;

    try {
      final docId = cleanEmail.replaceAll('.', '_');
      final doc = await FirebaseFirestore.instance.collection('blocked_users').doc(docId).get();
      if (doc.exists) {
        if (!list.contains(cleanEmail)) {
          list.add(cleanEmail);
          await prefs.setStringList(_keyBlockedUsers, list);
        }
        return true;
      }
    } catch (_) {}

    return false;
  }

  static Future<void> blockUser(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyBlockedUsers) ?? [];
    if (!list.any((e) => e.toLowerCase() == cleanEmail)) {
      list.add(cleanEmail);
      await prefs.setStringList(_keyBlockedUsers, list);
    }

    try {
      final docId = cleanEmail.replaceAll('.', '_');
      await FirebaseFirestore.instance.collection('blocked_users').doc(docId).set({
        'email': cleanEmail,
        'blockedAt': FieldValue.serverTimestamp(),
      });

      final usersQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('email', isEqualTo: cleanEmail)
          .get();
      for (final doc in usersQuery.docs) {
        await doc.reference.update({'isBlocked': true});
      }
    } catch (_) {}
  }

  static Future<void> unblockUser(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyBlockedUsers) ?? [];
    list.removeWhere((e) => e.toLowerCase() == cleanEmail);
    await prefs.setStringList(_keyBlockedUsers, list);

    try {
      final docId = cleanEmail.replaceAll('.', '_');
      await FirebaseFirestore.instance.collection('blocked_users').doc(docId).delete();

      final usersQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('email', isEqualTo: cleanEmail)
          .get();
      for (final doc in usersQuery.docs) {
        await doc.reference.update({'isBlocked': false});
      }
    } catch (_) {}
  }

  static Future<bool> registerUser({required String name, required String email, required String password}) async {
    await ensureDefaultAdmin();
    final cleanEmail = email.trim().toLowerCase();

    // Tolak jika email ada di blacklist (telah dihapus oleh admin)
    if (await isEmailBlacklisted(cleanEmail)) {
      throw Exception('Email ini telah dihapus oleh Admin dan tidak dapat digunakan untuk mendaftar kembali.');
    }

    if (await isUserBlocked(cleanEmail)) {
      throw Exception('Email ini DIBLOKIR oleh Admin.');
    }

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    for (final u in list) {
      final parts = u.split('|');
      if (parts.length >= 2 && parts[1].toLowerCase() == cleanEmail) return false;
    }
    list.add('$name|$cleanEmail|$password');
    await prefs.setStringList(_keyRegisteredUsers, list);
    return true;
  }

  static Future<String?> loginUser({required String email, required String password}) async {
    await ensureDefaultAdmin();
    final cleanEmail = email.trim().toLowerCase();

    if (await isEmailBlacklisted(cleanEmail)) {
      return 'DELETED';
    }
    if (await isUserBlocked(cleanEmail)) {
      return 'BLOCKED';
    }
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    for (final u in list) {
      final parts = u.split('|');
      if (parts.length < 3) continue;
      if (parts[1].toLowerCase() == cleanEmail && parts[2] == password) {
        await prefs.setString(_keyCurrentUserName, parts[0]);
        await prefs.setString(_keyCurrentUserEmail, parts[1]);
        return parts[0];
      }
    }
    return null;
  }

  static Future<bool> isAdmin() async {
    final email = await getCurrentUserEmail();
    if (email.toLowerCase() == 'admin@fokusin.app' || email.toLowerCase().contains('admin')) {
      return true;
    }
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    for (final u in list) {
      final parts = u.split('|');
      if (parts.length >= 4 && parts[1].toLowerCase() == email.toLowerCase() && parts[3] == 'admin') {
        return true;
      }
    }
    return false;
  }

  static Future<List<Map<String, dynamic>>> getAllRegisteredUsers() async {
    await ensureDefaultAdmin();
    final prefs = await SharedPreferences.getInstance();

    final currentName = prefs.getString(_keyCurrentUserName) ?? '';
    final currentEmail = prefs.getString(_keyCurrentUserEmail) ?? '';
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];

    if (currentName.isNotEmpty && currentEmail.isNotEmpty) {
      bool exists = list.any((u) => u.split('|').length >= 2 && u.split('|')[1].toLowerCase() == currentEmail.toLowerCase());
      if (!exists) {
        list.add('$currentName|$currentEmail|pass123');
        await prefs.setStringList(_keyRegisteredUsers, list);
      }
    }

    final blockedList = prefs.getStringList(_keyBlockedUsers) ?? [];
    final result = <Map<String, dynamic>>[];
    for (final item in list) {
      final parts = item.split('|');
      if (parts.length >= 2) {
        final name = parts[0];
        final email = parts[1];
        final role = parts.length >= 4 ? parts[3] : (email.toLowerCase().contains('admin') ? 'admin' : 'user');
        final isBlocked = blockedList.any((b) => b.toLowerCase() == email.toLowerCase());
        result.add({
          'name': name,
          'email': email,
          'role': role,
          'isBlocked': isBlocked,
        });
      }
    }
    return result;
  }

  static Future<bool> deleteRegisteredUser(String email) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    int initialLen = list.length;
    list.removeWhere((item) {
      final parts = item.split('|');
      return parts.length >= 2 && parts[1].toLowerCase() == email.toLowerCase();
    });
    if (list.length != initialLen) {
      await prefs.setStringList(_keyRegisteredUsers, list);
      return true;
    }
    return false;
  }

  static Future<bool> isEmailRegistered(String email) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
    for (final u in list) {
      final parts = u.split('|');
      if (parts.length >= 2 && parts[1].toLowerCase() == email.toLowerCase()) return true;
    }
    return false;
  }

  static Future<void> setCurrentUser({required String name, required String email}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCurrentUserName, name);
    await prefs.setString(_keyCurrentUserEmail, email);
  }

  static Future<String> getCurrentUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyCurrentUserName) ?? 'User';
  }

  static Future<String> getCurrentUserEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyCurrentUserEmail) ?? '-';
  }

  static Future<void> updateCurrentUserName(String newName) async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_keyCurrentUserEmail) ?? '';
    if (email.isNotEmpty) {
      final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
      for (int i = 0; i < list.length; i++) {
        final parts = list[i].split('|');
        if (parts.length >= 3 && parts[1].toLowerCase() == email.toLowerCase()) {
          list[i] = '$newName|${parts[1]}|${parts[2]}';
          break;
        }
      }
      await prefs.setStringList(_keyRegisteredUsers, list);
    }
    await prefs.setString(_keyCurrentUserName, newName);
  }

  static Future<void> updateCurrentUserEmail(String newEmail) async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_keyCurrentUserName) ?? '';
    final oldEmail = prefs.getString(_keyCurrentUserEmail) ?? '';
    if (name.isNotEmpty && oldEmail.isNotEmpty) {
      final list = prefs.getStringList(_keyRegisteredUsers) ?? [];
      for (int i = 0; i < list.length; i++) {
        final parts = list[i].split('|');
        if (parts.length >= 3 && parts[1].toLowerCase() == oldEmail.toLowerCase()) {
          list[i] = '${parts[0]}|$newEmail|${parts[2]}';
          break;
        }
      }
      await prefs.setStringList(_keyRegisteredUsers, list);
    }
    await prefs.setString(_keyCurrentUserEmail, newEmail);
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyCurrentUserName);
    await prefs.remove(_keyCurrentUserEmail);
  }

  static Future<void> saveCustomTimer(int minutes, int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCustomMinutes, minutes);
    await prefs.setInt(_keyCustomSeconds, seconds);
  }

  static Future<Map<String, int>> loadCustomTimer() async {
    final prefs = await SharedPreferences.getInstance();
    return {'minutes': prefs.getInt(_keyCustomMinutes) ?? 25, 'seconds': prefs.getInt(_keyCustomSeconds) ?? 0};
  }

  static Future<List<Map<String, dynamic>>> loadCustomPresets() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyCustomPresets) ?? [];
    final result = <Map<String, dynamic>>[];
    for (final item in list) {
      final parts = item.split('|');
      if (parts.length >= 2) {
        result.add({'minutes': int.tryParse(parts[0]) ?? 0, 'seconds': int.tryParse(parts[1]) ?? 0, 'label': parts.length >= 3 ? parts[2] : ''});
      }
    }
    return result;
  }

  static Future<void> saveCustomPreset({required int minutes, required int seconds, String label = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyCustomPresets) ?? [];
    final key = '$minutes|$seconds';
    for (final item in list) {
      final parts = item.split('|');
      if (parts.length >= 2 && '${parts[0]}|${parts[1]}' == key) return;
    }
    list.add('$minutes|$seconds|$label');
    await prefs.setStringList(_keyCustomPresets, list);
  }

  static Future<void> deleteCustomPreset(int minutes, int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyCustomPresets) ?? [];
    list.removeWhere((item) {
      final parts = item.split('|');
      if (parts.length < 2) return false;
      return int.tryParse(parts[0]) == minutes && int.tryParse(parts[1]) == seconds;
    });
    await prefs.setStringList(_keyCustomPresets, list);
  }

  static Future<void> saveLockApp(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyLockApp, value);
  }

  static Future<bool> loadLockApp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyLockApp) ?? false;
  }

  static Future<void> saveXp(int xp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyXp, xp);
    syncUserStatsWithFirestore();
  }

  static Future<int> loadXp() async {
    if (await isAdmin()) return 999999;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyXp) ?? 0;
  }

  static Future<bool> deductXp(int amount) async {
    if (await isAdmin()) return true;
    final prefs = await SharedPreferences.getInstance();
    int currentXp = prefs.getInt(_keyXp) ?? 0;
    if (currentXp >= amount) {
      await prefs.setInt(_keyXp, currentXp - amount);
      syncUserStatsWithFirestore();
      return true;
    }
    return false;
  }

  static Future<void> saveCompletedChallenges(List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyCompletedChallenges, ids);
  }

  static Future<List<String>> loadCompletedChallenges() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyCompletedChallenges) ?? [];
  }

  static Future<int> loadTotalPomodoro() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyTotalPomodoro) ?? 0;
  }

  static Future<int> loadTodayPomodoro() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayStr();
    final lastDate = prefs.getString(_keyLastDate) ?? '';
    if (lastDate != today) return 0;
    return prefs.getInt(_keyTodayPomodoro) ?? 0;
  }

  static Future<int> loadStreak() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyStreak) ?? 0;
  }

  static Future<bool> loadEarlyBirdDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEarlyBirdDone) ?? false;
  }

  static Future<void> saveStreakFreeze(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyStreakFreeze, value);
  }

  static Future<bool> loadStreakFreeze() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyStreakFreeze) ?? false;
  }

  static Future<void> checkStreakStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayStr();
    final lastDate = prefs.getString(_keyLastDate) ?? '';
    if (lastDate.isEmpty) return;

    final alreadyBroken = prefs.getBool(_keyStreakBroken) ?? false;
    if (alreadyBroken) return;
    if (lastDate == today || _isYesterday(lastDate)) return;

    final hasFreeze = prefs.getBool(_keyStreakFreeze) ?? false;
    final currentStreak = prefs.getInt(_keyStreak) ?? 0;

    if (hasFreeze && currentStreak > 0) {
      await prefs.setBool(_keyStreakFreeze, false);
      await prefs.setString(_keyLastDate, _yesterdayStr());
    } else {
      if (currentStreak > 0) {
        await prefs.setInt(_keyLastStreakValue, currentStreak);
        await prefs.setInt(_keyStreak, 0);
        await prefs.setBool(_keyStreakBroken, true);
        syncUserStatsWithFirestore();
      }
    }
  }

  static Future<bool> isStreakBroken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyStreakBroken) ?? false;
  }

  static Future<int> loadLastStreakValue() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyLastStreakValue) ?? 0;
  }

  static Future<void> restoreStreak() async {
    final prefs = await SharedPreferences.getInstance();
    final lastValue = prefs.getInt(_keyLastStreakValue) ?? 0;
    await prefs.setInt(_keyStreak, lastValue);
    await prefs.setBool(_keyStreakBroken, false);
    await prefs.setString(_keyLastDate, _todayStr());
    syncUserStatsWithFirestore();
  }

  static Future<Map<String, int>> loadPomodoroHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyPomodoroHistory) ?? [];
    final result = <String, int>{};
    for (final item in list) {
      final parts = item.split('|');
      if (parts.length == 2) result[parts[0]] = int.tryParse(parts[1]) ?? 0;
    }
    return result;
  }

  static Future<void> _savePomodoroHistory(Map<String, int> history) async {
    final prefs = await SharedPreferences.getInstance();
    final list = history.entries.map((e) => '${e.key}|${e.value}').toList();
    await prefs.setStringList(_keyPomodoroHistory, list);
  }

  static Future<void> recordPomodoroCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayStr();
    final lastDate = prefs.getString(_keyLastDate) ?? '';
    final broken = prefs.getBool(_keyStreakBroken) ?? false;

    final total = (prefs.getInt(_keyTotalPomodoro) ?? 0) + 1;
    await prefs.setInt(_keyTotalPomodoro, total);

    int todayCount;
    int streak = prefs.getInt(_keyStreak) ?? 0;

    if (lastDate == today) {
      todayCount = (prefs.getInt(_keyTodayPomodoro) ?? 0) + 1;
    } else {
      todayCount = 1;
      if (broken) {
        streak = 1;
        await prefs.setBool(_keyStreakBroken, false);
      } else if (lastDate.isEmpty) {
        streak = 1;
      } else if (_isYesterday(lastDate)) {
        streak += 1;
      } else {
        if (streak > 0) await prefs.setInt(_keyLastStreakValue, streak);
        streak = 1;
      }
    }

    await prefs.setString(_keyLastDate, today);
    await prefs.setInt(_keyStreak, streak);
    await prefs.setInt(_keyTodayPomodoro, todayCount);

    final history = await loadPomodoroHistory();
    history[today] = todayCount;
    await _savePomodoroHistory(history);

    if (DateTime.now().hour < 10) await prefs.setBool(_keyEarlyBirdDone, true);

    syncUserStatsWithFirestore();
  }

  static Future<void> saveThemeColorIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyThemeColor, index);
  }

  static Future<int> loadThemeColorIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyThemeColor) ?? 0;
  }

  static Future<List<int>> loadOwnedThemes() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyOwnedThemes);
    if (list == null || list.isEmpty) return [0];
    return list.map((e) => int.tryParse(e) ?? 0).toList();
  }

  static Future<void> saveOwnedThemes(List<int> themes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyOwnedThemes, themes.map((e) => e.toString()).toList());
  }

  static Future<List<String>> loadOwnedFrames() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyOwnedFrames) ?? ['default'];
  }

  static Future<void> saveOwnedFrames(List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyOwnedFrames, ids);
  }

  static Future<String> loadEquippedFrame() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyEquippedFrame) ?? 'default';
  }

  static Future<void> saveEquippedFrame(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyEquippedFrame, id);
  }

  static Future<List<String>> loadOwnedMusic() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final docSnap = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (docSnap.exists && docSnap.data() != null) {
          final data = docSnap.data() as Map<String, dynamic>;
          final list = (data['owned_music'] as List?)?.map((e) => e.toString()).toList();
          if (list != null && list.isNotEmpty) {
            await saveOwnedMusicLocal(list);
            return list;
          }
        }
      }
    } catch (e) {
      debugPrint("Error loading owned music from Firestore: $e");
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyOwnedMusic) ?? [];
  }

  static Future<void> saveOwnedMusicLocal(List<String> titles) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyOwnedMusic, titles);
  }

  static Future<void> saveOwnedMusic(List<String> titles) async {
    await saveOwnedMusicLocal(titles);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'owned_music': titles,
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint("Error syncing owned music to Firestore: $e");
    }
  }

  static Future<void> saveSelectedMusic(String music) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySelectedMusic, music);
  }

  static Future<String> loadSelectedMusic() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keySelectedMusic) ?? 'Rain Sounds';
  }

  static Future<void> saveCustomMusicTrack(MusicTrack track) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyCustomMusicTracks) ?? [];
    list.add(track.toStorageString());
    await prefs.setStringList(_keyCustomMusicTracks, list);
  }

  static Future<List<MusicTrack>> loadCustomMusicTracks() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyCustomMusicTracks) ?? [];
    return list.map((str) => MusicTrack.fromStorageString(str)).toList();
  }

  static Future<void> deleteCustomMusicTrack(String title) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyCustomMusicTracks) ?? [];
    list.removeWhere((str) => str.split('|').first.toLowerCase() == title.toLowerCase());
    await prefs.setStringList(_keyCustomMusicTracks, list);
  }

  static Future<void> saveApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApiKey, key);
  }

  static Future<String> loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyApiKey) ?? '';
  }

  static String _todayStr() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  static String _yesterdayStr() {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    return '${yesterday.year}-${yesterday.month}-${yesterday.day}';
  }

  static bool _isYesterday(String dateStr) {
    if (dateStr.isEmpty) return false;
    final parts = dateStr.split('-').map(int.parse).toList();
    final date = DateTime(parts[0], parts[1], parts[2]);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    return date.year == yesterday.year && date.month == yesterday.month && date.day == yesterday.day;
  }

  static Future<void> saveTimerEndTime(DateTime endTime) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyGangTimerEnd, endTime.toIso8601String());
  }

  static Future<DateTime?> getTimerEndTime() async {
    final prefs = await SharedPreferences.getInstance();
    final endTimeString = prefs.getString(_keyGangTimerEnd);
    if (endTimeString != null) {
      return DateTime.parse(endTimeString);
    }
    return null;
  }

  static Future<void> clearTimer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyGangTimerEnd);
  }

  static Future<void> savePomodoroEndTime(DateTime endTime) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPomodoroTimerEnd, endTime.toIso8601String());
  }

  static Future<DateTime?> getPomodoroEndTime() async {
    final prefs = await SharedPreferences.getInstance();
    final endTimeString = prefs.getString(_keyPomodoroTimerEnd);
    if (endTimeString != null) {
      return DateTime.parse(endTimeString);
    }
    return null;
  }

  static Future<void> clearPomodoroTimer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyPomodoroTimerEnd);
  }

  static Future<void> saveNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotificationsEnabled, enabled);
  }

  static Future<bool> loadNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyNotificationsEnabled) ?? true;
  }

  static Future<void> saveFocusReminderSettings({required bool enabled, required int hour, required int minute}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFocusReminderEnabled, enabled);
    await prefs.setInt(_keyFocusReminderHour, hour);
    await prefs.setInt(_keyFocusReminderMinute, minute);
  }

  static Future<Map<String, dynamic>> loadFocusReminderSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'enabled': prefs.getBool(_keyFocusReminderEnabled) ?? true,
      'hour': prefs.getInt(_keyFocusReminderHour) ?? 8,
      'minute': prefs.getInt(_keyFocusReminderMinute) ?? 0,
    };
  }

  static Future<void> saveStreakWarningSettings({required bool enabled, required int hour, required int minute}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyStreakWarningEnabled, enabled);
    await prefs.setInt(_keyStreakWarningHour, hour);
    await prefs.setInt(_keyStreakWarningMinute, minute);
  }

  static Future<Map<String, dynamic>> loadStreakWarningSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'enabled': prefs.getBool(_keyStreakWarningEnabled) ?? true,
      'hour': prefs.getInt(_keyStreakWarningHour) ?? 18,
      'minute': prefs.getInt(_keyStreakWarningMinute) ?? 0,
    };
  }

  static Future<void> saveChallengeReminderSettings({required bool enabled, required int hour, required int minute}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyChallengeReminderEnabled, enabled);
    await prefs.setInt(_keyChallengeReminderHour, hour);
    await prefs.setInt(_keyChallengeReminderMinute, minute);
  }

  static Future<Map<String, dynamic>> loadChallengeReminderSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'enabled': prefs.getBool(_keyChallengeReminderEnabled) ?? true,
      'hour': prefs.getInt(_keyChallengeReminderHour) ?? 9,
      'minute': prefs.getInt(_keyChallengeReminderMinute) ?? 0,
    };
  }

  static Future<void> saveLastWeeklyResetDate(DateTime date) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastWeeklyResetDate, date.toIso8601String());
  }

  static Future<DateTime?> loadLastWeeklyResetDate() async {
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_keyLastWeeklyResetDate);
    if (str != null) return DateTime.tryParse(str);
    return null;
  }
}