import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int selectedPeriodIndex = 0; // 0: All-Time, 1: Monthly, 2: Weekly
  List<Map<String, dynamic>> usersList = [];
  bool loading = true;
  String currentUserEmail = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadLeaderboardData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadLeaderboardData() async {
    setState(() => loading = true);
    try {
      currentUserEmail = await StorageService.getCurrentUserEmail();
      final allStats = await StorageService.getAllUserStatsFromFirestore();
      if (!mounted) return;
      setState(() {
        usersList = allStats;
        loading = false;
      });
    } catch (e) {
      debugPrint("Error loading leaderboard: $e");
      if (mounted) setState(() => loading = false);
    }
  }

  bool _isThisWeek(String dateStr) {
    if (dateStr.isEmpty) return false;
    try {
      final parts = dateStr.split('-').map(int.parse).toList();
      if (parts.length < 3) return false;
      final date = DateTime(parts[0], parts[1], parts[2]);
      final now = DateTime.now();
      final difference = now.difference(date).inDays;
      return difference >= 0 && difference <= 7;
    } catch (_) {
      return false;
    }
  }

  bool _isThisMonth(String dateStr) {
    if (dateStr.isEmpty) return false;
    try {
      final parts = dateStr.split('-').map(int.parse).toList();
      if (parts.length < 3) return false;
      final now = DateTime.now();
      return parts[0] == now.year && parts[1] == now.month;
    } catch (_) {
      return false;
    }
  }

  int _calculateMetric(Map<String, dynamic> user, bool isXpTab) {
    if (isXpTab) {
      // XP metric is usually all-time or proportional
      int xp = (user['xp'] as num?)?.toInt() ?? 0;
      if (selectedPeriodIndex == 1) {
        // Approximate monthly XP from history
        final history = user['history'] as Map<String, dynamic>? ?? {};
        int monthPomodoros = 0;
        history.forEach((date, count) {
          if (_isThisMonth(date)) monthPomodoros += (count as num).toInt();
        });
        return monthPomodoros * 25; // 25 XP per pomodoro approx
      } else if (selectedPeriodIndex == 2) {
        // Weekly XP
        final history = user['history'] as Map<String, dynamic>? ?? {};
        int weekPomodoros = 0;
        history.forEach((date, count) {
          if (_isThisWeek(date)) weekPomodoros += (count as num).toInt();
        });
        return weekPomodoros * 25;
      }
      return xp;
    } else {
      // Focus Duration / Pomodoro Count metric
      final history = user['history'] as Map<String, dynamic>? ?? {};
      if (selectedPeriodIndex == 0) {
        return (user['totalPomodoro'] as num?)?.toInt() ?? 0;
      } else if (selectedPeriodIndex == 1) {
        int count = 0;
        history.forEach((date, val) {
          if (_isThisMonth(date)) count += (val as num).toInt();
        });
        return count;
      } else {
        int count = 0;
        history.forEach((date, val) {
          if (_isThisWeek(date)) count += (val as num).toInt();
        });
        return count;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        title: Text('Leaderboard Komunitas', style: TextStyle(color: AppTheme.txt, fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.bg,
        elevation: 0,
        iconTheme: IconThemeData(color: AppTheme.txt),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.txtGrey,
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(text: 'Akumulasi XP ⭐'),
            Tab(text: 'Top Focus ⏱️'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Period Filter Chips
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildPeriodChip(0, 'Semua Waktu'),
                const SizedBox(width: 8),
                _buildPeriodChip(1, 'Bulanan'),
                const SizedBox(width: 8),
                _buildPeriodChip(2, 'Mingguan'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildLeaderboardList(true), // XP Tab
                _buildLeaderboardList(false), // Focus Tab
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodChip(int index, String label) {
    final isSelected = selectedPeriodIndex == index;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) setState(() => selectedPeriodIndex = index);
      },
      selectedColor: AppTheme.primary,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppTheme.txt,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      backgroundColor: AppTheme.card,
    );
  }

  Widget _buildLeaderboardList(bool isXpTab) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    // Sort users by calculated metric descending
    final sortedUsers = List<Map<String, dynamic>>.from(usersList);
    sortedUsers.sort((a, b) {
      final metricA = _calculateMetric(a, isXpTab);
      final metricB = _calculateMetric(b, isXpTab);
      return metricB.compareTo(metricA);
    });

    if (sortedUsers.isEmpty) {
      return Center(
        child: Text('Belum ada data leaderboard.', style: TextStyle(color: AppTheme.txtGrey)),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadLeaderboardData,
      color: AppTheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: sortedUsers.length,
        itemBuilder: (context, index) {
          final user = sortedUsers[index];
          final name = user['name'] ?? 'User';
          final email = (user['email'] ?? '').toString().toLowerCase();
          final isMe = email == currentUserEmail.toLowerCase();
          final metricValue = _calculateMetric(user, isXpTab);
          final streak = (user['streak'] as num?)?.toInt() ?? 0;

          Widget? rankBadge;
          if (index == 0) {
            rankBadge = const Text('👑', style: TextStyle(fontSize: 22));
          } else if (index == 1) {
            rankBadge = const Text('🥈', style: TextStyle(fontSize: 20));
          } else if (index == 2) {
            rankBadge = const Text('🥉', style: TextStyle(fontSize: 20));
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isMe ? AppTheme.primary.withValues(alpha: 0.1) : AppTheme.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isMe ? AppTheme.primary : AppTheme.border,
                width: isMe ? 2 : 1.5,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 36,
                  child: Center(
                    child: rankBadge ??
                        Text(
                          '#${index + 1}',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.txtGrey),
                        ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.lightTeal,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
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
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.txt),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('You', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.local_fire_department, color: Colors.orange, size: 14),
                          const SizedBox(width: 4),
                          Text('$streak hari streak', style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      isXpTab ? '$metricValue XP' : '$metricValue Sesi',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.primary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isXpTab ? 'Akumulasi' : '${metricValue * 25} Menit',
                      style: TextStyle(fontSize: 11, color: AppTheme.txtGrey),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
