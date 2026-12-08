import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_lock_detector/screen_lock_detector.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/music_model.dart';
import 'storage_service.dart';

class MusicService extends ChangeNotifier with WidgetsBindingObserver {
  static final MusicService instance = MusicService._internal();
  MusicService._internal();

  final AudioPlayer _player = AudioPlayer(
    audioLoadConfiguration: const AudioLoadConfiguration(
      darwinLoadControl: DarwinLoadControl(
        automaticallyWaitsToMinimizeStalling: false,
      ),
    ),
  );

  List<MusicTrack> playlist = [];
  List<String> ownedTracks = [];
  int currentIndex = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration totalDuration = Duration.zero;
  int userXp = 0;

  bool _isInitialized = false;
  bool _isPrepared = false;
  String? _preparedPath;
  bool _isPreparing = false;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;

  // ================= SCREEN LOCK DETECTION =================
  StreamSubscription<ScreenStatus>? _screenLockSub;
  bool _isScreenLocked = false;
  Timer? _appPausedTimer;
  bool _isHandlingExit = false;
  bool _isAppInForeground = true;

  final Map<String, AudioSource> _sourceCache = {};

  MusicTrack get current => playlist.isNotEmpty && currentIndex < playlist.length
      ? playlist[currentIndex]
      : _emptyTrack;

  static final MusicTrack _emptyTrack = MusicTrack(
    id: '',
    title: 'Belum ada lagu',
    artist: 'Admin belum menambahkan lagu',
    duration: '0:00',
    durationSeconds: 0,
    icon: Icons.music_off,
    color: const Color(0xFF9E9E9E),
    filePath: '',
    price: 0,
  );

  bool get hasPlaylist => playlist.isNotEmpty;

  void init() {
    if (_isInitialized) return;
    _isInitialized = true;

    WidgetsBinding.instance.addObserver(this);

    _initScreenLockDetector();
    _setupAudioListeners();
    _loadSaved();
  }

  // ================= SCREEN LOCK DETECTOR =================
  void _initScreenLockDetector() {
    ScreenLockDetector.checkScreenStatus().then((status) {
      _isScreenLocked = (status == ScreenStatus.locked);
    });
    _screenLockSub = ScreenLockDetector.statusStream.listen((status) {
      _isScreenLocked = (status == ScreenStatus.locked);
      debugPrint("Screen lock status: $_isScreenLocked");
    });
  }

  // ================= LIFECYCLE =================
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.paused) {
      _isAppInForeground = false;

      if (!isPlaying) return;

      _appPausedTimer?.cancel();
      _appPausedTimer = Timer(const Duration(seconds: 2), () async {
        if (!_isAppInForeground) {
          if (_isScreenLocked) {
            debugPrint("HP sleep: musik tetap berputar.");
            return;
          }
          if (!_isHandlingExit) {
            _isHandlingExit = true;
            debugPrint("User keluar aplikasi: pause musik.");
            await _player.pause();
            isPlaying = false;
            notifyListeners();
          }
        }
      });
    } else if (state == AppLifecycleState.resumed) {
      _isAppInForeground = true;
      _appPausedTimer?.cancel();
      _isHandlingExit = false;
    }
  }

  // ================= URL FORMAT =================
  String formatUrl(String rawUrl) {
    String cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) return cleanUrl;

    if (cleanUrl.contains('drive.google.com')) {
      if (cleanUrl.contains('/d/')) {
        final idMatch = RegExp(r'/d/([a-zA-Z0-9_-]+)').firstMatch(cleanUrl);
        if (idMatch != null) {
          return 'https://drive.google.com/uc?export=download&id=${idMatch.group(1)}';
        }
      } else if (cleanUrl.contains('id=')) {
        final idMatch =
        RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(cleanUrl);
        if (idMatch != null) {
          return 'https://drive.google.com/uc?export=download&id=${idMatch.group(1)}';
        }
      }
    }

    if (cleanUrl.contains('dropbox.com')) {
      if (cleanUrl.contains('dl=0')) {
        return cleanUrl.replaceAll('dl=0', 'raw=1');
      } else if (!cleanUrl.contains('raw=1') &&
          !cleanUrl.contains('dl=1')) {
        if (cleanUrl.contains('?')) {
          return '$cleanUrl&raw=1';
        } else {
          return '$cleanUrl?raw=1';
        }
      }
    }

    if (!cleanUrl.startsWith('http://') &&
        !cleanUrl.startsWith('https://') &&
        !cleanUrl.startsWith('music/') &&
        !cleanUrl.startsWith('assets/')) {
      if (cleanUrl.contains('.')) {
        return 'https://$cleanUrl';
      }
    }
    return cleanUrl;
  }

  // ================= LISTENERS =================
  void _setupAudioListeners() {
    _stateSub = _player.playerStateStream.listen((state) {
      isPlaying = state.playing &&
          state.processingState != ProcessingState.completed;
      if (state.processingState == ProcessingState.completed) {
        isPlaying = false;
        notifyListeners();
        next();
      } else {
        notifyListeners();
      }
    });

    _posSub = _player.positionStream.listen((pos) {
      currentPosition = pos;
      notifyListeners();
    });

    _durSub = _player.durationStream.listen((dur) {
      if (dur != null) {
        totalDuration = dur;
        if (dur.inSeconds > 0 &&
            playlist.isNotEmpty &&
            currentIndex < playlist.length) {
          final track = playlist[currentIndex];
          final mins = dur.inMinutes;
          final secs = dur.inSeconds % 60;
          final formatted = '$mins:${secs.toString().padLeft(2, '0')}';

          if (track.durationSeconds != dur.inSeconds) {
            playlist[currentIndex] = MusicTrack(
              id: track.id,
              title: track.title,
              artist: track.artist,
              duration: formatted,
              durationSeconds: dur.inSeconds,
              icon: track.icon,
              color: track.color,
              filePath: track.filePath,
              price: track.price,
            );
          }
        }
        notifyListeners();
      }
    });
  }

  // ================= CACHE DIRECTORY =================
  Future<Directory> _getCacheDir() async {
    final dir = await getApplicationSupportDirectory();
    final audioDir = Directory('${dir.path}/audio_cache');
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }
    return audioDir;
  }

  // ================= BUILD AUDIO SOURCE =================
  Future<AudioSource> _buildSource(String path, String trackId) async {
    if (_sourceCache.containsKey(path)) {
      return _sourceCache[path]!;
    }

    AudioSource source;

    if (path.startsWith('http://') || path.startsWith('https://')) {
      final cacheDir = await _getCacheDir();
      final fileName =
          'track_${trackId.isNotEmpty ? trackId : path.hashCode}.mp3';
      final file = File('${cacheDir.path}/$fileName');

      source = LockCachingAudioSource(
        Uri.parse(path),
        cacheFile: file,
        tag: trackId,
      );
    } else {
      source = AudioSource.asset(path);
    }

    _sourceCache[path] = source;
    return source;
  }

  // ================= LOAD PLAYLIST =================
  Future<void> reloadPlaylist() async {
    List<MusicTrack> firestoreTracks = [];
    try {
      final snapshot =
      await FirebaseFirestore.instance.collection('music_tracks').get();
      firestoreTracks = snapshot.docs.map((doc) {
        return MusicTrack.fromFirestore(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      debugPrint("Error loading music tracks from Firestore: $e");
    }

    final customTracks = await StorageService.loadCustomMusicTracks();
    playlist = [...firestoreTracks, ...customTracks];
    _sourceCache.clear();
    if (currentIndex >= playlist.length) {
      currentIndex = 0;
    }
    notifyListeners();
  }

  Future<void> _loadSaved() async {
    userXp = await StorageService.loadXp();
    ownedTracks = await StorageService.loadOwnedMusic();

    List<MusicTrack> firestoreTracks = [];
    try {
      final snapshot =
      await FirebaseFirestore.instance.collection('music_tracks').get();
      firestoreTracks = snapshot.docs.map((doc) {
        return MusicTrack.fromFirestore(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      debugPrint("Error loading music tracks from Firestore: $e");
    }

    final customTracks = await StorageService.loadCustomMusicTracks();
    playlist = [...firestoreTracks, ...customTracks];

    if (playlist.isEmpty) {
      debugPrint("Playlist kosong: admin belum menambahkan lagu.");
      notifyListeners();
      return;
    }

    final saved = await StorageService.loadSelectedMusic();
    final idx = playlist.indexWhere(
            (t) => t.title.toLowerCase() == saved.toLowerCase());
    if (idx >= 0) {
      currentIndex = idx;
    }
    notifyListeners();

    _prepareSource(currentIndex);
  }

  // ================= PRELOAD =================
  Future<void> _prepareSource(int index) async {
    if (index < 0 || index >= playlist.length) return;
    if (_isPreparing) return;

    try {
      final track = playlist[index];
      final path = formatUrl(track.filePath);

      if (_preparedPath == path && _isPrepared) {
        totalDuration = Duration(seconds: track.durationSeconds);
        notifyListeners();
        return;
      }

      _isPreparing = true;

      final source = await _buildSource(path, track.id);
      await _player.setAudioSource(source);

      _preparedPath = path;
      _isPrepared = true;
      currentPosition = Duration.zero;
      notifyListeners();
    } catch (e) {
      _isPrepared = false;
      _preparedPath = null;
      debugPrint("Preload error: $e");
    } finally {
      _isPreparing = false;
    }
  }

  Future<void> preloadCurrent() async {
    if (_isPrepared || playlist.isEmpty) return;
    await _prepareSource(currentIndex);
  }

  // ================= OWNERSHIP =================
  bool isTrackOwned(String title) {
    if (title.isEmpty) return false;
    final track = playlist.firstWhere(
          (t) => t.title.toLowerCase() == title.toLowerCase(),
      orElse: () => MusicTrack(
          title: '',
          artist: '',
          duration: '',
          durationSeconds: 0,
          icon: Icons.music_note,
          color: Colors.teal,
          filePath: '',
          price: 0),
    );
    if (track.price <= 0) return true;
    return ownedTracks.any((t) => t.toLowerCase() == title.toLowerCase());
  }

  Future<bool> purchaseTrack(int index) async {
    if (index < 0 || index >= playlist.length) return false;
    final track = playlist[index];

    if (isTrackOwned(track.title)) return true;

    final currentXp = await StorageService.loadXp();
    if (track.price > 0 && currentXp < track.price) return false;

    if (track.price > 0) {
      await StorageService.deductXp(track.price);
      userXp = await StorageService.loadXp();
    }

    if (!ownedTracks.any((t) => t.toLowerCase() == track.title.toLowerCase())) {
      ownedTracks.add(track.title);
    }
    await StorageService.saveOwnedMusic(ownedTracks);
    notifyListeners();
    return true;
  }

  // ================= PLAYBACK CONTROL =================
  Future<void> playAudio({bool forcePlay = false}) async {
    if (playlist.isEmpty) {
      debugPrint("Tidak bisa play: playlist kosong.");
      return;
    }
    if (!forcePlay && current.price > 0 && !isTrackOwned(current.title)) {
      debugPrint("Track terkunci: ${current.title} (${current.price} XP)");
      return;
    }

    try {
      if (!_isPrepared) {
        await _prepareSource(currentIndex);
      }

      if (totalDuration.inSeconds > 0 && currentPosition >= totalDuration) {
        await _player.seek(Duration.zero);
      }

      _player.play();
      isPlaying = true;
      notifyListeners();
      StorageService.saveSelectedMusic(current.title);
    } catch (e) {
      isPlaying = false;
      notifyListeners();
      debugPrint("ERROR PUTAR AUDIO: $e");
    }
  }

  Future<void> togglePlay({bool forcePlay = false}) async {
    if (playlist.isEmpty) {
      debugPrint("Tidak bisa toggle: playlist kosong.");
      return;
    }
    if (!forcePlay && current.price > 0 && !isTrackOwned(current.title)) {
      debugPrint("Track terkunci, tidak bisa toggle: ${current.title}");
      return;
    }

    if (isPlaying) {
      await _player.pause();
      isPlaying = false;
      notifyListeners();
    } else {
      await playAudio(forcePlay: forcePlay);
    }
  }

  Future<void> selectTrack(int index, {bool forcePlay = false}) async {
    if (index < 0 || index >= playlist.length) return;

    if (index == currentIndex && isPlaying) {
      await togglePlay(forcePlay: forcePlay);
      return;
    }

    if (index == currentIndex && !isPlaying) {
      await playAudio(forcePlay: forcePlay);
      return;
    }

    currentIndex = index;
    _isPrepared = false;
    _preparedPath = null;
    currentPosition = Duration.zero;
    totalDuration = Duration(seconds: current.durationSeconds);
    notifyListeners();

    if (forcePlay || current.price <= 0 || isTrackOwned(current.title)) {
      await _prepareSource(index);
      await playAudio(forcePlay: forcePlay);
    }
  }

  Future<void> next() async {
    if (playlist.isEmpty) return;
    int nextIndex = (currentIndex + 1) % playlist.length;
    await selectTrack(nextIndex, forcePlay: true);
  }

  Future<void> prev() async {
    if (playlist.isEmpty) return;
    int prevIndex = (currentIndex - 1 + playlist.length) % playlist.length;
    await selectTrack(prevIndex, forcePlay: true);
  }

  void stop() {
    _player.stop();
    isPlaying = false;
    _isPrepared = false;
    _preparedPath = null;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _screenLockSub?.cancel();
    _appPausedTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}