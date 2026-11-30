import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'storage_service.dart';

class AiPerformanceReport {
  final int score;
  final String grade;
  final String summary;
  final List<String> strengths;
  final List<String> improvements;
  final String advice;

  const AiPerformanceReport({
    required this.score,
    required this.grade,
    required this.summary,
    required this.strengths,
    required this.improvements,
    required this.advice,
  });

  factory AiPerformanceReport.fromJson(Map<String, dynamic> json) {
    return AiPerformanceReport(
      score: (json['score'] as num?)?.toInt() ?? 75,
      grade: json['grade'] as String? ?? 'B',
      summary: json['summary'] as String? ?? 'Performa fokusmu sudah cukup baik minggu ini.',
      strengths: (json['strengths'] as List?)?.map((e) => e.toString()).toList() ?? ['Konsistensi sesi fokus.'],
      improvements: (json['improvements'] as List?)?.map((e) => e.toString()).toList() ?? ['Tingkatkan jumlah sesi harian.'],
      advice: json['advice'] as String? ?? 'Pertahankan ritme belajar dan jangan lupa istirahat secukupnya.',
    );
  }
}

class AiRecommendationItem {
  final int step;
  final String title;
  final String description;
  final String duration;
  final String tag;
  final String categoryIcon;

  const AiRecommendationItem({
    required this.step,
    required this.title,
    required this.description,
    required this.duration,
    required this.tag,
    this.categoryIcon = 'focus',
  });

  factory AiRecommendationItem.fromJson(Map<String, dynamic> json, int defaultStep) {
    return AiRecommendationItem(
      step: (json['step'] as num?)?.toInt() ?? defaultStep,
      title: json['title'] as String? ?? 'Tugas Fokus $defaultStep',
      description: json['description'] as String? ?? 'Selesaikan sesi fokus untuk menjaga produktivitas.',
      duration: json['duration'] as String? ?? '25 Menit',
      tag: json['tag'] as String? ?? 'Prioritas',
      categoryIcon: json['categoryIcon'] as String? ?? 'focus',
    );
  }
}

class AiService {
  static String get _defaultApiKey {
    final envKey = dotenv.env['GEMINI_API_KEY'] ?? '';
    if (envKey.trim().isNotEmpty) return envKey.trim();
    return const String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');
  }

  static Future<String> _getApiKey() async {
    final savedKey = await StorageService.loadApiKey();
    if (savedKey.trim().isNotEmpty) return savedKey.trim();
    return _defaultApiKey;
  }

  static Future<bool> hasApiKey() async {
    final key = await _getApiKey();
    return key.trim().isNotEmpty;
  }

  /// Mendapatkan 3 rekomendasi fokus cerdas dari Gemini AI berdasarkan statistik pengguna
  static Future<List<AiRecommendationItem>> get3Recommendations({
    required int todayPomodoro,
    required int streak,
    required int totalXp,
  }) async {
    final apiKey = await _getApiKey();

    if (apiKey.isEmpty) {
      return _fallback3Recommendations(todayPomodoro, streak);
    }

    try {
      final model = GenerativeModel(
        model: 'gemini-1.5-flash',
        apiKey: apiKey,
      );

      final now = DateTime.now();
      final dayNames = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
      final dayName = dayNames[now.weekday - 1];
      final dateStr = '${now.year}-${now.month}-${now.day}';

      final prompt = '''
Kamu adalah "Focus AI", asisten produktivitas cerdas untuk aplikasi Fokusin.
Data pengguna hari ini ($dayName, $dateStr):
- Sesi Pomodoro hari ini: $todayPomodoro
- Streak harian: $streak hari
- Total XP: $totalXp
- Waktu (Jam): ${now.hour}:00

Tugasmu: Buatkan TEPAT 3 REKOMENDASI TUGAS / AKTIVITAS HARIAN yang bervariasi dan memotivasi untuk hari $dayName ini (Langkah 1, Langkah 2, Langkah 3).
Variasikan aktivitas harian dengan berbagai kegiatan positif nyata seperti:
- Membaca buku / literatur (contoh: Membaca Buku 15-20 Halaman)
- Sesi Belajar / Koding / Pekerjaan Utama
- Menulis Jurnal / Merencanakan Target Harian
- Olahraga / Peregangan Fisik / Jalan Santai
- Meditasi / Rehat Mental & Hidrasi

Jawab HANYA dalam format JSON valid berikut tanpa tanda backtick markdown:
{
  "tasks": [
    {
      "step": 1,
      "title": "Membaca Buku Literasi 20 Halaman",
      "description": "Fokus membaca buku tanpa distraksi HP.",
      "duration": "25 Menit",
      "tag": "Membaca Buku",
      "categoryIcon": "book"
    },
    {
      "step": 2,
      "title": "Sesi Koding / Belajar Utama",
      "description": "Selesaikan 1 sesi fokus pada proyek utama.",
      "duration": "25 Menit",
      "tag": "Fokus Utama",
      "categoryIcon": "study"
    },
    {
      "step": 3,
      "title": "Peregangan Fisik & Hidrasi",
      "description": "Minum air putih & lakukan pemulihan badan.",
      "duration": "10 Menit Rehat",
      "tag": "Pemulihan",
      "categoryIcon": "exercise"
    }
  ]
}
''';

      final response = await model.generateContent([Content.text(prompt)]);
      final rawText = response.text?.trim() ?? '';
      final cleanJson = _cleanJsonString(rawText);

      final map = jsonDecode(cleanJson) as Map<String, dynamic>;
      final tasksRaw = map['tasks'] as List?;

      if (tasksRaw != null && tasksRaw.isNotEmpty) {
        final list = <AiRecommendationItem>[];
        for (int i = 0; i < tasksRaw.length; i++) {
          final itemMap = tasksRaw[i] as Map<String, dynamic>;
          list.add(AiRecommendationItem.fromJson(itemMap, i + 1));
        }
        return list;
      }

      return _fallback3Recommendations(todayPomodoro, streak);
    } catch (e) {
      debugPrint("AI 3 Recommendations Error: $e");
      return _fallback3Recommendations(todayPomodoro, streak);
    }
  }

  /// Mendapatkan 1 rekomendasi (kompatibel dengan versi terdahulu)
  static Future<AiRecommendationItem> getRecommendation({
    required int todayPomodoro,
    required int streak,
    required int totalXp,
  }) async {
    final list = await get3Recommendations(
      todayPomodoro: todayPomodoro,
      streak: streak,
      totalXp: totalXp,
    );
    return list.first;
  }

  /// Mengevaluasi kinerja fokus pengguna menggunakan Gemini AI
  static Future<AiPerformanceReport> evaluatePerformance({
    required int totalWeek,
    required double averageDaily,
    required int bestDayCount,
    required String bestDayName,
    required int currentStreak,
    required int totalXp,
    required Map<String, int> weekHistory,
    String userName = 'User',
  }) async {
    final apiKey = await _getApiKey();

    if (apiKey.isEmpty) {
      return _fallbackEvaluation(totalWeek, averageDaily, currentStreak, bestDayName);
    }

    try {
      final model = GenerativeModel(
        model: 'gemini-1.5-flash',
        apiKey: apiKey,
      );

      final prompt = '''
Kamu adalah Evaluator Kinerja AI untuk aplikasi produktivitas Fokusin.
Tugasmu adalah memberikan evaluasi analitis dan objektif mengenai kinerja fokus pengguna bernama "$userName" minggu ini.

Data Kinerja Minggu Ini untuk $userName:
- Nama Pengguna: $userName
- Total Sesi Pomodoro Minggu Ini: $totalWeek
- Rata-rata Sesi per Hari: ${averageDaily.toStringAsFixed(1)}
- Hari Terbaik: $bestDayName ($bestDayCount sesi)
- Streak Harian: $currentStreak hari
- Total XP Terkumpul: $totalXp
- Detail Riwayat Harian: $weekHistory

Berikan evaluasi yang hangat, personal, dan mendukung untuk $userName.
Kembalikan HANYA format JSON berikut (tanpa markdown backtick ```json):
{
  "score": 85,
  "grade": "A",
  "summary": "Ringkasan evaluasi produktivitas dalam 2 kalimat khusus untuk $userName.",
  "strengths": ["Poin kelebihan 1", "Poin kelebihan 2"],
  "improvements": ["Poin area perbaikan 1", "Poin area perbaikan 2"],
  "advice": "Rekomendasi tindakan nyata untuk $userName meningkatkan produktivitas minggu depan."
}
''';

      final response = await model.generateContent([Content.text(prompt)]);
      final rawText = response.text?.trim() ?? '';
      final cleanJson = _cleanJsonString(rawText);

      final map = jsonDecode(cleanJson) as Map<String, dynamic>;
      return AiPerformanceReport.fromJson(map);
    } catch (e) {
      debugPrint("AI Evaluation Error: $e");
      return _fallbackEvaluation(totalWeek, averageDaily, currentStreak, bestDayName);
    }
  }

  static String _cleanJsonString(String input) {
    var cleaned = input.trim();
    if (cleaned.startsWith('```json')) {
      cleaned = cleaned.substring(7);
    } else if (cleaned.startsWith('```')) {
      cleaned = cleaned.substring(3);
    }
    if (cleaned.endsWith('```')) {
      cleaned = cleaned.substring(0, cleaned.length - 3);
    }
    return cleaned.trim();
  }

  static List<AiRecommendationItem> _fallback3Recommendations(int today, int streak) {
    final now = DateTime.now();
    final weekday = now.weekday;

    switch (weekday) {
      case 1:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Membaca Buku Literasi 15 Halaman',
            description: 'Mulai awal minggu dengan membaca buku inspiratif tanpa distraksi gadget.',
            duration: '20 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Sesi Fokus Belajar / Koding',
            description: 'Tuntaskan target pekerjaan utama hari ini dengan 1 sesi Pomodoro.',
            duration: '25 Menit',
            tag: 'Fokus Utama',
            categoryIcon: 'study',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Peregangan Fisik & Hidrasi',
            description: 'Minum segelas air putih dan lakukan peregangan ringan leher & pundak.',
            duration: '10 Menit Rehat',
            tag: 'Pemulihan',
            categoryIcon: 'exercise',
          ),
        ];
      case 2:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Sesi Koding & Praktik Proyek',
            description: 'Masuki sesi fokus mendalam untuk menyelesaikan tugas coding atau proyek.',
            duration: '25 Menit',
            tag: 'Studi Utama',
            categoryIcon: 'study',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Membaca Jurnal / Artikel Berita',
            description: 'Perluas wawasan dengan membaca artikel teknis atau jurnal edukatif.',
            duration: '15 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Menulis Jurnal & Evaluasi',
            description: 'Catat progres dan poin pembelajaran penting yang kamu dapatkan.',
            duration: '10 Menit',
            tag: 'Jurnal',
            categoryIcon: 'journal',
          ),
        ];
      case 3:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Membaca Buku Pengembangan Diri',
            description: 'Luangkan waktu tenang membaca bab baru dari buku favoritmu.',
            duration: '25 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Sesi Belajar Interaktif',
            description: 'Fokus memahami materi baru dan catat rumus atau poin utamanya.',
            duration: '25 Menit',
            tag: 'Belajar',
            categoryIcon: 'study',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Meditasi & Pernapasan Dalam',
            description: 'Lakukan relaksasi pernapasan 5-10 menit untuk menyegarkan pikiran.',
            duration: '10 Menit',
            tag: 'Meditasi',
            categoryIcon: 'rest',
          ),
        ];
      case 4:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Sesi Fokus Deep Work',
            description: 'Singkirkan semua distraksi dan kerjakan tugas terberat hari ini.',
            duration: '25 Menit',
            tag: 'Prioritas Tinggi',
            categoryIcon: 'focus',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Membaca & Merangkum Poin',
            description: 'Baca 10 halaman buku pilihanmu lalu rangkum dalam 3 poin singkat.',
            duration: '15 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Olahraga Ringan & Rehat',
            description: 'Lakukan push-up/stretching atau jalan santai di luar ruangan.',
            duration: '15 Menit',
            tag: 'Olahraga',
            categoryIcon: 'exercise',
          ),
        ];
      case 5:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Membaca Buku Pengetahuan',
            description: 'Gali wawasan baru melalui buku referensi atau literatur sains/bisnis.',
            duration: '20 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Merapikan Catatan & Tugas',
            description: 'Tinjau ulang semua tugas minggu ini dan bersihkan area kerja.',
            duration: '15 Menit',
            tag: 'Organisasi',
            categoryIcon: 'journal',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Rehat Pemulihan Akhir Minggu',
            description: 'Dengarkan Soundscape menenangkan untuk mengakhiri sesi kerja.',
            duration: '15 Menit Rehat',
            tag: 'Pemulihan',
            categoryIcon: 'rest',
          ),
        ];
      case 6:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Membaca Buku Bebas / Novel',
            description: 'Nikmati membaca buku fiksi atau cerita inspiratif di akhir pekan.',
            duration: '25 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Eksplorasi Keterampilan Baru',
            description: 'Coba pelajari alat atau keterampilan baru yang kamu minati.',
            duration: '25 Menit',
            tag: 'Eksplorasi',
            categoryIcon: 'study',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Jalan Santai & Udara Segar',
            description: 'Berjalan kaki di luar ruangan untuk menjaga kebugaran tubuh.',
            duration: '15 Menit',
            tag: 'Kebugaran',
            categoryIcon: 'exercise',
          ),
        ];
      default:
        return const [
          AiRecommendationItem(
            step: 1,
            title: 'Menulis Jurnal Evaluasi Mingguan',
            description: 'Tuliskan pencapaian terbaikmu minggu ini dan pelajaran berharga.',
            duration: '15 Menit',
            tag: 'Refleksi Jurnal',
            categoryIcon: 'journal',
          ),
          AiRecommendationItem(
            step: 2,
            title: 'Membaca Buku Motivasi',
            description: 'Baca buku pengembangan diri untuk menyalakan kembali semangat esok hari.',
            duration: '20 Menit',
            tag: 'Membaca Buku',
            categoryIcon: 'book',
          ),
          AiRecommendationItem(
            step: 3,
            title: 'Meditasi & Istirahat Penuh',
            description: 'Persiapkan energi fisik dan mental untuk menyambut minggu depan.',
            duration: '15 Menit',
            tag: 'Pemulihan',
            categoryIcon: 'rest',
          ),
        ];
    }
  }

  static AiPerformanceReport _fallbackEvaluation(int totalWeek, double avg, int streak, String bestDay) {
    int score = ((totalWeek * 7) + (streak * 5)).clamp(35, 96);
    String grade = 'B';
    if (score >= 90) {
      grade = 'S';
    } else if (score >= 80) {
      grade = 'A';
    } else if (score >= 65) {
      grade = 'B';
    } else if (score >= 50) {
      grade = 'C';
    } else {
      grade = 'D';
    }

    return AiPerformanceReport(
      score: score,
      grade: grade,
      summary: totalWeek > 0
          ? 'Kamu berhasil menyelesaikan $totalWeek sesi minggu ini dengan rata-rata ${avg.toStringAsFixed(1)} sesi/hari.'
          : 'Belum ada aktivitas fokus yang signifikan tercatat minggu ini. Mari tingkatkan semangat!',
      strengths: [
        if (streak > 0) 'Mampu menjaga streak fokus selama $streak hari berturut-turut.' else 'Telah mengambil langkah untuk memulai fokus.',
        if (bestDay != '-') 'Hari terbaik produktivitasmu terjadi pada $bestDay.' else 'Siap mencapai rekor fokus baru minggu ini.',
      ],
      improvements: [
        if (avg < 3) 'Coba tingkatkan frekuensi sesi fokus harian minimal 3 sesi per hari.',
        'Atur jeda istirahat teratur untuk mencegah kelelahan mental.',
      ],
      advice: 'Tetapkan waktu fokus yang konsisten di jam yang sama setiap hari agar menjadi kebiasaan otomatis.',
    );
  }
}