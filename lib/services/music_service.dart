import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/music_model.dart';
import 'storage_service.dart';

class MusicService extends ChangeNotifier with WidgetsBindingObserver {
  static final MusicService instance = MusicService._internal();
  MusicService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  List<MusicTrack> playlist = List.from(defaultPlaylist);
  List<String> ownedTracks = [];
  int currentIndex = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration totalDuration = Duration.zero;
  int userXp = 0;

  bool _isInitialized = false;
  MusicTrack get current => playlist.isNotEmpty && currentIndex < playlist.length
      ? playlist[currentIndex]
      : defaultPlaylist.first;

  void init() {
    if (_isInitialized) return;
    _isInitialized = true;

    WidgetsBinding.instance.addObserver(this);

    _setupAudioContext();
    _setupAudioListeners();
    _loadSaved();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (isPlaying) {
        _audioPlayer.pause();
      }
    }
  }

  void _setupAudioContext() {
    try {
      _audioPlayer.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: true,
          audioMode: AndroidAudioMode.normal,
          stayAwake: false,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gain,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
      ));
    } catch (e) {
      debugPrint("Gagal set AudioContext: $e");
    }
  }

  String formatUrl(String rawUrl) {
    String cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) return cleanUrl;

    // Google Drive URL handling
    if (cleanUrl.contains('drive.google.com')) {
      if (cleanUrl.contains('/d/')) {
        final idMatch = RegExp(r'/d/([a-zA-Z0-9_-]+)').firstMatch(cleanUrl);
        if (idMatch != null) {
          return 'https://drive.google.com/uc?export=download&id=${idMatch.group(1)}';
        }
      } else if (cleanUrl.contains('id=')) {
        final idMatch = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(cleanUrl);
        if (idMatch != null) {
          return 'https://drive.google.com/uc?export=download&id=${idMatch.group(1)}';
        }
      }
    }

    // Dropbox URL handling
    if (cleanUrl.contains('dropbox.com')) {
      if (cleanUrl.contains('dl=0')) {
        return cleanUrl.replaceAll('dl=0', 'raw=1');
      } else if (!cleanUrl.contains('raw=1') && !cleanUrl.contains('dl=1')) {
        if (cleanUrl.contains('?')) {
          return '$cleanUrl&raw=1';
        } else {
          return '$cleanUrl?raw=1';
        }
      }
    }

    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://') && !cleanUrl.startsWith('music/')) {
      if (cleanUrl.contains('.')) {
        return 'https://$cleanUrl';
      }
    }
    return cleanUrl;
  }

  void _setupAudioListeners() {
    _audioPlayer.onPositionChanged.listen((Duration duration) {
      currentPosition = duration;
      notifyListeners();
    });

    _audioPlayer.onDurationChanged.listen((Duration duration) {
      totalDuration = duration;
      if (duration.inSeconds > 0 && playlist.isNotEmpty && currentIndex < playlist.length) {
        final track = playlist[currentIndex];
        final mins = duration.inMinutes;
        final secs = duration.inSeconds % 60;
        final formatted = '$mins:${secs.toString().padLeft(2, '0')}';

        if (track.durationSeconds != duration.inSeconds) {
          playlist[currentIndex] = MusicTrack(
            id: track.id,
            title: track.title,
            artist: track.artist,
            duration: formatted,
            durationSeconds: duration.inSeconds,
            icon: track.icon,
            color: track.color,
            filePath: track.filePath,
            price: track.price,
          );
        }
      }
      notifyListeners();
    });

    _audioPlayer.onPlayerStateChanged.listen((PlayerState state) {
      isPlaying = state == PlayerState.playing;
      notifyListeners();
    });

    _audioPlayer.onPlayerComplete.listen((event) {
      next();
    });
  }

  Future<void> reloadPlaylist() async {
    List<MusicTrack> firestoreTracks = [];
    try {
      final snapshot = await FirebaseFirestore.instance.collection('music_tracks').get();
      firestoreTracks = snapshot.docs.map((doc) {
        return MusicTrack.fromFirestore(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      debugPrint("Error loading music tracks from Firestore: $e");
    }

    final customTracks = await StorageService.loadCustomMusicTracks();
    playlist = [...defaultPlaylist, ...firestoreTracks, ...customTracks];
    notifyListeners();
  }

  Future<void> _loadSaved() async {
    userXp = await StorageService.loadXp();
    ownedTracks = await StorageService.loadOwnedMusic();

    List<MusicTrack> firestoreTracks = [];
    try {
      final snapshot = await FirebaseFirestore.instance.collection('music_tracks').get();
      firestoreTracks = snapshot.docs.map((doc) {
        return MusicTrack.fromFirestore(doc.data(), doc.id);
      }).toList();
    } catch (e) {
      debugPrint("Error loading music tracks from Firestore: $e");
    }

    final customTracks = await StorageService.loadCustomMusicTracks();
    playlist = [...defaultPlaylist, ...firestoreTracks, ...customTracks];

    final saved = await StorageService.loadSelectedMusic();
    final idx = playlist.indexWhere((t) => t.title.toLowerCase() == saved.toLowerCase());
    if (idx >= 0) {
      currentIndex = idx;
    }
    _prepareTrack(currentIndex, autoPlay: false);
  }

  bool isTrackOwned(String title) {
    if (title.isEmpty) return false;
    final track = playlist.firstWhere(
      (t) => t.title.toLowerCase() == title.toLowerCase(),
      orElse: () => MusicTrack(title: '', artist: '', duration: '', durationSeconds: 0, icon: Icons.music_note, color: Colors.teal, filePath: '', price: 0),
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

  Future<void> _prepareTrack(int index, {bool autoPlay = true}) async {
    await _audioPlayer.stop();
    if (index >= 0 && index < playlist.length) {
      currentIndex = index;
    }
    currentPosition = Duration.zero;
    totalDuration = Duration(seconds: current.durationSeconds);
    notifyListeners();

    if (autoPlay) {
      playAudio();
    }
  }

  Future<void> playAudio({bool forcePlay = false}) async {
    if (!forcePlay && current.price > 0 && !isTrackOwned(current.title)) return;

    try {
      await _audioPlayer.stop();
      String path = formatUrl(current.filePath);

      if (path.startsWith('http://') || path.startsWith('https://')) {
        await _audioPlayer.play(UrlSource(path));
      } else {
        await _audioPlayer.play(AssetSource(path));
      }
      StorageService.saveSelectedMusic(current.title);
    } catch (e) {
      isPlaying = false;
      notifyListeners();
      debugPrint("ERROR PUTAR AUDIO: $e");
    }
  }

  void togglePlay({bool forcePlay = false}) {
    if (!forcePlay && current.price > 0 && !isTrackOwned(current.title)) return;

    if (isPlaying) {
      _audioPlayer.pause();
    } else {
      if (currentPosition == Duration.zero) {
        playAudio(forcePlay: forcePlay);
      } else {
        _audioPlayer.resume();
      }
    }
  }

  void next() {
    int nextIndex = (currentIndex + 1) % playlist.length;
    _prepareTrack(nextIndex);
  }

  void prev() {
    int prevIndex = (currentIndex - 1 + playlist.length) % playlist.length;
    _prepareTrack(prevIndex);
  }

  void selectTrack(int index, {bool forcePlay = false}) {
    _prepareTrack(index, autoPlay: forcePlay);
    if (!forcePlay) {
      if (current.price > 0 && !isTrackOwned(current.title)) {
        _audioPlayer.pause();
      } else {
        playAudio();
      }
    }
  }

  void stop() {
    _audioPlayer.stop();
    isPlaying = false;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _audioPlayer.dispose();
    super.dispose();
  }
}