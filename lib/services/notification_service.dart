import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'storage_service.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._internal();
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();

  static const int idFocusReminder = 101;
  static const int idStreakWarning = 102;
  static const int idChallengeReminder = 103;
  static const int idWeeklyReset = 104;
  static const int idInstantTest = 999;

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();

    const androidInitSettings = AndroidInitializationSettings('@mipmap/launcher_icon');
    const iosInitSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidInitSettings,
      iOS: iosInitSettings,
    );

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        debugPrint("Notification clicked: ${response.payload}");
      },
    );

    // Request permissions
    await requestPermissions();

    _initialized = true;

    // Run background/init checks
    await checkAndResetWeeklyChallenges();
    await updateAllSchedules();
  }

  Future<bool?> requestPermissions() async {
    final androidImplementation =
        _notificationsPlugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImplementation != null) {
      return await androidImplementation.requestNotificationsPermission();
    }
    return null;
  }

  Future<NotificationDetails> _getNotificationDetails({
    String channelId = 'fokusin_channel',
    String channelName = 'Pengingat Fokus & Streak',
    String channelDescription = 'Notifikasi pengingat sesi fokus, streak terancam, dan tantangan',
  }) async {
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
      icon: '@mipmap/launcher_icon',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    return NotificationDetails(android: androidDetails, iOS: iosDetails);
  }

  /// Send immediate local notification
  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final enabled = await StorageService.loadNotificationsEnabled();
    if (!enabled) return;

    final details = await _getNotificationDetails();
    await _notificationsPlugin.show(id, title, body, details, payload: payload);
  }

  /// Trigger test notification
  Future<void> showTestNotification() async {
    await showNotification(
      id: idInstantTest,
      title: 'Fokusin Push Notification 🚀',
      body: 'Sistem notifikasi berhasil terhubung! Kamu akan menerima pengingat fokus & streak otomatis.',
    );
  }

  /// 1. Pengingat Jadwal Fokus (Focus Schedule Reminder)
  Future<void> scheduleFocusReminder() async {
    await _notificationsPlugin.cancel(idFocusReminder);

    final notificationsEnabled = await StorageService.loadNotificationsEnabled();
    final focusSettings = await StorageService.loadFocusReminderSettings();

    if (!notificationsEnabled || focusSettings['enabled'] != true) return;

    final int hour = focusSettings['hour'] as int? ?? 8;
    final int minute = focusSettings['minute'] as int? ?? 0;

    final scheduledDate = _nextInstanceOfTime(hour, minute);
    final details = await _getNotificationDetails();

    try {
      await _notificationsPlugin.zonedSchedule(
        idFocusReminder,
        'Waktunya Fokus! 🎯',
        'Saatnya memulai sesi belajar/kerja untuk mencapai target fokusmu hari ini.',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint("Gagal menjadwalkan focus reminder: $e");
    }
  }

  /// 2. Peringatan Streak Terancam (Streak Danger Warning)
  Future<void> scheduleStreakWarning() async {
    await _notificationsPlugin.cancel(idStreakWarning);

    final notificationsEnabled = await StorageService.loadNotificationsEnabled();
    final streakSettings = await StorageService.loadStreakWarningSettings();

    if (!notificationsEnabled || streakSettings['enabled'] != true) return;

    final int hour = streakSettings['hour'] as int? ?? 18;
    final int minute = streakSettings['minute'] as int? ?? 0;

    final scheduledDate = _nextInstanceOfTime(hour, minute);
    final details = await _getNotificationDetails();

    try {
      await _notificationsPlugin.zonedSchedule(
        idStreakWarning,
        'Streak-mu Terancam Putus! 🔥',
        'Kamu belum melakukan sesi Pomodoro hari ini. Selesaikan 1 sesi sebelum hari berganti!',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint("Gagal menjadwalkan streak warning: $e");
    }
  }

  /// Realtime check if streak is in danger right now and notify
  Future<void> checkAndSendStreakWarningIfNeeded() async {
    final notificationsEnabled = await StorageService.loadNotificationsEnabled();
    if (!notificationsEnabled) return;

    final todayCount = await StorageService.loadTodayPomodoro();
    final streak = await StorageService.loadStreak();

    // If afternoon/evening (>= 17:00), today count is 0 and user has active streak
    final now = DateTime.now();
    if (now.hour >= 17 && todayCount == 0 && streak > 0) {
      await showNotification(
        id: idStreakWarning,
        title: 'Peringatan Streak Terancam! 🔥',
        body: 'Kamu belum sesi Pomodoro hari ini & streak $streak harimu terancam putus! Selesaikan 1 sesi sekarang.',
      );
    }
  }

  /// 3. Buat agar tantangan diperbaharui setiap minggu (Weekly Challenge Renewal)
  Future<bool> checkAndResetWeeklyChallenges() async {
    final now = DateTime.now();
    final lastReset = await StorageService.loadLastWeeklyResetDate();

    if (lastReset == null) {
      // First run: store current timestamp as baseline
      await StorageService.saveLastWeeklyResetDate(now);
      return false;
    }

    // Check if 7 days (or 1 week) have elapsed since last reset date
    final difference = now.difference(lastReset);
    if (difference.inDays >= 7) {
      // Reset completed challenges list
      await StorageService.saveCompletedChallenges([]);
      await StorageService.saveLastWeeklyResetDate(now);

      // Trigger notification for newly updated challenges
      final notificationsEnabled = await StorageService.loadNotificationsEnabled();
      if (notificationsEnabled) {
        await showNotification(
          id: idWeeklyReset,
          title: 'Tantangan Mingguan Baru! 🏆',
          body: 'Tantangan fokus minggu ini telah diperbarui! Kerjakan tantangan baru dan kumpulkan XP bonus.',
        );
      }
      return true;
    }
    return false;
  }

  /// Helper to calculate next weekly reset DateTime & remaining days/hours
  Future<Duration> getTimeUntilNextWeeklyReset() async {
    final now = DateTime.now();
    final lastReset = await StorageService.loadLastWeeklyResetDate() ?? now;
    final nextReset = lastReset.add(const Duration(days: 7));
    if (nextReset.isBefore(now)) return Duration.zero;
    return nextReset.difference(now);
  }

  /// 4. Pengingat Tantangan Harian (Daily Challenge Reminder)
  Future<void> scheduleChallengeReminder() async {
    await _notificationsPlugin.cancel(idChallengeReminder);

    final notificationsEnabled = await StorageService.loadNotificationsEnabled();
    final challengeSettings = await StorageService.loadChallengeReminderSettings();

    if (!notificationsEnabled || challengeSettings['enabled'] != true) return;

    final int hour = challengeSettings['hour'] as int? ?? 9;
    final int minute = challengeSettings['minute'] as int? ?? 0;

    final scheduledDate = _nextInstanceOfTime(hour, minute);
    final details = await _getNotificationDetails();

    try {
      await _notificationsPlugin.zonedSchedule(
        idChallengeReminder,
        'Tantangan Hari Ini Menunggumu! 🏆',
        'Cek menu Challenges, selesaikan target harianmu dan dapatkan XP!',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint("Gagal menjadwalkan challenge reminder: $e");
    }
  }

  /// Update all schedules when user changes settings or app starts
  Future<void> updateAllSchedules() async {
    await scheduleFocusReminder();
    await scheduleStreakWarning();
    await scheduleChallengeReminder();
  }

  /// Cancel all scheduled notifications
  Future<void> cancelAll() async {
    await _notificationsPlugin.cancelAll();
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }
}
