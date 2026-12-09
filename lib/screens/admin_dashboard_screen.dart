import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/music_service.dart';
import '../services/ai_service.dart';
import '../models/music_model.dart';
import 'login_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool isLoading = true;

  List<Map<String, dynamic>> usersList = [];
  List<MusicTrack> customTracks = [];
  int totalPomodoros = 0;
  String currentApiKey = '';
  bool isAiTesting = false;
  String aiTestResult = '';

  String userSearchQuery = '';
  String userFilterStatus = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadAdminData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAdminData() async {
    setState(() => isLoading = true);
    try {
      await MusicService.instance.reloadPlaylist();
      final users = await StorageService.getAllUserStatsFromFirestore();
      final tracks = await StorageService.loadCustomMusicTracks();
      final pomodoroCount = await StorageService.loadTotalPomodoro();
      final key = await StorageService.loadApiKey();

      if (!mounted) return;
      setState(() {
        usersList = users;
        customTracks = tracks;
        totalPomodoros = pomodoroCount;
        currentApiKey = key;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Gagal memuat data admin: $e'),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _logoutAdmin() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Portal Admin?'),
        content: const Text('Apakah Anda ingin keluar dari akun Super Admin?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await StorageService.logout();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
              (route) => false);
    }
  }

  Future<void> _toggleBlockUser(
      String email, String name, bool isCurrentlyBlocked) async {
    final action = isCurrentlyBlocked ? 'membuka blokir' : 'MEMBLOKIR';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isCurrentlyBlocked ? 'Buka Blokir Pengguna?' : 'Blokir Pengguna?'),
        content: Text(
            'Apakah Anda yakin ingin $action pengguna "$name" ($email)?\n\n${isCurrentlyBlocked ? 'Pengguna akan dapat login kembali.' : 'Pengguna yang diblokir tidak akan bisa login ke aplikasi.'}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: isCurrentlyBlocked ? Colors.teal : Colors.orange),
            child: Text(isCurrentlyBlocked ? 'Buka Blokir' : 'Blokir',
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    if (isCurrentlyBlocked) {
      await StorageService.unblockUser(email);
    } else {
      await StorageService.blockUser(email);
    }

    await _loadAdminData();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isCurrentlyBlocked
            ? 'Pengguna $name berhasil dibuka blokirnya.'
            : 'Pengguna $name berhasil DIBLOKIR 🚫.'),
        backgroundColor: isCurrentlyBlocked ? Colors.teal : Colors.orange,
      ),
    );
  }

  Future<void> _deleteUser(String email, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus & Blacklist Akun?'),
        content: Text(
            'Apakah Anda yakin ingin menghapus pengguna "$name" ($email)?\n\n⚠️ Pengguna ini TIDAK AKAN BISA MENDAFTAR KEMBALI menggunakan email ($email) ini.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus & Blacklist',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await StorageService.deleteUserAccount(email);
      await _loadAdminData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Pengguna $name ($email) berhasil dihapus & di-blacklist dari pendaftaran ulang.'),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _showAddSongDialog() async {
    final titleCtrl = TextEditingController();
    String selectedCategory = 'Phonk';
    final categories = [
      'Phonk',
      'Instrumental',
      'Lo-Fi',
      'Nature / Alam',
      'Ambience',
      'Classical',
      'Focus / White Noise',
      'Pop / Chill',
      'Lainnya',
    ];
    final customCategoryCtrl = TextEditingController();

    final durationCtrl = TextEditingController(text: '3:00');
    final secondsCtrl = TextEditingController(text: '180');
    final pathCtrl = TextEditingController(
        text:
        'https://cdn.pixabay.com/download/audio/2022/05/27/audio_1808fbf07a.mp3');
    final xpCtrl = TextEditingController(text: '0');

    bool isDetecting = false;
    String urlCheckStatus = '';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void updateDurationFromSeconds(String val) {
              final secs = int.tryParse(val.trim());
              if (secs != null && secs > 0) {
                final mins = secs ~/ 60;
                final remSecs = secs % 60;
                durationCtrl.text = '$mins:${remSecs.toString().padLeft(2, '0')}';
              }
            }

            Future<void> testAndDetectDuration() async {
              final rawUrl = pathCtrl.text.trim();
              if (rawUrl.isEmpty) {
                setDialogState(() {
                  urlCheckStatus = '⚠️ Silakan masukkan URL link MP3 terlebih dahulu.';
                });
                return;
              }

              final cleanUrl = MusicService.instance.formatUrl(rawUrl);

              setDialogState(() {
                isDetecting = true;
                urlCheckStatus = '⏳ Menghubungkan & mendeteksi durasi audio...';
              });

              final tempPlayer = AudioPlayer();
              Duration? detectedDuration;

              try {
                StreamSubscription<Duration>? sub;
                sub = tempPlayer.onDurationChanged.listen((dur) {
                  if (dur.inSeconds > 0 && detectedDuration == null) {
                    detectedDuration = dur;
                  }
                });

                if (cleanUrl.startsWith('http://') ||
                    cleanUrl.startsWith('https://')) {
                  await tempPlayer.setSource(UrlSource(cleanUrl));
                } else {
                  await tempPlayer.setSource(AssetSource(cleanUrl));
                }

                final directDur = await tempPlayer.getDuration();
                if (directDur != null && directDur.inSeconds > 0) {
                  detectedDuration = directDur;
                }

                if (detectedDuration == null ||
                    detectedDuration == Duration.zero) {
                  int elapsed = 0;
                  while (elapsed < 3000 &&
                      (detectedDuration == null ||
                          detectedDuration == Duration.zero)) {
                    await Future.delayed(const Duration(milliseconds: 250));
                    elapsed += 250;
                  }
                }

                await sub.cancel();
                await tempPlayer.dispose();

                if (detectedDuration != null &&
                    detectedDuration!.inSeconds > 0) {
                  final totalSecs = detectedDuration!.inSeconds;
                  final mins = totalSecs ~/ 60;
                  final remSecs = totalSecs % 60;
                  final durFormatted =
                      '$mins:${remSecs.toString().padLeft(2, '0')}';

                  secondsCtrl.text = totalSecs.toString();
                  durationCtrl.text = durFormatted;

                  setDialogState(() {
                    isDetecting = false;
                    urlCheckStatus =
                    '✅ Link Audio Valid! Durasi terdeteksi: $durFormatted ($totalSecs dtk)';
                  });
                } else {
                  bool isHttpOk = false;
                  if (cleanUrl.startsWith('http://') ||
                      cleanUrl.startsWith('https://')) {
                    try {
                      final res = await http
                          .head(Uri.parse(cleanUrl))
                          .timeout(const Duration(seconds: 4));
                      if (res.statusCode >= 200 && res.statusCode < 400) {
                        isHttpOk = true;
                      }
                    } catch (_) {}
                  }

                  setDialogState(() {
                    isDetecting = false;
                    if (isHttpOk) {
                      urlCheckStatus =
                      '✅ Link Audio Aktif! Durasi diset ${durationCtrl.text} (bisa disesuaikan manual).';
                    } else {
                      urlCheckStatus =
                      '✅ Link Siap Disimpan! Durasi diset ${durationCtrl.text}.';
                    }
                  });
                }
              } catch (e) {
                try {
                  await tempPlayer.dispose();
                } catch (_) {}

                bool isHttpOk = false;
                if (cleanUrl.startsWith('http://') ||
                    cleanUrl.startsWith('https://')) {
                  try {
                    final res = await http
                        .head(Uri.parse(cleanUrl))
                        .timeout(const Duration(seconds: 4));
                    if (res.statusCode >= 200 && res.statusCode < 400) {
                      isHttpOk = true;
                    }
                  } catch (_) {}
                }

                setDialogState(() {
                  isDetecting = false;
                  if (isHttpOk) {
                    urlCheckStatus =
                    '✅ Link Audio Berhasil Diakses! Siap disimpan.';
                  } else {
                    urlCheckStatus =
                    'ℹ️ Link disiapkan. (Tips: Google Drive / Dropbox perlukan izin "Siapa saja yang memiliki link").';
                  }
                });
              }
            }

            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.library_music, color: Colors.teal),
                  SizedBox(width: 8),
                  Text('Tambah Lagu Baru'),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Judul Lagu',
                        hintText: 'Contoh: Phonk Focus / Drift Night',
                        prefixIcon: Icon(Icons.music_note),
                      ),
                    ),
                    const SizedBox(height: 12),

                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Kategori / Genre',
                        prefixIcon: Icon(Icons.category),
                      ),
                      items: categories.map((cat) {
                        return DropdownMenuItem<String>(
                          value: cat,
                          child: Text(cat),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedCategory = val;
                          });
                        }
                      },
                    ),
                    if (selectedCategory == 'Lainnya') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: customCategoryCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Kategori Kustom',
                          hintText: 'Contoh: Synthwave',
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.blue.withOpacity(0.3)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.info_outline,
                                  size: 16, color: Colors.blue),
                              SizedBox(width: 6),
                              Text('Panduan Link Lagu Streaming:',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: Colors.blue)),
                            ],
                          ),
                          SizedBox(height: 4),
                          Text(
                              '• Direct MP3: https://domain.com/musik.mp3',
                              style: TextStyle(
                                  fontSize: 10, color: Colors.black87)),
                          Text(
                              '• Google Drive: https://drive.google.com/file/d/ID/view',
                              style: TextStyle(
                                  fontSize: 10, color: Colors.black87)),
                          Text(
                              '• Dropbox: https://www.dropbox.com/s/xyz/musik.mp3?dl=0',
                              style: TextStyle(
                                  fontSize: 10, color: Colors.black87)),
                          Text(
                              '⚠️ Pastikan akses file di Google Drive diset "Siapa saja yang memiliki link".',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.orange,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: pathCtrl,
                      decoration: const InputDecoration(
                        labelText: 'URL Streaming MP3 / Path',
                        hintText: ' ',
                        prefixIcon: Icon(Icons.link),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: isDetecting ? null : testAndDetectDuration,
                        icon: isDetecting
                            ? const SizedBox(
                            width: 14,
                            height: 14,
                            child:
                            CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.search, size: 16),
                        label: const Text('Cek & Deteksi Durasi Otomatis',
                            style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primary,
                          side: BorderSide(
                              color: AppTheme.primary, width: 1.2),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    if (urlCheckStatus.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        urlCheckStatus,
                        style: TextStyle(
                          fontSize: 11,
                          color: urlCheckStatus.startsWith('✅')
                              ? Colors.green
                              : (urlCheckStatus.startsWith('❌')
                              ? Colors.red
                              : Colors.orange[800]),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: secondsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Durasi (Detik)',
                              hintText: '180',
                            ),
                            onChanged: (val) => setDialogState(
                                    () => updateDurationFromSeconds(val)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: durationCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Format Menit',
                              hintText: '3:00',
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: xpCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Harga XP (0 = Gratis)',
                        hintText: 'Contoh: 30',
                        prefixIcon: Icon(Icons.star_outline),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Batal')),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style:
                  ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                  child: const Text('Simpan Lagu'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      if (titleCtrl.text.trim().isEmpty) return;

      final finalCategory = selectedCategory == 'Lainnya' &&
          customCategoryCtrl.text.trim().isNotEmpty
          ? customCategoryCtrl.text.trim()
          : selectedCategory;

      int totalSecs = int.tryParse(secondsCtrl.text.trim()) ?? 180;
      String durStr = durationCtrl.text.trim();
      if (durStr.isEmpty) {
        final m = totalSecs ~/ 60;
        final s = totalSecs % 60;
        durStr = '$m:${s.toString().padLeft(2, '0')}';
      }

      String audioUrl = MusicService.instance.formatUrl(pathCtrl.text.trim());

      final track = MusicTrack(
        title: titleCtrl.text.trim(),
        artist: finalCategory,
        duration: durStr,
        durationSeconds: totalSecs,
        icon: Icons.music_note,
        color: AppTheme.primary,
        filePath: audioUrl,
        price: int.tryParse(xpCtrl.text.trim()) ?? 0,
      );

      try {
        await FirebaseFirestore.instance
            .collection('music_tracks')
            .add(track.toFirestore());
        await StorageService.saveCustomMusicTrack(track);
        await MusicService.instance.reloadPlaylist();
        await _loadAdminData();

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Lagu "${track.title}" ($finalCategory - $durStr) disimpan ke Firestore! 🎵'),
              backgroundColor: AppTheme.primary),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Gagal menambahkan lagu: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteSong(MusicTrack song) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Hapus Lagu?'),
          ],
        ),
        content: Text(
            'Apakah kamu yakin ingin menghapus lagu "${song.title}"?\n\n'
                'Lagu ini akan dihapus permanen dari database & tidak bisa diputar lagi oleh semua pengguna.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      if (song.id.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('music_tracks')
            .doc(song.id)
            .delete();
      } else {
        final snapshot = await FirebaseFirestore.instance
            .collection('music_tracks')
            .where('title', isEqualTo: song.title)
            .where('filePath', isEqualTo: song.filePath)
            .get();
        for (final doc in snapshot.docs) {
          await doc.reference.delete();
        }
      }

      await StorageService.deleteCustomMusicTrack(song.title);
      await MusicService.instance.reloadPlaylist();
      await _loadAdminData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Lagu "${song.title}" berhasil dihapus permanen.'),
            backgroundColor: Colors.red),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Gagal menghapus lagu: $e'),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _testGeminiAi() async {
    setState(() {
      isAiTesting = true;
      aiTestResult = '';
    });

    try {
      final rec = await AiService.getRecommendation(
        todayPomodoro: 4,
        streak: 7,
        totalXp: 999999,
      );

      if (!mounted) return;
      setState(() {
        aiTestResult =
        'SUCCESS: ${rec.title} - ${rec.description} (${rec.tag})';
        isAiTesting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        aiTestResult = 'ERROR: $e';
        isAiTesting = false;
      });
    }
  }

  Future<void> _showAddUserDialog() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => const _AddUserDialog(),
    );

    if (result == null) return;

    try {
      await StorageService.registerUser(
        name: result['name']!,
        email: result['email']!,
        password: result['password']!,
      );
      await _loadAdminData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Pengguna baru berhasil ditambahkan!'),
            backgroundColor: Colors.teal),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Gagal menambah pengguna: $e'),
            backgroundColor: Colors.red),
      );
    }
  }

  void _showUserStatsAndAiModal(
      BuildContext context, Map<String, dynamic> u) {
    final name = u['name'] as String? ?? 'User';
    final email = u['email'] as String? ?? '-';
    final totalPomo = (u['totalPomodoro'] as num?)?.toInt() ?? 0;
    final streak = (u['streak'] as num?)?.toInt() ?? 0;
    final xp = (u['xp'] as num?)?.toInt() ?? 0;
    final lastDate = u['lastDate'] as String? ?? '-';
    final historyMap = u['history'] is Map
        ? Map<String, int>.from(u['history'])
        : <String, int>{};

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        bool isEvaluating = false;
        AiPerformanceReport? report;

        return StatefulBuilder(
          builder: (context, setModalState) {
            void runAiEvaluation() async {
              setModalState(() {
                isEvaluating = true;
              });

              final avg = totalPomo > 0 ? (totalPomo / 7.0) : 0.0;
              final result = await AiService.evaluatePerformance(
                totalWeek: totalPomo,
                averageDaily: avg,
                bestDayCount: totalPomo > 0 ? totalPomo : 0,
                bestDayName: lastDate.isNotEmpty ? 'Aktif ($lastDate)' : '-',
                currentStreak: streak,
                totalXp: xp,
                weekHistory: historyMap,
                userName: name,
              );

              if (context.mounted) {
                setModalState(() {
                  report = result;
                  isEvaluating = false;
                });
              }
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 45,
                        height: 5,
                        decoration: BoxDecoration(
                            color: AppTheme.txtGrey.withOpacity(0.4),
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor:
                          AppTheme.primary.withOpacity(0.15),
                          child: Icon(Icons.person,
                              color: AppTheme.primary, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name,
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.txt)),
                              Text(email,
                                  style: TextStyle(
                                      fontSize: 12, color: AppTheme.txtGrey)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                              color: Colors.teal.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8)),
                          child: const Text('DATABASE SYNCED ✅',
                              style: TextStyle(
                                  color: Colors.teal,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    Text('Statistik Database Pengguna',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: AppTheme.txt)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                            child: _AdminStatCard(
                                title: 'Total Pomodoro',
                                value: '$totalPomo',
                                icon: Icons.timer,
                                color: Colors.teal)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _AdminStatCard(
                                title: 'Streak Harian',
                                value: '$streak Hari',
                                icon: Icons.local_fire_department,
                                color: Colors.orange)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                            child: _AdminStatCard(
                                title: 'Total XP',
                                value: '$xp XP',
                                icon: Icons.star,
                                color: Colors.amber[800]!)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _AdminStatCard(
                                title: 'Tgl Aktif',
                                value: lastDate.isEmpty ? '-' : lastDate,
                                icon: Icons.calendar_today,
                                color: Colors.blue)),
                      ],
                    ),

                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: isEvaluating ? null : runAiEvaluation,
                        icon: isEvaluating
                            ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.auto_awesome),
                        label: Text(isEvaluating
                            ? 'Menganalisis Kinerja User...'
                            : 'Jalankan Evaluasi AI ($name)'),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary),
                      ),
                    ),

                    if (report != null) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              decoration: const BoxDecoration(
                                  color: Colors.white24,
                                  shape: BoxShape.circle),
                              child: Center(
                                child: Text(report!.grade,
                                    style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white)),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      'Skor Evaluasi: ${report!.score}/100',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  Text(report!.summary,
                                      style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('💪 Kelebihan:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppTheme.txt)),
                      ...report!.strengths.map((s) => Text('• $s',
                          style:
                          TextStyle(fontSize: 12, color: AppTheme.txt))),
                      const SizedBox(height: 10),
                      Text('🎯 Area Perbaikan:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppTheme.txt)),
                      ...report!.improvements.map((imp) => Text('• $imp',
                          style:
                          TextStyle(fontSize: 12, color: AppTheme.txt))),
                      const SizedBox(height: 10),
                      Text('💡 Rekomendasi AI:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppTheme.primary)),
                      Text(report!.advice,
                          style:
                          TextStyle(fontSize: 12, color: AppTheme.txt)),
                    ],

                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Tutup'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatsMonitoringTab() {
    int totalPomoSystem = 0;
    int maxStreakSystem = 0;
    int totalXpSystem = 0;
    String topUser = '-';
    int topUserPomo = 0;

    for (final u in usersList) {
      final pomo = (u['totalPomodoro'] as num?)?.toInt() ?? 0;
      final streak = (u['streak'] as num?)?.toInt() ?? 0;
      final xp = (u['xp'] as num?)?.toInt() ?? 0;

      totalPomoSystem += pomo;
      totalXpSystem += xp;
      if (streak > maxStreakSystem) maxStreakSystem = streak;
      if (pomo > topUserPomo) {
        topUserPomo = pomo;
        topUser = u['name'] as String? ?? 'User';
      }
    }

    final avgPomoPerUser = usersList.isNotEmpty
        ? (totalPomoSystem / usersList.length).toStringAsFixed(1)
        : '0';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                          color: Colors.white24, shape: BoxShape.circle),
                      child: const Icon(Icons.bar_chart_rounded,
                          color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 12),
                    const Text('Pusat Pantauan Statistik User',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Pantau produktivitas seluruh pengguna aplikasi Fokusin secara real-time. Data statistik tersimpan aman di database Firestore dan siap dievaluasi oleh Gemini AI.',
                  style: TextStyle(
                      color: Colors.white70, fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text('Ringkasan Produktivitas Sistem',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.txt)),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _AdminStatCard(
                  title: 'Total Pomodoro App',
                  value: '$totalPomoSystem ⏳',
                  icon: Icons.timer,
                  color: Colors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AdminStatCard(
                  title: 'Rata-Rata / User',
                  value: '$avgPomoPerUser 📊',
                  icon: Icons.show_chart,
                  color: Colors.blue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _AdminStatCard(
                  title: 'Top Performer',
                  value: topUserPomo > 0 ? '$topUser ($topUserPomo)' : '-',
                  icon: Icons.emoji_events,
                  color: Colors.amber[800]!,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AdminStatCard(
                  title: 'Total XP Terkumpul',
                  value: '$totalXpSystem ⭐',
                  icon: Icons.star,
                  color: Colors.purple,
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // --- INI BAGIAN YANG DIPERBAIKI BIAR GARIS KUNING HITAMNYA HILANG ---
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded( // Ditambahin Expanded
                child: Text('Statistik Database Per User (${usersList.length})',
                    overflow: TextOverflow.ellipsis, // Ditambahin ellipsis
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.txt)),
              ),
              const SizedBox(width: 8),
              Text('Sync Firestore ✅',
                  style: TextStyle(
                      fontSize: 11,
                      color: Colors.teal,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          // -------------------------------------------------------------------

          const SizedBox(height: 12),

          if (usersList.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                  child: Text(
                      'Belum ada data statistik pengguna di database.',
                      style: TextStyle(color: AppTheme.txtGrey))),
            )
          else
            ...usersList.map((u) {
              final name = u['name'] as String? ?? 'User';
              final email = u['email'] as String? ?? '-';
              final totalPomo = (u['totalPomodoro'] as num?)?.toInt() ?? 0;
              final streak = (u['streak'] as num?)?.toInt() ?? 0;
              final xp = (u['xp'] as num?)?.toInt() ?? 0;
              final lastDate = u['lastDate'] as String? ?? '-';

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.border, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor:
                          AppTheme.primary.withOpacity(0.15),
                          child: Icon(Icons.person,
                              color: AppTheme.primary, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name,
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: AppTheme.txt)),
                              Text(email,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.txtGrey)),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _showUserStatsAndAiModal(context, u),
                          icon: const Icon(Icons.auto_awesome, size: 14),
                          label: const Text('Evaluasi AI',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            minimumSize: Size.zero,
                            tapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.bg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              Text('$totalPomo',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primary)),
                              const SizedBox(height: 2),
                              Text('Total Pomo',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.txtGrey)),
                            ],
                          ),
                          Container(
                              width: 1, height: 24, color: AppTheme.border),
                          Column(
                            children: [
                              Text('$streak Hari',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange)),
                              const SizedBox(height: 2),
                              Text('Streak',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.txtGrey)),
                            ],
                          ),
                          Container(
                              width: 1, height: 24, color: AppTheme.border),
                          Column(
                            children: [
                              Text('$xp',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.amber[800])),
                              const SizedBox(height: 2),
                              Text('Total XP',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.txtGrey)),
                            ],
                          ),
                          Container(
                              width: 1, height: 24, color: AppTheme.border),
                          Column(
                            children: [
                              Text(lastDate.isEmpty ? '-' : lastDate,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.txt)),
                              const SizedBox(height: 2),
                              Text('Terakhir Aktif',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.txtGrey)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.admin_panel_settings, color: Colors.amber, size: 28),
            SizedBox(width: 8),
            Text('Portal Admin Fokusin',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        backgroundColor: AppTheme.bg,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAdminData,
            tooltip: 'Perbarui Data',
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: _logoutAdmin,
            tooltip: 'Logout Admin',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.txtGrey,
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard_rounded), text: 'Home Admin'),
            Tab(icon: Icon(Icons.bar_chart_rounded), text: 'Pantau Statistik'),
            Tab(icon: Icon(Icons.people_alt_rounded), text: 'Kelola User'),
            Tab(icon: Icon(Icons.library_music_rounded), text: 'Tambah Lagu'),
            Tab(icon: Icon(Icons.auto_awesome), text: 'AI & Sistem'),
          ],
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          Container(
            width: double.infinity,
            padding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.15),
              border: Border(
                  bottom: BorderSide(
                      color: Colors.amber.withOpacity(0.4), width: 1.5)),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user, color: Colors.amber, size: 24),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('AKUN SUPER ADMIN AKTIF 👑',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.amber)),
                      Text(
                          'Akses Penuh Pantauan Aplikasi • Bebas Biaya XP (♾️ XP)',
                          style: TextStyle(
                              fontSize: 11, color: Colors.black87)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildHomeAdminTab(),
                _buildStatsMonitoringTab(),
                _buildUsersTab(),
                _buildSongsTab(),
                _buildAiSystemTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeAdminTab() {
    final blockedCount =
        usersList.where((u) => u['isBlocked'] == true).length;
    final allPlaylistCount = MusicService.instance.playlist.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                          color: Colors.white24, shape: BoxShape.circle),
                      child: const Icon(Icons.shield,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    const Text('Monitoring Pusat',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(12)),
                      child: const Text('SERVER ONLINE',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Dashboard Pantauan Admin',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text(
                    'Pantau aktivitas pengguna, status blokir, lagu soundscape, dan performa AI secara langsung.',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Text('Pantauan Sistem',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.txt)),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _AdminStatCard(
                  title: 'Total Pengguna',
                  value: '${usersList.length}',
                  icon: Icons.people,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AdminStatCard(
                  title: 'Pengguna Diblokir',
                  value: '$blockedCount',
                  icon: Icons.block,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _AdminStatCard(
                  title: 'Total Pomodoro',
                  value: '$totalPomodoros',
                  icon: Icons.timer,
                  color: Colors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AdminStatCard(
                  title: 'Track Soundscape',
                  value: '$allPlaylistCount',
                  icon: Icons.music_note,
                  color: Colors.purple,
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Pengguna Terbaru',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.txt)),
              TextButton(
                onPressed: () => _tabController.animateTo(1),
                child: const Text('Lihat Semua'),
              ),
            ],
          ),
          const SizedBox(height: 8),

          ...usersList.take(3).map((u) {
            final name = u['name'] as String? ?? 'User';
            final email = u['email'] as String? ?? '-';
            final isBlocked = u['isBlocked'] as bool? ?? false;
            final role = u['role'] as String? ?? 'user';
            final isAdmin =
                role == 'admin' || email.toLowerCase().contains('admin');

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isBlocked ? Colors.red.withOpacity(0.05) : AppTheme.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: isBlocked
                        ? Colors.red.withOpacity(0.5)
                        : AppTheme.border,
                    width: 1.5),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: isBlocked
                        ? Colors.red.withOpacity(0.2)
                        : (isAdmin
                        ? Colors.amber.withOpacity(0.2)
                        : AppTheme.primary.withOpacity(0.15)),
                    child: Icon(
                        isBlocked
                            ? Icons.block
                            : (isAdmin
                            ? Icons.admin_panel_settings
                            : Icons.person),
                        size: 20,
                        color: isBlocked
                            ? Colors.red
                            : (isAdmin ? Colors.amber[800] : AppTheme.primary)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color:
                                isBlocked ? Colors.red : AppTheme.txt)),
                        Text(email,
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.txtGrey)),
                      ],
                    ),
                  ),
                  if (!isAdmin)
                    TextButton(
                      onPressed: () => _toggleBlockUser(email, name, isBlocked),
                      child: Text(isBlocked ? 'Buka' : 'Blokir',
                          style: TextStyle(
                              fontSize: 12,
                              color: isBlocked ? Colors.green : Colors.orange)),
                    ),
                ],
              ),
            );
          }),

          const SizedBox(height: 24),
          Text('Aksi Cepat Admin',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.txt)),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _tabController.animateTo(2),
                  icon: const Icon(Icons.music_note, size: 18),
                  label: const Text('Kelola & Tambah Lagu'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      minimumSize: const Size(0, 48)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showAddUserDialog,
                  icon: const Icon(Icons.person_add, size: 18),
                  label: const Text('Tambah User'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUsersTab() {
    try {
      final filteredUsers = usersList.where((u) {
        final name = u['name']?.toString().toLowerCase() ?? '';
        final email = u['email']?.toString().toLowerCase() ?? '';
        final isBlocked = u['isBlocked'] == true;

        if (userFilterStatus == 'active' && isBlocked) return false;
        if (userFilterStatus == 'blocked' && !isBlocked) return false;

        if (userSearchQuery.isNotEmpty) {
          final query = userSearchQuery.toLowerCase().trim();
          return name.contains(query) || email.contains(query);
        }
        return true;
      }).toList();

      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Kelola Pengguna (${usersList.length})',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.txt)),
                ElevatedButton.icon(
                  onPressed: _showAddUserDialog,
                  icon: const Icon(Icons.person_add, size: 18),
                  label: const Text('User Baru'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (val) => setState(() => userSearchQuery = val),
              decoration: InputDecoration(
                hintText: 'Cari nama atau email pengguna...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: userSearchQuery.isNotEmpty
                    ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(() => userSearchQuery = ''),
                )
                    : null,
                filled: true,
                fillColor: AppTheme.card,
                contentPadding:
                const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppTheme.border)),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('Semua (${usersList.length})'),
                    selected: userFilterStatus == 'all',
                    onSelected: (_) => setState(() => userFilterStatus = 'all'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(
                        'Aktif (${usersList.where((u) => u['isBlocked'] != true).length})'),
                    selected: userFilterStatus == 'active',
                    selectedColor: Colors.teal.withOpacity(0.2),
                    onSelected: (_) =>
                        setState(() => userFilterStatus = 'active'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(
                        'Diblokir (${usersList.where((u) => u['isBlocked'] == true).length})'),
                    selected: userFilterStatus == 'blocked',
                    selectedColor: Colors.red.withOpacity(0.2),
                    onSelected: (_) =>
                        setState(() => userFilterStatus = 'blocked'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (filteredUsers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.person_off_outlined,
                          size: 48, color: AppTheme.txtGrey),
                      const SizedBox(height: 12),
                      Text('Tidak ada pengguna yang sesuai.',
                          style: TextStyle(
                              color: AppTheme.txtGrey, fontSize: 14)),
                    ],
                  ),
                ),
              )
            else
              ...filteredUsers.map((u) {
                final name = u['name']?.toString() ?? 'User';
                final email = u['email']?.toString() ?? '-';
                final role = u['role']?.toString() ?? 'user';
                final isBlocked = u['isBlocked'] == true;
                final isAdmin =
                    role == 'admin' || email.toLowerCase().contains('admin');
                final totalPomo = (u['totalPomodoro'] is num)
                    ? (u['totalPomodoro'] as num).toInt()
                    : (int.tryParse(u['totalPomodoro']?.toString() ?? '') ?? 0);
                final streak = (u['streak'] is num)
                    ? (u['streak'] as num).toInt()
                    : (int.tryParse(u['streak']?.toString() ?? '') ?? 0);
                final xp = (u['xp'] is num)
                    ? (u['xp'] as num).toInt()
                    : (int.tryParse(u['xp']?.toString() ?? '') ?? 0);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isBlocked
                        ? Colors.red.withOpacity(0.05)
                        : AppTheme.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isBlocked
                          ? Colors.red.withOpacity(0.6)
                          : (isAdmin
                          ? Colors.amber.withOpacity(0.6)
                          : AppTheme.border),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: isBlocked
                                ? Colors.red.withOpacity(0.2)
                                : (isAdmin
                                ? Colors.amber.withOpacity(0.2)
                                : AppTheme.primary.withOpacity(0.15)),
                            child: Icon(
                              isBlocked
                                  ? Icons.block
                                  : (isAdmin
                                  ? Icons.admin_panel_settings
                                  : Icons.person),
                              color: isBlocked
                                  ? Colors.red
                                  : (isAdmin
                                  ? Colors.amber[800]
                                  : AppTheme.primary),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: isBlocked
                                                ? Colors.red
                                                : AppTheme.txt),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (isAdmin)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                            color: Colors.amber[800],
                                            borderRadius:
                                            BorderRadius.circular(6)),
                                        child: const Text('ADMIN',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold)),
                                      )
                                    else if (isBlocked)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                            color: Colors.red,
                                            borderRadius:
                                            BorderRadius.circular(6)),
                                        child: const Text('DIBLOKIR 🚫',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold)),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(email,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: AppTheme.txtGrey)),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.analytics_outlined,
                                color: Colors.teal),
                            onPressed: () => _showUserStatsAndAiModal(context, u),
                            tooltip: 'Statistik & Evaluasi AI User',
                          ),
                          if (!isAdmin) ...[
                            TextButton(
                              onPressed: () =>
                                  _toggleBlockUser(email, name, isBlocked),
                              child: Text(isBlocked ? 'Buka' : 'Blokir',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: isBlocked
                                          ? Colors.green
                                          : Colors.orange)),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.red, size: 20),
                              onPressed: () => _deleteUser(email, name),
                              tooltip: 'Hapus User',
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.bg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.timer_outlined,
                                    size: 14, color: Colors.teal),
                                const SizedBox(width: 4),
                                Text('$totalPomo Pomo',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                            Row(
                              children: [
                                const Icon(Icons.local_fire_department,
                                    size: 14, color: Colors.orange),
                                const SizedBox(width: 4),
                                Text('$streak Hari',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                            Row(
                              children: [
                                Icon(Icons.star,
                                    size: 14, color: Colors.amber[800]),
                                const SizedBox(width: 4),
                                Text('$xp XP',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      );
    } catch (e, stack) {
      debugPrint("Error in _buildUsersTab: $e\n$stack");
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 12),
              Text('Gagal memuat daftar pengguna: $e',
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildSongsTab() {
    return ListenableBuilder(
      listenable: MusicService.instance,
      builder: (context, _) {
        final allPlaylist = MusicService.instance.playlist;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.library_music_rounded,
                            color: Colors.white, size: 28),
                        SizedBox(width: 12),
                        Text(
                          'Manajemen & Tambah Lagu',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Kelola semua lagu di aplikasi. Kamu bisa menambahkan lagu baru via link MP3 URL / File Path, menentukan harga XP, menguji putar lagu, dan menghapus lagu kustom.\n\n'
                          'ℹ️ Semua lagu di sini berasal dari database Firestore yang kamu tambahkan.',
                      style: TextStyle(
                          color: Colors.white70, fontSize: 12, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: _showAddSongDialog,
                        icon: const Icon(Icons.add, size: 20),
                        label: const Text('TAMBAH LAGU BARU (URL / PATH)',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.primary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Pustaka Lagu (${allPlaylist.length})',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.txt)),
                  Text('${allPlaylist.where((s) => s.price > 0).length} Berbayar',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.txtGrey)),
                ],
              ),
              const SizedBox(height: 16),

              if (allPlaylist.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.music_off_outlined,
                            size: 48, color: AppTheme.txtGrey),
                        const SizedBox(height: 12),
                        Text('Belum ada lagu di database.',
                            style: TextStyle(
                                color: AppTheme.txtGrey, fontSize: 14)),
                        const SizedBox(height: 4),
                        Text('Tambahkan lagu baru via tombol di atas.',
                            style: TextStyle(
                                color: AppTheme.txtGrey, fontSize: 12)),
                      ],
                    ),
                  ),
                )
              else
                ...allPlaylist.asMap().entries.map((entry) {
                  final index = entry.key;
                  final song = entry.value;
                  final isCurrentPlaying = MusicService.instance.isPlaying &&
                      MusicService.instance.currentIndex == index;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isCurrentPlaying
                            ? AppTheme.primary
                            : AppTheme.primary.withOpacity(0.5),
                        width: isCurrentPlaying ? 2 : 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            isCurrentPlaying
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_fill,
                            color: AppTheme.primary,
                            size: 34,
                          ),
                          onPressed: () {
                            if (isCurrentPlaying) {
                              MusicService.instance.togglePlay(forcePlay: true);
                            } else {
                              MusicService.instance
                                  .selectTrack(index, forcePlay: true);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      'Uji Coba Putar: "${song.title}" 🎵'),
                                  backgroundColor: AppTheme.primary,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          tooltip: isCurrentPlaying
                              ? 'Jeda Lagu'
                              : 'Uji Coba Putar Lagu',
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      song.title,
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: AppTheme.txt),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'ADMIN ADDED',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${song.artist} • ${song.duration} • ${song.price == 0 ? "Gratis" : "${song.price} XP"}',
                                style: TextStyle(
                                    fontSize: 12, color: AppTheme.txtGrey),
                              ),
                              if (song.filePath.startsWith('http')) ...[
                                const SizedBox(height: 2),
                                Text(
                                  song.filePath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10, color: Colors.blue),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.red),
                          onPressed: () => _deleteSong(song),
                          tooltip: 'Hapus Lagu dari Database',
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAiSystemTab() {
    final isSuccess = aiTestResult.startsWith('SUCCESS');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Diagnosis & Integrasi Gemini AI',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.txt)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome,
                        color: AppTheme.primary, size: 24),
                    const SizedBox(width: 12),
                    Text('Gemini API Integration',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.txt)),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  currentApiKey.isNotEmpty
                      ? 'API Key tersimpan aktif.'
                      : 'API Key tidak diset (Menggunakan Smart Heuristic Engine).',
                  style: TextStyle(fontSize: 13, color: AppTheme.txtGrey),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isAiTesting ? null : _testGeminiAi,
                    icon: isAiTesting
                        ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.bolt),
                    label: Text(isAiTesting
                        ? 'Menguji AI...'
                        : 'Uji Respon AI Gemini Sekarang'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary),
                  ),
                ),
                if (aiTestResult.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSuccess
                          ? Colors.green.withOpacity(0.1)
                          : Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      aiTestResult,
                      style: TextStyle(
                          fontSize: 12,
                          color: isSuccess
                              ? Colors.green[800]
                              : Colors.red[800]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddUserDialog extends StatefulWidget {
  const _AddUserDialog();

  @override
  State<_AddUserDialog> createState() => _AddUserDialogState();
}

class _AddUserDialogState extends State<_AddUserDialog> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text.trim();
    if (name.isEmpty || email.isEmpty || pass.isEmpty) return;
    Navigator.pop(
        context, {'name': name, 'email': email, 'password': pass});
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Pengguna Baru'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Lengkap')),
            const SizedBox(height: 10),
            TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 10),
            TextField(
                controller: _passCtrl,
                decoration: const InputDecoration(labelText: 'Password'),
                obscureText: true),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal')),
        ElevatedButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

class _AdminStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _AdminStatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 12),
          Text(value,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.txt)),
          const SizedBox(height: 4),
          Text(title,
              style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
        ],
      ),
    );
  }
}

