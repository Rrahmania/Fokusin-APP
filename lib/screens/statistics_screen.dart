import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/ai_service.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  bool isLoading = true;
  String errorMessage = '';

  int userXp = 0;
  List<MapEntry<DateTime, int>> weekData = [];
  int totalWeek = 0;
  int bestDay = 0;
  String bestDayName = '-';
  double average = 0;
  int totalAllTime = 0;
  int currentStreak = 0;
  int totalXp = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      await StorageService.fetchAndRestoreUserStatsFromFirestore().timeout(const Duration(seconds: 5));

      userXp = await StorageService.loadXp() ?? 0;
      final rawHistory = await StorageService.loadPomodoroHistory();
      final Map<String, dynamic> history = rawHistory ?? {};

      final totalAll = await StorageService.loadTotalPomodoro() ?? 0;
      final streak = await StorageService.loadStreak() ?? 0;

      try {
        await StorageService.syncUserStatsWithFirestore();
      } catch (e) {
        debugPrint("Sync error: $e");
      }

      final now = DateTime.now();
      final monday = now.subtract(Duration(days: now.weekday - 1));
      final mondayDate = DateTime(monday.year, monday.month, monday.day);

      final week = <MapEntry<DateTime, int>>[];
      for (int i = 0; i < 7; i++) {
        final date = mondayDate.add(Duration(days: i));
        final key = '${date.year}-${date.month}-${date.day}';

        int val = 0;
        if (history.containsKey(key)) {
          val = (history[key] as num?)?.toInt() ?? 0;
        }
        week.add(MapEntry(date, val));
      }

      final totalW = week.fold<int>(0, (sum, e) => sum + e.value);

      int best = 0;
      String bestName = '-';
      for (final e in week) {
        if (e.key.isAfter(now)) continue;
        if (e.value > best) {
          best = e.value;
          bestName = _dayName(e.key.weekday);
        }
      }

      int daysElapsed = 0;
      for (final e in week) {
        if (!e.key.isAfter(now)) daysElapsed++;
      }
      final avg = daysElapsed > 0 ? totalW / daysElapsed : 0.0;

      if (!mounted) return;
      setState(() {
        weekData = week;
        totalWeek = totalW;
        bestDay = best;
        bestDayName = bestName;
        average = avg;
        totalAllTime = totalAll;
        currentStreak = streak;
        totalXp = userXp;
        isLoading = false;
      });
    } catch (e) {
      debugPrint("ERROR LOAD STATISTIK: $e");
      if (!mounted) return;
      setState(() {
        errorMessage = e.toString();
        isLoading = false;
      });
    }
  }

  String _dayName(int weekday) {
    const names = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    return names[weekday - 1];
  }

  String _dayNameFull(int weekday) {
    const names = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    return names[weekday - 1];
  }

  String _formatDate(DateTime d) => '${d.day}/${d.month}';

  String _formatDateFull(DateTime d) {
    const months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  bool _isToday(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  bool _isFuture(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return d.isAfter(today);
  }

  void _showDayDetail(DateTime date, int count) {
    final isToday = _isToday(date);
    final isFuture = _isFuture(date);

    String message;
    IconData statusIcon;
    Color statusColor;

    if (isFuture) {
      message = 'Hari ini belum terjadi. Ayo tetap semangat!';
      statusIcon = Icons.schedule_rounded;
      statusColor = AppTheme.txtGrey;
    } else if (count == 0) {
      message = isToday ? 'Belum ada Pomodoro hari ini. Yuk mulai fokus!' : 'Hari ini kamu belum sempat fokus. Tidak apa-apa, besok lebih baik!';
      statusIcon = Icons.sentiment_dissatisfied_rounded;
      statusColor = Colors.orange;
    } else if (count < 3) {
      message = 'Awal yang bagus! Coba tambah lagi besok.';
      statusIcon = Icons.thumb_up_rounded;
      statusColor = AppTheme.primary;
    } else if (count < 6) {
      message = 'Produktif banget! Pertahankan ya.';
      statusIcon = Icons.local_fire_department_rounded;
      statusColor = Colors.orange;
    } else {
      message = 'Luar biasa! Kamu mesin fokus sejati 🚀';
      statusIcon = Icons.emoji_events_rounded;
      statusColor = AppTheme.accent;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 45,
                  height: 5,
                  decoration: BoxDecoration(color: AppTheme.txtGrey.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
                    child: Icon(Icons.calendar_today_rounded, color: AppTheme.primary, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(_dayNameFull(date.weekday), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                            if (isToday) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(8)),
                                child: const Text('Hari ini', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(_formatDateFull(date), style: TextStyle(fontSize: 13, color: AppTheme.txtGrey)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: count > 0 ? AppTheme.primary : AppTheme.border, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.timer, color: Colors.white, size: 32),
                    ),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$count', style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.bold, height: 1)),
                        const SizedBox(height: 4),
                        const Text('Pomodoro selesai', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      ],
                    ),
                    const Spacer(),
                    const Text('⏳', style: TextStyle(fontSize: 32)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 1.5),
                ),
                child: Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 22),
                    const SizedBox(width: 12),
                    Expanded(child: Text(message, style: TextStyle(fontSize: 13, color: AppTheme.txt, height: 1.4))),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
              ),
            ],
          ),
        );
      },
    );
  }

  // Panggil Widget baru ini
  Future<void> _evaluateAiPerformance() async {
    final userName = await StorageService.getCurrentUserName();

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        return _AiEvaluationSheet(
          userName: userName,
          totalWeek: totalWeek,
          average: average,
          bestDay: bestDay,
          bestDayName: bestDayName,
          currentStreak: currentStreak,
          totalXp: totalXp,
          weekData: weekData,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(title: const Text('Statistik'), centerTitle: false, backgroundColor: AppTheme.bg, elevation: 0),
      body: errorMessage.isNotEmpty
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Text('Gagal memuat data:\n$errorMessage', textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
        ),
      )
          : isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(24)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.bar_chart_rounded, color: Colors.white, size: 26),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('Minggu Ini', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))),
                      ],
                    ),
                    const SizedBox(height: 20),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('$totalWeek', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.bold, height: 1)),
                    ),
                    const SizedBox(height: 4),
                    const Text('Total Pomodoro minggu ini', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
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
                        color: AppTheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.auto_awesome, color: AppTheme.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Evaluasi Kinerja AI', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          const SizedBox(height: 2),
                          Text('Analisis kinerja mingguanmu', style: TextStyle(fontSize: 11, color: AppTheme.txtGrey)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _evaluateAiPerformance,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: Size.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Evaluasi', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              Text('Grafik Harian', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 24, 8, 16),
                decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.border, width: 1.5)),
                child: SizedBox(
                  height: 160,
                  child: weekData.isEmpty
                      ? Center(child: Text('Belum ada data', style: TextStyle(color: AppTheme.txtGrey)))
                      : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: weekData.map((entry) {
                      final maxVal = weekData.map((e) => e.value).fold<int>(0, (a, b) => a > b ? a : b);
                      final ratio = maxVal == 0 ? 0.0 : entry.value / maxVal;

                      return Expanded(
                        child: _BarColumn(
                          label: _dayName(entry.key.weekday),
                          date: _formatDate(entry.key),
                          value: entry.value,
                          ratio: ratio,
                          isToday: _isToday(entry.key),
                          isFuture: _isFuture(entry.key),
                          onTap: () => _showDayDetail(entry.key, entry.value),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 32),

              Text('Ringkasan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _SummaryCard(icon: Icons.trending_up, value: average.toStringAsFixed(1), label: 'Rata-rata/hari', color: AppTheme.primary)),
                  const SizedBox(width: 12),
                  Expanded(child: _SummaryCard(icon: Icons.emoji_events, value: '$bestDay', label: 'Hari Terbaik ($bestDayName)', color: AppTheme.accent)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _SummaryCard(icon: Icons.timer, value: '$totalAllTime', label: 'Total All-time', color: Colors.blue)),
                  const SizedBox(width: 12),
                  Expanded(child: _SummaryCard(icon: Icons.local_fire_department, value: '$currentStreak', label: 'Streak Sekarang', color: Colors.redAccent)),
                ],
              ),
              const SizedBox(height: 32),

              Row(
                children: [
                  Text('Detail Harian', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                  const SizedBox(width: 8),
                  Icon(Icons.touch_app_rounded, size: 16, color: AppTheme.txtGrey),
                  const SizedBox(width: 4),
                  Text('Tap untuk detail', style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                ],
              ),
              const SizedBox(height: 16),
              ...weekData.map((entry) {
                return _DailyRow(
                  dayName: _dayName(entry.key.weekday),
                  date: _formatDate(entry.key),
                  value: entry.value,
                  isToday: _isToday(entry.key),
                  isFuture: _isFuture(entry.key),
                  onTap: () => _showDayDetail(entry.key, entry.value),
                );
              }),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// CLASS WIDGET PENDUKUNG
// ==========================================

class _BarColumn extends StatelessWidget {
  final String label;
  final String date;
  final int value;
  final double ratio;
  final bool isToday;
  final bool isFuture;
  final VoidCallback onTap;

  const _BarColumn({required this.label, required this.date, required this.value, required this.ratio, required this.isToday, required this.isFuture, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('$value', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: value > 0 ? AppTheme.primary : AppTheme.txtGrey)),
          ),
          const SizedBox(height: 6),
          Container(
            width: 16,
            height: 90,
            decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(8)),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                width: 16,
                height: (90 * ratio).clamp(4.0, 90.0),
                decoration: BoxDecoration(
                  color: isFuture ? AppTheme.txtGrey.withValues(alpha: 0.3) : (isToday ? AppTheme.primary : AppTheme.primary.withValues(alpha: 0.7)),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: isToday ? FontWeight.bold : FontWeight.w500, color: isToday ? AppTheme.primary : AppTheme.txtGrey)),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _SummaryCard({required this.icon, required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppTheme.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.txt)),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
          ),
        ],
      ),
    );
  }
}

class _DailyRow extends StatelessWidget {
  final String dayName;
  final String date;
  final int value;
  final bool isToday;
  final bool isFuture;
  final VoidCallback onTap;

  const _DailyRow({required this.dayName, required this.date, required this.value, required this.isToday, required this.isFuture, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isFuture ? 0.5 : 1.0,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isToday ? AppTheme.primary.withValues(alpha: 0.05) : AppTheme.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isToday ? AppTheme.primary.withValues(alpha: 0.5) : AppTheme.border, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: value > 0 ? AppTheme.primary.withValues(alpha: 0.15) : AppTheme.border, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.timer, size: 18, color: value > 0 ? AppTheme.primary : AppTheme.txtGrey),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(dayName, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.txt)),
                        if (isToday) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(6)),
                            child: const Text('Hari ini', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(date, style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                  ],
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('$value ⏳', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: value > 0 ? AppTheme.primary : AppTheme.txtGrey)),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.txtGrey.withValues(alpha: 0.6)),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// WIDGET BARU: BOTTOM SHEET EVALUASI AI
// (Dipisah agar tidak re-load saat discroll)
// ==========================================
class _AiEvaluationSheet extends StatefulWidget {
  final String userName;
  final int totalWeek;
  final double average;
  final int bestDay;
  final String bestDayName;
  final int currentStreak;
  final int totalXp;
  final List<MapEntry<DateTime, int>> weekData;

  const _AiEvaluationSheet({
    required this.userName,
    required this.totalWeek,
    required this.average,
    required this.bestDay,
    required this.bestDayName,
    required this.currentStreak,
    required this.totalXp,
    required this.weekData,
  });

  @override
  State<_AiEvaluationSheet> createState() => _AiEvaluationSheetState();
}

class _AiEvaluationSheetState extends State<_AiEvaluationSheet> {
  bool isEvaluating = true;
  AiPerformanceReport? report;

  @override
  void initState() {
    super.initState();
    _fetchAiReport();
  }

  Future<void> _fetchAiReport() async {
    final historyMap = <String, int>{};
    for (final e in widget.weekData) {
      historyMap['${e.key.day}/${e.key.month}'] = e.value;
    }

    final result = await AiService.evaluatePerformance(
      totalWeek: widget.totalWeek,
      averageDaily: widget.average,
      bestDayCount: widget.bestDay,
      bestDayName: widget.bestDayName,
      currentStreak: widget.currentStreak,
      totalXp: widget.totalXp,
      weekHistory: historyMap,
      userName: widget.userName,
    );

    if (mounted) {
      setState(() {
        report = result;
        isEvaluating = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
                decoration: BoxDecoration(color: AppTheme.txtGrey.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.auto_awesome, color: AppTheme.primary, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Evaluasi Kinerja AI', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                      Text('Analisis produktivitas & rekomendasi cerdas', style: TextStyle(fontSize: 13, color: AppTheme.txtGrey)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (isEvaluating)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('AI sedang menganalisis kinerjamu...', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
              )
            else if (report != null) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(20)),
                child: Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                      child: Center(
                        child: Text(report!.grade, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Skor Fokus: ${report!.score}/100', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(report!.summary, style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.3)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              Text('💪 Kelebihan Utama', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.txt)),
              const SizedBox(height: 8),
              ...report!.strengths.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle_rounded, color: Colors.green, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s, style: TextStyle(color: AppTheme.txt, fontSize: 13))),
                  ],
                ),
              )),
              const SizedBox(height: 20),

              Text('🎯 Area Perbaikan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.txt)),
              const SizedBox(height: 8),
              ...report!.improvements.map((imp) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.stars_rounded, color: Colors.orange, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(imp, style: TextStyle(color: AppTheme.txt, fontSize: 13))),
                  ],
                ),
              )),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lightbulb_rounded, color: AppTheme.primary, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Nasehat AI Mingguan', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary, fontSize: 13)),
                          const SizedBox(height: 4),
                          Text(report!.advice, style: TextStyle(color: AppTheme.txt, fontSize: 13, height: 1.4)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}