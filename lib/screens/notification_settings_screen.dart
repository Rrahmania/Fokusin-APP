import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/notification_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  bool notificationsEnabled = true;

  bool focusEnabled = true;
  TimeOfDay focusTime = const TimeOfDay(hour: 8, minute: 0);

  bool streakEnabled = true;
  TimeOfDay streakTime = const TimeOfDay(hour: 18, minute: 0);

  bool challengeEnabled = true;
  TimeOfDay challengeTime = const TimeOfDay(hour: 9, minute: 0);

  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final enabled = await StorageService.loadNotificationsEnabled();
    final focus = await StorageService.loadFocusReminderSettings();
    final streak = await StorageService.loadStreakWarningSettings();
    final challenge = await StorageService.loadChallengeReminderSettings();

    if (!mounted) return;
    setState(() {
      notificationsEnabled = enabled;

      focusEnabled = focus['enabled'] ?? true;
      focusTime = TimeOfDay(hour: focus['hour'] ?? 8, minute: focus['minute'] ?? 0);

      streakEnabled = streak['enabled'] ?? true;
      streakTime = TimeOfDay(hour: streak['hour'] ?? 18, minute: streak['minute'] ?? 0);

      challengeEnabled = challenge['enabled'] ?? true;
      challengeTime = TimeOfDay(hour: challenge['hour'] ?? 9, minute: challenge['minute'] ?? 0);

      loading = false;
    });
  }

  Future<void> _toggleGlobalNotifications(bool value) async {
    setState(() => notificationsEnabled = value);
    await StorageService.saveNotificationsEnabled(value);
    if (!value) {
      await NotificationService.instance.cancelAll();
    } else {
      await NotificationService.instance.requestPermissions();
      await NotificationService.instance.updateAllSchedules();
    }
  }

  Future<void> _saveFocusSettings() async {
    await StorageService.saveFocusReminderSettings(
      enabled: focusEnabled,
      hour: focusTime.hour,
      minute: focusTime.minute,
    );
    await NotificationService.instance.scheduleFocusReminder();
  }

  Future<void> _saveStreakSettings() async {
    await StorageService.saveStreakWarningSettings(
      enabled: streakEnabled,
      hour: streakTime.hour,
      minute: streakTime.minute,
    );
    await NotificationService.instance.scheduleStreakWarning();
  }

  Future<void> _saveChallengeSettings() async {
    await StorageService.saveChallengeReminderSettings(
      enabled: challengeEnabled,
      hour: challengeTime.hour,
      minute: challengeTime.minute,
    );
    await NotificationService.instance.scheduleChallengeReminder();
  }

  Future<void> _pickTime(TimeOfDay initialTime, Function(TimeOfDay) onSelected) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return Theme(
          data: AppTheme.isDarkMode ? ThemeData.dark() : ThemeData.light(),
          child: child!,
        );
      },
    );
    if (picked != null) {
      onSelected(picked);
    }
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute WIB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        title: Text('Pengaturan Notifikasi', style: TextStyle(color: AppTheme.txt, fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.bg,
        elevation: 0,
        iconTheme: IconThemeData(color: AppTheme.txt),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Global switch
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.border, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: notificationsEnabled ? AppTheme.lightTeal : Colors.grey.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            notificationsEnabled ? Icons.notifications_active : Icons.notifications_off,
                            color: notificationsEnabled ? AppTheme.primary : AppTheme.txtGrey,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Aktifkan Push Notifikasi', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.txt)),
                              const SizedBox(height: 2),
                              Text('Terima pengingat fokus & streak di perangkatmu', style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                            ],
                          ),
                        ),
                        Switch(
                          value: notificationsEnabled,
                          onChanged: _toggleGlobalNotifications,
                          activeColor: AppTheme.primary,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                  Text('Jadwal & Fitur Notifikasi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                  const SizedBox(height: 12),

                  // 1. Pengingat Jadwal Fokus
                  _NotificationCard(
                    title: 'Pengingat Jadwal Fokus',
                    subtitle: 'Notifikasi harian untuk memulai jam belajar/kerja',
                    icon: Icons.timer,
                    enabled: notificationsEnabled && focusEnabled,
                    timeText: _formatTimeOfDay(focusTime),
                    onToggle: (val) async {
                      setState(() => focusEnabled = val);
                      await _saveFocusSettings();
                    },
                    onTimeTap: () async {
                      await _pickTime(focusTime, (picked) {
                        setState(() => focusTime = picked);
                        _saveFocusSettings();
                      });
                    },
                  ),

                  const SizedBox(height: 14),

                  // 2. Peringatan Streak Terancam
                  _NotificationCard(
                    title: 'Peringatan Streak Terancam',
                    subtitle: 'Notifikasi di sore/malam jika belum ada sesi Pomodoro',
                    icon: Icons.local_fire_department,
                    iconColor: Colors.orange,
                    enabled: notificationsEnabled && streakEnabled,
                    timeText: _formatTimeOfDay(streakTime),
                    onToggle: (val) async {
                      setState(() => streakEnabled = val);
                      await _saveStreakSettings();
                    },
                    onTimeTap: () async {
                      await _pickTime(streakTime, (picked) {
                        setState(() => streakTime = picked);
                        _saveStreakSettings();
                      });
                    },
                  ),

                  const SizedBox(height: 14),

                  // 3. Pengingat Tantangan Harian
                  _NotificationCard(
                    title: 'Pengingat Tantangan Harian',
                    subtitle: 'Notifikasi harian saat tantangan baru dapat dikerjakan',
                    icon: Icons.emoji_events,
                    iconColor: Colors.amber,
                    enabled: notificationsEnabled && challengeEnabled,
                    timeText: _formatTimeOfDay(challengeTime),
                    onToggle: (val) async {
                      setState(() => challengeEnabled = val);
                      await _saveChallengeSettings();
                    },
                    onTimeTap: () async {
                      await _pickTime(challengeTime, (picked) {
                        setState(() => challengeTime = picked);
                        _saveChallengeSettings();
                      });
                    },
                  ),

                  const SizedBox(height: 14),

                  // 4. Pembaruan Tantangan Mingguan (Info card)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.border, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.purple.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.autorenew, color: Colors.purple, size: 24),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Pembaruan Tantangan Mingguan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.txt)),
                              const SizedBox(height: 4),
                              Text('Tantangan di-reset otomatis setiap 7 hari & notifikasi otomatis dikirim saat siklus baru dimulai.', style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color? iconColor;
  final bool enabled;
  final String timeText;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTimeTap;

  const _NotificationCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.iconColor,
    required this.enabled,
    required this.timeText,
    required this.onToggle,
    required this.onTimeTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (iconColor ?? AppTheme.primary).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor ?? AppTheme.primary, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.txt)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                onChanged: onToggle,
                activeColor: AppTheme.primary,
              ),
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            InkWell(
              onTap: onTimeTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.access_time_rounded, size: 18, color: AppTheme.txtGrey),
                        const SizedBox(width: 8),
                        Text('Waktu Pengingat:', style: TextStyle(fontSize: 13, color: AppTheme.txtGrey)),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.lightTeal,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        timeText,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
