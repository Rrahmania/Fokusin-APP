import 'dart:async';
import 'package:flutter/material.dart';
import 'package:vibration/vibration.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:screen_lock_detector/screen_lock_detector.dart';
import 'storage_service.dart';
import 'challenge_service.dart';
import 'notification_service.dart';

class TimerService extends ChangeNotifier with WidgetsBindingObserver {
  static final TimerService instance = TimerService._internal();
  TimerService._internal();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final AudioPlayer _alarmPlayer = AudioPlayer();

  int selectedMinutes = 25;
  int selectedSeconds = 0;
  int remainingSeconds = 25 * 60;
  bool isRunning = false;
  bool isFailed = false;

  int? activePreset = 25;
  int activeCustomIndex = -1;

  String selectedActivity = 'Belajar';
  String selectedMusic = 'Lo-fi Focus';

  Timer? _timer;
  DateTime? _endTime; // Sumber kebenaran waktu berakhir

  StreamSubscription<ScreenStatus>? _screenLockSubscription;
  bool _isScreenLocked = false;
  Timer? _gracePeriodTimer;

  String get timerText {
    final h = remainingSeconds ~/ 3600;
    final m = (remainingSeconds % 3600) ~/ 60;
    final s = remainingSeconds % 60;
    if (h > 0) return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void init() {
    WidgetsBinding.instance.addObserver(this);
    _initScreenLockDetector();
  }

  void _initScreenLockDetector() {
    ScreenLockDetector.checkScreenStatus().then((status) {
      _isScreenLocked = (status == ScreenStatus.locked);
    });
    _screenLockSubscription = ScreenLockDetector.statusStream.listen((status) {
      _isScreenLocked = (status == ScreenStatus.locked);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (!isRunning || isFailed) return;
      _gracePeriodTimer?.cancel();
      _gracePeriodTimer = Timer(const Duration(milliseconds: 1000), () {
        if (!_isScreenLocked && isRunning) {
          _failSession();
        }
      });
    } else if (state == AppLifecycleState.resumed) {
      _gracePeriodTimer?.cancel();
      if (isRunning && !isFailed) {
        _syncTimerState();
      }
    }
  }

  Future<void> _syncTimerState() async {
    final endTime = await StorageService.getPomodoroEndTime();
    if (endTime != null) {
      _endTime = endTime;
      final diff = endTime.difference(DateTime.now()).inSeconds;
      if (diff <= 0) {
        _onComplete();
      } else {
        remainingSeconds = diff;
        notifyListeners();
        // Pastikan ticker berjalan setelah resume
        if (isRunning) _startTicker();
      }
    }
  }

  void _failSession() {
    _timer?.cancel();
    isRunning = false;
    isFailed = true;
    _endTime = null;
    StorageService.clearPomodoroTimer();

    Vibration.hasVibrator().then((bool? hasVibrator) {
      if (hasVibrator == true) {
        Vibration.vibrate(pattern: [500, 200, 500, 200, 500]);
      }
    });

    notifyListeners();
  }

  void selectPreset(int minutes) {
    _timer?.cancel();
    isRunning = false;
    isFailed = false;
    _endTime = null;
    selectedMinutes = minutes;
    selectedSeconds = 0;
    remainingSeconds = minutes * 60;
    activePreset = minutes;
    activeCustomIndex = -1;
    StorageService.clearPomodoroTimer();
    notifyListeners();
  }

  void selectCustomPreset({required int minutes, required int seconds, required int index, String? activity}) {
    _timer?.cancel();
    isRunning = false;
    isFailed = false;
    _endTime = null;
    selectedMinutes = minutes;
    selectedSeconds = seconds;
    remainingSeconds = minutes * 60 + seconds;
    activePreset = null;
    activeCustomIndex = index;
    if (activity != null) selectedActivity = activity;
    StorageService.clearPomodoroTimer();
    notifyListeners();
  }

  void setActivity(String activity) {
    if (isRunning) return;
    selectedActivity = activity;
    notifyListeners();
  }

  void setMusic(String music) {
    selectedMusic = music;
    notifyListeners();
  }

  void toggle() => isRunning ? pause() : start();

  void start() {
    if (isRunning) return;

    int totalConfiguredSeconds = (selectedMinutes * 60) + selectedSeconds;
    if (totalConfiguredSeconds < 60) return;

    if (remainingSeconds <= 0) {
      remainingSeconds = totalConfiguredSeconds;
    }

    isRunning = true;
    isFailed = false;
    notifyListeners();

    _endTime = DateTime.now().add(Duration(seconds: remainingSeconds));
    StorageService.savePomodoroEndTime(_endTime!);

    _startTicker();
  }

  // ================= PERBAIKAN BUG 3: Ticker berbasis endTime =================
  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (t) async {
      if (!isRunning || isFailed) {
        t.cancel();
        return;
      }

      DateTime? end = _endTime;
      if (end == null) {
        end = await StorageService.getPomodoroEndTime();
        _endTime = end;
      }

      if (end == null) {
        if (remainingSeconds > 0) {
          remainingSeconds--;
          notifyListeners();
        } else {
          t.cancel();
        }
        return;
      }

      final diff = end.difference(DateTime.now()).inSeconds;
      if (diff <= 0) {
        t.cancel();
        remainingSeconds = 0;
        notifyListeners();
        _onComplete();
      } else {
        if (remainingSeconds != diff) {
          remainingSeconds = diff;
          notifyListeners();
        }
      }
    });
  }

  void pause() {
    _timer?.cancel();
    isRunning = false;
    _endTime = null;
    StorageService.clearPomodoroTimer();
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    isRunning = false;
    isFailed = false;
    _endTime = null;
    remainingSeconds = selectedMinutes * 60 + selectedSeconds;
    StorageService.clearPomodoroTimer();
    notifyListeners();
  }

  Future<void> _onComplete() async {
    if (isFailed) return;

    int totalConfiguredSeconds = (selectedMinutes * 60) + selectedSeconds;
    if (totalConfiguredSeconds < 60) {
      reset();
      return;
    }

    isRunning = false;
    remainingSeconds = 0;
    _endTime = null;
    StorageService.clearPomodoroTimer();
    notifyListeners();

    try {
      await _alarmPlayer.setReleaseMode(ReleaseMode.loop);
      await _alarmPlayer.play(AssetSource('sounds/alarm.mp3'));
    } catch (e) {
      debugPrint('Gagal memutar alarm: $e');
    }

    await StorageService.recordPomodoroCompleted();
    final result = await ChallengeService.evaluate();

    await NotificationService.instance.showNotification(
      id: 200,
      title: 'Sesi Fokus Selesai! 🎉',
      body: 'Kerja bagus! Sesi $selectedActivity telah selesai. XP bertambah!',
    );

    final context = navigatorKey.currentContext;
    if (context == null) return;

    Vibration.hasVibrator().then((bool? hasVibrator) {
      if (hasVibrator == true) {
        Vibration.vibrate(pattern: [1000, 1000], repeat: 0);
      }
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('$selectedActivity selesai! 🎉'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Great job! Kamu berhasil menyelesaikan sesi $selectedActivity.'),
            if (result.xpGained > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2C5F51).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('+${result.xpGained} XP', style: const TextStyle(color: Color(0xFF2C5F51), fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    ...result.newlyCompleted.map((c) => Text('🏆 ${c.title}', style: const TextStyle(fontSize: 12, color: Color(0xFF2C5F51)))),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              _alarmPlayer.stop();
              Vibration.cancel();
              Navigator.pop(context);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _screenLockSubscription?.cancel();
    _gracePeriodTimer?.cancel();
    _timer?.cancel();
    _alarmPlayer.dispose();
    Vibration.cancel();
    super.dispose();
  }
}