import 'dart:async';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vibration/vibration.dart';
import 'package:screen_lock_detector/screen_lock_detector.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/music_service.dart';

class GangTimerScreen extends StatefulWidget {
  final String gangName;
  final String gangId;
  final int durationMinutes;
  final bool isOneTime;

  const GangTimerScreen({
    super.key,
    required this.gangName,
    required this.gangId,
    required this.durationMinutes,
    required this.isOneTime,
  });

  @override
  State<GangTimerScreen> createState() => _GangTimerScreenState();
}

class _GangTimerScreenState extends State<GangTimerScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late int totalSeconds;
  late int remainingSeconds;
  bool isRunning = false;
  bool isFrozen = false;
  bool isFailed = false;
  bool _isCompleted = false;

  Timer? _timer;
  DateTime? _endTime;

  // Freeze
  DateTime? _freezeEndTime;
  Timer? _freezeTicker;
  int freezeRemainingSeconds = 0;

  // Sticker
  int _lastStickerTrigger = 0;
  String activeStickerImage = '';
  late AnimationController _stickerController;
  final AudioPlayer _sfxPlayer = AudioPlayer();

  // Gang Music
  String? _gangMusicTrackId;
  bool _gangMusicIsPlaying = false;

  // Session state
  String? _sessionStatus;
  String? _sessionFailedBy;
  bool _hasShownFailedDialog = false;

  // Screen Lock / Sleep detection
  StreamSubscription<ScreenStatus>? _screenLockSub;
  bool _isScreenLocked = false;
  Timer? _appPausedTimer;
  bool _isHandlingExit = false;

  int userXp = 0;
  String currentUser = 'User';
  final int costFreeze = 20;
  final int costAddTime = 30;
  final int costGangMusic = 10;
  final int xpPerMinute = 3;

  int get rewardXp => widget.durationMinutes * xpPerMinute;

  StreamSubscription<DocumentSnapshot>? _gangSubscription;

  final List<Map<String, String>> stickerList = [
    {'image': 'assets/images/happy.jpeg', 'sound': 'happy.mp3'},
    {'image': 'assets/images/sad.jpg', 'sound': 'sad.mp3'},
    {'image': 'assets/images/laugh.jpeg', 'sound': 'laugh.mp3'},
    {'image': 'assets/images/frustrated.jpeg', 'sound': 'frustrated.mp3'},
    {'image': 'assets/images/startled.jpg', 'sound': 'startled.mp3'},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    totalSeconds = widget.durationMinutes * 60;
    remainingSeconds = totalSeconds;

    _stickerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _loadUser();
    MusicService.instance.addListener(_onMusicChanged);

    // Screen lock detection untuk bedakan sleep vs keluar aplikasi
    ScreenLockDetector.checkScreenStatus().then((status) {
      _isScreenLocked = (status == ScreenStatus.locked);
    });
    _screenLockSub = ScreenLockDetector.statusStream.listen((status) {
      _isScreenLocked = (status == ScreenStatus.locked);
    });

    _gangSubscription = FirebaseFirestore.instance
        .collection('gangs')
        .doc(widget.gangId)
        .snapshots()
        .listen(_onGangSnapshot);
  }

  // ================= SINKRONISASI REAL-TIME =================
  void _onGangSnapshot(DocumentSnapshot snapshot) {
    if (!snapshot.exists) {
      if (!_isCompleted && !_hasShownFailedDialog) {
        _hasShownFailedDialog = true;
        _showGangDeletedDialog();
      }
      return;
    }
    final data = snapshot.data() as Map<String, dynamic>?;
    if (data == null) return;

    final status = data['sessionStatus'] as String? ?? 'idle';
    final failedBy = data['sessionFailedBy'] as String?;
    final endTimestamp = data['timerEndTime'] as Timestamp?;
    final paused = data['timerPaused'] as bool? ?? false;
    final savedRemaining = (data['timerRemainingSeconds'] as num?)?.toInt();

    // 1. Cek status sesi
    if (status == 'failed' && !_hasShownFailedDialog) {
      _hasShownFailedDialog = true;
      _sessionFailedBy = failedBy;
      _handleSessionFailed(failedBy ?? 'Anggota lain');
      return;
    }

    if (status == 'running' && _hasShownFailedDialog) {
      _hasShownFailedDialog = false;
      setState(() {
        isFailed = false;
        _sessionFailedBy = null;
      });
    }

    // 2. Timer
    if (endTimestamp != null && !_isCompleted && !isFailed) {
      final endTime = endTimestamp.toDate();
      _endTime = endTime;
      final diff = endTime.difference(DateTime.now()).inSeconds;

      if (diff > 0) {
        if (!isRunning) _startTicker();
        if (mounted) {
          setState(() {
            isRunning = true;
            remainingSeconds = diff;
          });
        }
      } else if (diff <= 0 && (isRunning || remainingSeconds > 0)) {
        _timer?.cancel();
        _isCompleted = true;
        _completeGangSession();
      }
    } else if (paused && savedRemaining != null && !isFailed) {
      _timer?.cancel();
      _endTime = null;
      if (mounted) {
        setState(() {
          isRunning = false;
          remainingSeconds = savedRemaining;
        });
      }
    } else if (endTimestamp == null && !paused && isRunning) {
      _timer?.cancel();
      _endTime = null;
      if (mounted) setState(() => isRunning = false);
    }

    // 3. Freeze
    final freezeTimestamp = data['freezeEndTime'] as Timestamp?;
    if (freezeTimestamp != null) {
      final freezeEnd = freezeTimestamp.toDate();
      if (freezeEnd.isAfter(DateTime.now())) {
        _freezeEndTime = freezeEnd;
        if (!isFrozen) {
          setState(() => isFrozen = true);
          _startFreezeTicker();
        }
      } else {
        if (isFrozen) {
          _stopFreezeTicker();
          if (mounted) setState(() => isFrozen = false);
        }
      }
    } else {
      if (isFrozen) {
        _stopFreezeTicker();
        if (mounted) setState(() => isFrozen = false);
      }
    }

    // 4. Sticker
    final trigger = (data['stickerTrigger'] as num?)?.toInt() ?? 0;
    if (trigger > _lastStickerTrigger) {
      _lastStickerTrigger = trigger;
      final sticker = data['lastSticker'] as Map<String, dynamic>?;
      if (sticker != null) {
        final image = sticker['image'] as String? ?? '';
        final sound = sticker['sound'] as String? ?? '';
        final sender = sticker['sender'] as String? ?? '';
        final stickerSessionId = sticker['sessionId'] as String? ?? '';
        final currentSessionId = data['sessionId'] as String? ?? '';
        if (sender != currentUser &&
            image.isNotEmpty &&
            stickerSessionId == currentSessionId) {
          _showReceivedSticker(image, sound);
        }
      }
    }

    // 5. Gang Music
    final musicTrackId = data['gangMusicTrackId'] as String?;
    final musicIsPlaying = data['gangMusicIsPlaying'] as bool? ?? false;

    if (musicTrackId != null && musicIsPlaying) {
      if (_gangMusicTrackId != musicTrackId || !_gangMusicIsPlaying) {
        _gangMusicTrackId = musicTrackId;
        _gangMusicIsPlaying = true;
        _syncGangMusic(musicTrackId);
      }
    } else if (!musicIsPlaying && _gangMusicIsPlaying) {
      _gangMusicIsPlaying = false;
      _gangMusicTrackId = null;
      MusicService.instance.stop();
    }
  }

  // ================= HANDLE SESSION FAILED =================
  void _handleSessionFailed(String failedBy) {
    if (!mounted) return;
    _timer?.cancel();
    _isCompleted = false;
    MusicService.instance.stop();
    _updateFocusingStatus(false);

    setState(() {
      isRunning = false;
      isFailed = true;
      remainingSeconds = totalSeconds;
    });

    // Getar & suara HANYA jika yang gagal BUKAN diri sendiri
    if (failedBy != currentUser) {
      Vibration.hasVibrator().then((has) {
        if (has == true) {
          Vibration.vibrate(pattern: [1000, 500, 1000, 500, 1000]);
        }
      });
      _sfxPlayer.stop().then((_) {
        _sfxPlayer.setReleaseMode(ReleaseMode.loop);
        _sfxPlayer.play(AssetSource('sounds/alarm.mp3'));
      });
    }
  }

  void _stopAlarmAndVibration() {
    _sfxPlayer.stop();
    Vibration.cancel();
  }

  void _showGangDeletedDialog() {
    if (!mounted) return;
    _stopAlarmAndVibration();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Gang Selesai 🎉'),
        content: const Text('Gang ini telah selesai dan dibubarkan.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('Kembali'),
          )
        ],
      ),
    );
  }

  // ================= MUSIK GANG =================
  Future<void> _syncGangMusic(String trackId) async {
    final idx = MusicService.instance.playlist.indexWhere((t) => t.id == trackId);
    if (idx < 0) return;
    if (MusicService.instance.currentIndex == idx && MusicService.instance.isPlaying) return;
    await MusicService.instance.selectTrack(idx, forcePlay: true);
  }

  void _showReceivedSticker(String imagePath, String soundFile) {
    if (mounted) setState(() => activeStickerImage = imagePath);
    _stickerController.forward(from: 0);
    if (soundFile.isNotEmpty) {
      _sfxPlayer.stop().then((_) {
        _sfxPlayer.setReleaseMode(ReleaseMode.release);
        _sfxPlayer.play(AssetSource('sounds/$soundFile'));
      });
    }
  }

  Future<void> _sendSticker(String imagePath, String soundFile) async {
    if (isFailed) return;
    setState(() => activeStickerImage = imagePath);
    _stickerController.forward(from: 0);

    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.setReleaseMode(ReleaseMode.release);
      await _sfxPlayer.play(AssetSource('sounds/$soundFile'));
    } catch (e) {
      debugPrint("Gagal memutar suara SFX: $e");
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .get();
      final sessionId = doc.data()?['sessionId'] ?? '';

      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'lastSticker': {
          'image': imagePath,
          'sound': soundFile,
          'sender': currentUser,
          'sessionId': sessionId,
        },
        'stickerTrigger': FieldValue.increment(1),
      });
    } catch (e) {
      debugPrint("Gagal kirim sticker: $e");
    }
  }

  void _onMusicChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadUser() async {
    currentUser = await StorageService.getCurrentUserName();
    final xp = await StorageService.loadXp();
    if (mounted) {
      setState(() {
        userXp = xp;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _freezeTicker?.cancel();
    _appPausedTimer?.cancel();
    _screenLockSub?.cancel();
    _stickerController.dispose();
    _sfxPlayer.stop();
    _sfxPlayer.dispose();
    MusicService.instance.removeListener(_onMusicChanged);
    _gangSubscription?.cancel();
    _updateFocusingStatus(false);
    super.dispose();
  }

  Future<void> _updateFocusingStatus(bool isFocusing) async {
    if (currentUser.isEmpty || currentUser == 'User') return;
    try {
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'memberStatus.$currentUser.isFocusing': isFocusing,
      });
    } catch (e) {
      debugPrint("Gagal update status fokus: $e");
    }
  }

  // ================= LIFECYCLE (DIPERBAIKI: GETAR + ALARM KERAS SAAT KELUAR APP) =================
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.paused) {
      if (!isRunning || _isCompleted || isFailed) return;

      _appPausedTimer?.cancel();
      // Grace period 2 detik: jika layar locked (sleep) → timer tetap jalan
      // Jika tidak resume dalam 2 detik → dianggap keluar aplikasi
      _appPausedTimer = Timer(const Duration(seconds: 2), () async {
        if (!mounted) return;
        // Jika layar locked, berarti HP sleep — jangan batalkan sesi
        if (_isScreenLocked) return;
        // Jika sudah resume, jangan batalkan
        if (!_isHandlingExit) {
          _isHandlingExit = true;

          // ================= GETAR KERAS + ALARM SAAT KELUAR APP =================
          // Getar panjang berulang (5x getar kuat)
          Vibration.hasVibrator().then((has) {
            if (has == true) {
              Vibration.vibrate(
                pattern: [2000, 1000, 2000, 1000, 2000, 1000, 2000, 1000, 2000],
                intensities: [255, 0, 255, 0, 255, 0, 255, 0, 255],
                repeat: 0,
              );
            }
          });

          // Alarm keras berulang (loop)
          try {
            await _sfxPlayer.stop();
            await _sfxPlayer.setVolume(1.0); // Volume maksimal
            await _sfxPlayer.setReleaseMode(ReleaseMode.loop);
            await _sfxPlayer.play(AssetSource('sounds/alarm.mp3'));
          } catch (e) {
            debugPrint("Gagal memutar alarm keluar app: $e");
          }
          // ========================================================================

          // Tandai sesi gagal di Firestore
          await _markSessionFailed();

          // Jangan langsung stop alarm — biarkan berdering sampai user kembali
          // Alarm akan berhenti saat resume (lihat state resumed)
        }
      });
    } else if (state == AppLifecycleState.resumed) {
      _appPausedTimer?.cancel();
      _isHandlingExit = false;
      _stopAlarmAndVibration();
      _syncFromFirestore();
    }
  }

  Future<void> _markSessionFailed() async {
    try {
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'sessionStatus': 'failed',
        'sessionFailedBy': currentUser,
        'sessionFailedAt': FieldValue.serverTimestamp(),
        'timerEndTime': null,
        'timerPaused': false,
        'freezeEndTime': null,
        'gangMusicIsPlaying': false,
        'gangMusicTrackId': null,
      });
    } catch (e) {
      debugPrint("Gagal menandai sesi gagal: $e");
    }
  }

  Future<void> _syncFromFirestore() async {
    if (_isCompleted) return;
    try {
      final doc = await FirebaseFirestore.instance.collection('gangs').doc(widget.gangId).get();
      final data = doc.data();
      if (data == null) return;
      final status = data['sessionStatus'] as String? ?? 'idle';
      if (status == 'failed') {
        _hasShownFailedDialog = true;
        _sessionFailedBy = data['sessionFailedBy'] ?? 'Anggota lain';
        _handleSessionFailed(_sessionFailedBy!);
        return;
      }
      final endTimestamp = data['timerEndTime'] as Timestamp?;
      if (endTimestamp != null) {
        final endTime = endTimestamp.toDate();
        _endTime = endTime;
        final diff = endTime.difference(DateTime.now()).inSeconds;
        if (diff <= 0) {
          _timer?.cancel();
          _isCompleted = true;
          _completeGangSession();
        } else {
          setState(() => remainingSeconds = diff);
          if (!isRunning) _startTicker();
        }
      }
    } catch (e) {
      debugPrint("Sync from firestore error: $e");
    }
  }

  // ================= TOGGLE TIMER =================
  Future<void> _toggleTimer() async {
    if (isFailed) {
      // RESET: hentikan getar & suara DULU (tanpa delay)
      _stopAlarmAndVibration();

      final newSessionId = DateTime.now().millisecondsSinceEpoch.toString();
      final endTime = DateTime.now().add(Duration(seconds: totalSeconds));
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'sessionStatus': 'running',
        'sessionFailedBy': null,
        'sessionFailedAt': null,
        'timerEndTime': Timestamp.fromDate(endTime),
        'timerPaused': false,
        'timerRemainingSeconds': totalSeconds,
        'freezeEndTime': null,
        'stickerTrigger': 0,
        'lastSticker': null,
        'sessionId': newSessionId,
      });

      if (!mounted) return;
      setState(() {
        isFailed = false;
        isRunning = true;
        isFrozen = false;
        remainingSeconds = totalSeconds;
        _endTime = endTime;
        _lastStickerTrigger = 0;
        _hasShownFailedDialog = false;
        _sessionFailedBy = null;
      });
      _updateFocusingStatus(true);
      _startTicker();
      return;
    }

    if (isRunning) {
      _timer?.cancel();
      _endTime = null;
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'timerEndTime': null,
        'timerPaused': true,
        'timerRemainingSeconds': remainingSeconds,
      });
      if (mounted) {
        setState(() {
          isRunning = false;
          isFrozen = false;
          freezeRemainingSeconds = 0;
        });
      }
      _updateFocusingStatus(false);
    } else {
      final endTime = DateTime.now().add(Duration(seconds: remainingSeconds));
      _endTime = endTime;
      final newSessionId = DateTime.now().millisecondsSinceEpoch.toString();
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'sessionStatus': 'running',
        'timerEndTime': Timestamp.fromDate(endTime),
        'timerPaused': false,
        'timerRemainingSeconds': remainingSeconds,
        'sessionId': newSessionId,
        'stickerTrigger': 0,
        'lastSticker': null,
      });
      if (mounted) setState(() => isRunning = true);
      _updateFocusingStatus(true);
      _startTicker();
    }
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (isFrozen || isFailed) return;
      if (!isRunning || _isCompleted) {
        timer.cancel();
        return;
      }
      if (_endTime != null) {
        final diff = _endTime!.difference(DateTime.now()).inSeconds;
        if (diff <= 0) {
          timer.cancel();
          remainingSeconds = 0;
          if (mounted) setState(() {});
          _isCompleted = true;
          _completeGangSession();
        } else {
          if (remainingSeconds != diff) {
            if (mounted) setState(() => remainingSeconds = diff);
          }
        }
      } else {
        if (remainingSeconds > 0) {
          if (mounted) setState(() => remainingSeconds--);
        } else {
          timer.cancel();
        }
      }
    });
  }

  // ================= FREEZE =================
  Future<void> _toggleFreeze() async {
    if (!isRunning || isFailed) return;
    if (!isFrozen) {
      bool success = await _payXp(costFreeze, 'Freeze Time (20s)');
      if (success) {
        final freezeEnd = DateTime.now().add(const Duration(seconds: 20));
        await FirebaseFirestore.instance
            .collection('gangs')
            .doc(widget.gangId)
            .update({'freezeEndTime': Timestamp.fromDate(freezeEnd)});
        setState(() {
          isFrozen = true;
          _freezeEndTime = freezeEnd;
        });
        _startFreezeTicker();
      }
    } else {
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({'freezeEndTime': null});
      _stopFreezeTicker();
      if (mounted) setState(() => isFrozen = false);
    }
  }

  void _startFreezeTicker() {
    _freezeTicker?.cancel();
    _freezeTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_freezeEndTime == null) {
        timer.cancel();
        return;
      }
      final remaining = _freezeEndTime!.difference(DateTime.now()).inSeconds;
      if (remaining > 0) {
        if (mounted) setState(() => freezeRemainingSeconds = remaining);
      } else {
        timer.cancel();
        if (mounted) {
          setState(() => isFrozen = false);
          freezeRemainingSeconds = 0;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Waktu Freeze habis! Timer kembali berjalan.'),
              backgroundColor: Colors.blue,
            ),
          );
        }
      }
    });
  }

  void _stopFreezeTicker() {
    _freezeTicker?.cancel();
    freezeRemainingSeconds = 0;
    _freezeEndTime = null;
  }

  Future<void> _addTime() async {
    if (!isRunning || isFailed) return;
    bool success = await _payXp(costAddTime, 'Tambah Waktu (+5 Menit)');
    if (success) {
      final newRemaining = remainingSeconds + (5 * 60);
      final newEndTime = DateTime.now().add(Duration(seconds: newRemaining));
      _endTime = newEndTime;
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'timerEndTime': Timestamp.fromDate(newEndTime),
        'timerRemainingSeconds': newRemaining,
      });
      setState(() {
        remainingSeconds = newRemaining;
        totalSeconds += 5 * 60;
      });
    }
  }

  // ================= MUSIK GANG UI =================
  Future<void> _openGangMusic() async {
    if (isFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sesi sedang gagal. Ulangi sesi dulu untuk memutar musik.')),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              height: MediaQuery.of(context).size.height * 0.7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                      child: Container(
                          width: 45,
                          height: 5,
                          decoration: BoxDecoration(
                              color: AppTheme.txtGrey.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(10)))),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Musik Gang',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.txt)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10)),
                        child: Text('$costGangMusic XP / Lagu',
                            style: TextStyle(
                                color: Colors.orange.shade800,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      )
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Musik akan didengar oleh semua anggota Gang.',
                      style: TextStyle(color: AppTheme.txtGrey, fontSize: 13)),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.builder(
                      itemCount: MusicService.instance.playlist.length,
                      itemBuilder: (context, index) {
                        final track = MusicService.instance.playlist[index];
                        final isCurrent =
                            MusicService.instance.currentIndex == index;
                        final isOwned = MusicService.instance.isTrackOwned(track.title);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            width: 45,
                            height: 45,
                            decoration: BoxDecoration(
                                color: track.color.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10)),
                            child: Icon(track.icon, color: track.color),
                          ),
                          title: Text(track.title,
                              style: TextStyle(
                                  color: isCurrent
                                      ? AppTheme.primary
                                      : AppTheme.txt,
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.normal)),
                          subtitle: Text(track.artist,
                              style: TextStyle(
                                  color: AppTheme.txtGrey, fontSize: 12)),
                          trailing: isCurrent
                              ? Icon(Icons.graphic_eq, color: AppTheme.primary)
                              : (!isOwned
                              ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.lock, color: Colors.grey, size: 16),
                                const SizedBox(width: 4),
                                Text('${track.price} XP', style: TextStyle(fontSize: 10, color: Colors.grey))
                              ]
                          )
                              : Text('Putar',
                              style: TextStyle(
                                  color: AppTheme.primary,
                                  fontWeight: FontWeight.bold))),
                          onTap: () async {
                            if (!isOwned) {
                              bool bought = await MusicService.instance.purchaseTrack(index);
                              if (!bought) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Gagal membeli lagu. XP tidak cukup.'), backgroundColor: Colors.red)
                                  );
                                }
                                return;
                              }
                              _loadUser();
                              setModalState(() {});
                              setState(() {});
                            }
                            await FirebaseFirestore.instance
                                .collection('gangs')
                                .doc(widget.gangId)
                                .update({
                              'gangMusicTrackId': track.id,
                              'gangMusicIsPlaying': true,
                              'gangMusicStartedAt': FieldValue.serverTimestamp(),
                            });
                            await MusicService.instance.selectTrack(index, forcePlay: true);
                            setModalState(() {});
                            setState(() {});
                          },
                        );
                      },
                    ),
                  ),
                  if (_gangMusicIsPlaying)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          await FirebaseFirestore.instance
                              .collection('gangs')
                              .doc(widget.gangId)
                              .update({
                            'gangMusicIsPlaying': false,
                            'gangMusicTrackId': null,
                          });
                          MusicService.instance.stop();
                          setModalState(() {});
                          setState(() {});
                        },
                        icon: const Icon(Icons.stop),
                        label: const Text('Hentikan Musik Gang'),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ================= COMPLETE SESSION =================
  Future<void> _completeGangSession() async {
    if (!mounted) return;
    setState(() {
      isRunning = false;
      remainingSeconds = 0;
    });
    MusicService.instance.stop();
    _updateFocusingStatus(false);

    try {
      await FirebaseFirestore.instance
          .collection('gangs')
          .doc(widget.gangId)
          .update({
        'sessionStatus': 'completed',
        'timerEndTime': null,
        'timerPaused': false,
        'freezeEndTime': null,
        'gangMusicIsPlaying': false,
        'gangMusicTrackId': null,
      });
    } catch (e) {}

    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(pattern: [1000, 500, 1000, 500, 1000]);
    }

    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.setReleaseMode(ReleaseMode.loop);
      await _sfxPlayer.play(AssetSource('sounds/alarm.mp3'));
    } catch (e) {
      debugPrint("Gagal memutar alarm gang: $e");
    }

    int currentXp = await StorageService.loadXp();
    await StorageService.saveXp(currentXp + rewardXp);

    if (widget.isOneTime) {
      try {
        await FirebaseFirestore.instance
            .collection('gangs')
            .doc(widget.gangId)
            .delete();
      } catch (e) {
        debugPrint('Gagal menghapus gang one-time: $e');
      }
    } else {
      try {
        await FirebaseFirestore.instance
            .collection('gangs')
            .doc(widget.gangId)
            .update({'completed': FieldValue.increment(1)});
        final doc = await FirebaseFirestore.instance
            .collection('gangs')
            .doc(widget.gangId)
            .get();
        final data = doc.data();
        if (data != null) {
          final completed = (data['completed'] as num?)?.toInt() ?? 0;
          final target = (data['target'] as num?)?.toInt() ?? 10;
          if (completed >= target && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('🎉 Target Gang tercapai!'),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      } catch (e) {
        debugPrint('Gagal update progres gang: $e');
      }
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(widget.isOneTime ? 'Gang Selesai & Bubar! 🎉' : 'Gang Focus Selesai! 🎉'),
        content: Text(
            'Luar biasa! Tim ${widget.gangName} berhasil menyelesaikan sesi fokus.\n\n+$rewardXp XP untukmu.'
                '${widget.isOneTime ? '\n\nGang ini telah selesai dan dibubarkan.' : ''}'),
        actions: [
          TextButton(
            onPressed: () {
              _stopAlarmAndVibration();
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('Kembali'),
          )
        ],
      ),
    );
  }

  Future<bool> _payXp(int amount, String featureName) async {
    if (userXp < amount) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('XP tidak cukup! Butuh $amount XP untuk $featureName.'),
            backgroundColor: Colors.red),
      );
      return false;
    }
    final success = await StorageService.deductXp(amount);
    if (success) {
      _loadUser();
      MusicService.instance.userXp = await StorageService.loadXp();
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('-$amount XP. $featureName berhasil digunakan!'),
            backgroundColor: AppTheme.darkTeal),
      );
    }
    return success;
  }

  String _formatTime(int seconds) {
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    if (seconds >= 3600) {
      return '$h:$m:$s';
    }
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        title: Text('Gang Timer: ${widget.gangName}'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Keluar dari Timer?'),
                content: const Text(
                    'Jika Anda keluar, sesi akan dibatalkan untuk SEMUA anggota gang. Anda yakin?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Iya', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            );
            if (confirm != true) return;

            // Bergetar & suara saat keluar timer manual
            Vibration.hasVibrator().then((has) {
              if (has == true) {
                Vibration.vibrate(pattern: [500, 200, 500]);
              }
            });

            await _markSessionFailed();
            _stopAlarmAndVibration();

            if (!mounted) return;
            Navigator.pop(context);
          },
        ),
        actions: [
          IconButton(
            icon: Icon(
                MusicService.instance.isPlaying ? Icons.music_note : Icons.music_off,
                color: MusicService.instance.isPlaying ? AppTheme.primary : AppTheme.txt),
            onPressed: _openGangMusic,
            tooltip: 'Putar Musik Gang',
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 20),
                  const SizedBox(width: 4),
                  Text('$userXp XP',
                      style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.txt)),
                ],
              ),
            ),
          )
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              children: [
                SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: Column(
                        children: [
                          const SizedBox(height: 30),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                                color: AppTheme.accent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20)),
                            child: Text(
                                'Sesi Gang (${widget.durationMinutes} Menit) • +$rewardXp XP',
                                style: TextStyle(
                                    color: Colors.orange.shade800,
                                    fontWeight: FontWeight.bold)),
                          ),
                          const Spacer(),
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 280,
                                height: 280,
                                child: CircularProgressIndicator(
                                  value: isFailed ? 1.0 : (totalSeconds > 0 ? remainingSeconds / totalSeconds : 0),
                                  strokeWidth: 12,
                                  backgroundColor: AppTheme.border,
                                  color: isFailed
                                      ? Colors.red
                                      : (isFrozen ? Colors.blue : AppTheme.primary),
                                ),
                              ),
                              Column(
                                children: [
                                  SizedBox(
                                    width: 200,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        isFailed ? _formatTime(totalSeconds) : _formatTime(remainingSeconds),
                                        style: TextStyle(
                                            fontSize: 60,
                                            fontWeight: FontWeight.bold,
                                            color: isFailed ? Colors.red : AppTheme.txt),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isFailed
                                          ? Colors.red.withValues(alpha: 0.1)
                                          : (isFrozen
                                          ? Colors.blue.withValues(alpha: 0.1)
                                          : (isRunning
                                          ? AppTheme.primary.withValues(alpha: 0.1)
                                          : AppTheme.card)),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      isFailed
                                          ? 'GAGAL'
                                          : (isFrozen
                                          ? 'FROZEN ❄️ ($freezeRemainingSeconds s)'
                                          : (isRunning ? 'FOCUSING...' : 'SIAP')),
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 2,
                                          fontSize: 12,
                                          color: isFailed
                                              ? Colors.red
                                              : (isFrozen ? Colors.blue : AppTheme.primary)),
                                    ),
                                  ),
                                ],
                              )
                            ],
                          ),
                          const Spacer(),
                          if (isFailed)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Column(
                                children: [
                                  Text(
                                      _sessionFailedBy != null && _sessionFailedBy != currentUser
                                          ? '$_sessionFailedBy keluar dari aplikasi! Sesi dibatalkan.'
                                          : 'Sesi dibatalkan!',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.red,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 16),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 56,
                                    child: ElevatedButton(
                                      onPressed: _toggleTimer,
                                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                      child: const Text('ULANGI SESI'),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _buildActionButton(
                                  icon: Icons.ac_unit,
                                  label: isFrozen ? 'Unfreeze' : 'Freeze\n(20s)',
                                  color: isFrozen ? Colors.blue : AppTheme.card,
                                  iconColor: isFrozen ? Colors.white : Colors.blue,
                                  onTap: _toggleFreeze,
                                ),
                                const SizedBox(width: 24),
                                GestureDetector(
                                  onTap: _toggleTimer,
                                  child: Container(
                                    width: 80,
                                    height: 80,
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                            color: AppTheme.primary.withValues(alpha: 0.4),
                                            blurRadius: 15)
                                      ],
                                    ),
                                    child: Icon(
                                        isRunning ? Icons.pause : Icons.play_arrow,
                                        size: 40,
                                        color: Colors.white),
                                  ),
                                ),
                                const SizedBox(width: 24),
                                _buildActionButton(
                                  icon: Icons.add_alarm,
                                  label: '+5 Min\n($costAddTime XP)',
                                  color: AppTheme.card,
                                  iconColor: AppTheme.primary,
                                  onTap: _addTime,
                                ),
                              ],
                            ),
                          if (MusicService.instance.isPlaying ||
                              MusicService.instance.currentPosition > Duration.zero)
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  Icon(MusicService.instance.current.icon,
                                      color: AppTheme.primary, size: 28),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(MusicService.instance.current.title,
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.txt),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                        Text('Didengar oleh semua anggota',
                                            style: TextStyle(
                                                fontSize: 10, color: AppTheme.txtGrey)),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () async {
                                      await MusicService.instance.togglePlay(forcePlay: true);
                                      setState(() {});
                                    },
                                    icon: Icon(
                                        MusicService.instance.isPlaying
                                            ? Icons.pause_circle_filled
                                            : Icons.play_circle_fill,
                                        color: AppTheme.primary,
                                        size: 32),
                                  )
                                ],
                              ),
                            ),
                          const SizedBox(height: 10),
                          if (!isFailed)
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              color: AppTheme.card,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: stickerList.map((sticker) {
                                  return GestureDetector(
                                    onTap: () => _sendSticker(
                                        sticker['image']!, sticker['sound']!),
                                    child: Container(
                                      width: 55,
                                      height: 55,
                                      decoration: BoxDecoration(
                                          color: AppTheme.bg,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: AppTheme.border, width: 1.5)),
                                      child: ClipOval(
                                        child: Image.asset(
                                          sticker['image']!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (context, error, stackTrace) {
                                            return const Center(
                                                child: Icon(Icons.broken_image,
                                                    size: 24, color: Colors.grey));
                                          },
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
                if (activeStickerImage.isNotEmpty)
                  Positioned(
                    bottom: 80,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _stickerController,
                        builder: (context, child) {
                          final value = _stickerController.value;
                          double scale = 1.0;
                          if (value < 0.2) {
                            scale = Curves.easeOutBack.transform(value / 0.2);
                          }
                          double translateY = -120 * value;
                          double opacity = 1.0;
                          if (value > 0.7) {
                            opacity = 1.0 - ((value - 0.7) / 0.3);
                          }
                          return Transform.translate(
                            offset: Offset(0, translateY),
                            child: Transform.scale(
                              scale: scale,
                              child: Opacity(
                                opacity: opacity.clamp(0.0, 1.0),
                                child: Center(
                                  child: Image.asset(
                                    activeStickerImage,
                                    width: 150,
                                    height: 150,
                                    fit: BoxFit.contain,
                                    errorBuilder: (context, error, stackTrace) {
                                      return const Icon(Icons.image_not_supported,
                                          size: 100, color: Colors.grey);
                                    },
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.border, width: 1.5)),
            child: Icon(icon, color: iconColor, size: 28),
          ),
          const SizedBox(height: 8),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.txtGrey)),
        ],
      ),
    );
  }
}