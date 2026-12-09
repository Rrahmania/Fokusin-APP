import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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

class _AdminDashboardScreenState extends State<AdminDashboardScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool isLoading = true;
  List<Map<String, dynamic>> usersList = [];
  List<MusicTrack> customTracks = [];
  int totalPomodoros = 0;
  String currentApiKey = '';
  bool isAiTesting = false;
  String aiTestResult = '';
  String userSearchQuery = '';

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _logoutAdmin() async {
    await StorageService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false);
  }

  Future<void> _toggleBlockUser(String email, String name, bool isBlocked) async {
    if (isBlocked) { await StorageService.unblockUser(email); } else { await StorageService.blockUser(email); }
    _loadAdminData();
  }

  Future<void> _deleteUser(String email) async {
    await StorageService.deleteUserAccount(email);
    _loadAdminData();
  }

  Future<void> _testGeminiAi() async {
    setState(() { isAiTesting = true; aiTestResult = ''; });
    try {
      final rec = await AiService.getRecommendation(todayPomodoro: 4, streak: 7, totalXp: 999999);
      if (!mounted) return;
      setState(() { aiTestResult = 'SUCCESS: ${rec.title}'; isAiTesting = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { aiTestResult = 'ERROR: $e'; isAiTesting = false; });
    }
  }

  void _showUserStatsAndAiModal(BuildContext context, Map<String, dynamic> u) {
    final name = u['name'] as String? ?? 'User';
    final email = u['email'] as String? ?? '-';
    final totalPomo = (u['totalPomodoro'] as num?)?.toInt() ?? 0;
    final streak = (u['streak'] as num?)?.toInt() ?? 0;
    final xp = (u['xp'] as num?)?.toInt() ?? 0;
    final lastDate = u['lastDate'] as String? ?? '-';

    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
              Text(email, style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _AdminStatCard(title: 'Pomo', value: '$totalPomo', icon: Icons.timer, color: Colors.teal),
                  _AdminStatCard(title: 'Streak', value: '$streak Hari', icon: Icons.local_fire_department, color: Colors.orange),
                  _AdminStatCard(title: 'XP', value: '$xp', icon: Icons.star, color: const Color(0xFFFFA000)),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUserStatsCard(Map<String, dynamic> u) {
    final name = u['name'] as String? ?? 'User';
    final email = u['email'] as String? ?? '-';
    final totalPomo = (u['totalPomodoro'] as num?)?.toInt() ?? 0;
    final streak = (u['streak'] as num?)?.toInt() ?? 0;
    final xp = (u['xp'] as num?)?.toInt() ?? 0;
    final lastDate = u['lastDate'] as String? ?? '-';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppTheme.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(radius: 20, backgroundColor: AppTheme.primary.withOpacity(0.15), child: Icon(Icons.person, color: AppTheme.primary, size: 22)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.txt)),
                Text(email, style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
              ])),
              ElevatedButton.icon(
                onPressed: () => _showUserStatsAndAiModal(context, u),
                icon: const Icon(Icons.auto_awesome, size: 14),
                label: const Text('Evaluasi AI', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), minimumSize: Size.zero),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppTheme.bg, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(children: [Text('$totalPomo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary)), const SizedBox(height: 2), Text('Total Pomo', style: TextStyle(fontSize: 10, color: AppTheme.txtGrey))]),
                Container(width: 1, height: 24, color: AppTheme.border),
                Column(children: [Text('$streak Hari', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)), const SizedBox(height: 2), Text('Streak', style: TextStyle(fontSize: 10, color: AppTheme.txtGrey))]),
                Container(width: 1, height: 24, color: AppTheme.border),
                Column(children: [Text('$xp', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFFFA000))), const SizedBox(height: 2), Text('Total XP', style: TextStyle(fontSize: 10, color: AppTheme.txtGrey))]),
                Container(width: 1, height: 24, color: AppTheme.border),
                Column(children: [Text(lastDate.isEmpty ? '-' : lastDate, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.txt)), const SizedBox(height: 2), Text('Terakhir Aktif', style: TextStyle(fontSize: 10, color: AppTheme.txtGrey))]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        title: const Row(children: [Icon(Icons.admin_panel_settings, color: Colors.amber, size: 28), SizedBox(width: 8), Text('Portal Admin Fokusin', style: TextStyle(fontWeight: FontWeight.bold))]),
        backgroundColor: AppTheme.bg,
        elevation: 0,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAdminData),
          IconButton(icon: const Icon(Icons.logout, color: Colors.redAccent), onPressed: _logoutAdmin),
        ],
        bottom: TabBar(
          controller: _tabController, isScrollable: true,
          labelColor: AppTheme.primary, unselectedLabelColor: AppTheme.txtGrey, indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard_rounded), text: 'Home Admin'),
            Tab(icon: Icon(Icons.bar_chart_rounded), text: 'Pantau Statistik'),
            Tab(icon: Icon(Icons.people_alt_rounded), text: 'Kelola User'),
            Tab(icon: Icon(Icons.library_music_rounded), text: 'Tambah Lagu'),
            Tab(icon: Icon(Icons.auto_awesome), text: 'AI & Sistem'),
          ],
        ),
      ),
      body: isLoading ? const Center(child: CircularProgressIndicator()) : Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(color: Colors.amber.withOpacity(0.15), border: Border(bottom: BorderSide(color: Colors.amber.withOpacity(0.4), width: 1.5))),
            child: const Row(
              children: [
                Icon(Icons.verified_user, color: Colors.amber, size: 24),
                SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('AKUN SUPER ADMIN AKTIF 👑', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber)),
                  Text('Akses Penuh Pantauan Aplikasi • Bebas Biaya XP', style: TextStyle(fontSize: 11, color: Colors.black87)),
                ])),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildStatsMonitoringTab(),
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

  Widget _buildStatsMonitoringTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _AdminStatCard(title: 'Total User', value: '${usersList.length}', icon: Icons.people, color: Colors.blue)),
              const SizedBox(width: 12),
              Expanded(child: _AdminStatCard(title: 'Total Pomodoro', value: '$totalPomodoros', icon: Icons.timer, color: Colors.teal)),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Statistik Per User', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (usersList.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('Belum ada data.', style: TextStyle(color: AppTheme.txtGrey))))
          else
            ...usersList.map((u) => _buildUserStatsCard(u)).toList(),
        ],
      ),
    );
  }

  Widget _buildUsersTab() {
    final filteredUsers = usersList.where((u) {
      final name = (u['name'] as String? ?? '').toLowerCase();
      final email = (u['email'] as String? ?? '').toLowerCase();
      return name.contains(userSearchQuery.toLowerCase()) || email.contains(userSearchQuery.toLowerCase());
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (val) => setState(() => userSearchQuery = val),
            decoration: InputDecoration(hintText: 'Cari user...', prefixIcon: const Icon(Icons.search), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ),
        Expanded(
          child: filteredUsers.isEmpty
              ? Center(child: Text('Data kosong.', style: TextStyle(color: AppTheme.txtGrey)))
              : ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: filteredUsers.length,
            itemBuilder: (context, index) {
              final u = filteredUsers[index];
              final name = u['name'] as String? ?? 'User';
              final email = u['email'] as String? ?? '-';
              final isBlocked = u['isBlocked'] == true;
              final isAdmin = (u['role'] == 'admin') || email.toLowerCase().contains('admin');
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Icon(isBlocked ? Icons.block : (isAdmin ? Icons.admin_panel_settings : Icons.person), color: isBlocked ? Colors.red : Colors.teal),
                  title: Text(name),
                  subtitle: Text(email),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isAdmin)
                        IconButton(icon: Icon(isBlocked ? Icons.check_circle : Icons.block, color: isBlocked ? Colors.green : Colors.orange), onPressed: () => _toggleBlockUser(email, name, isBlocked)),
                      if (!isAdmin)
                        IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deleteUser(email)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSongsTab() => const Center(child: Text('Fitur Lagu (UI disederhanakan)'));
  Widget _buildAiSystemTab() => Center(child: ElevatedButton(onPressed: isAiTesting ? null : _testGeminiAi, child: Text(isAiTesting ? 'Loading...' : 'Test AI')));
}

class _AdminStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  const _AdminStatCard({required this.title, required this.value, required this.icon, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 22)),
          const SizedBox(height: 12),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.txt)),
          const SizedBox(height: 4),
          Text(title, style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
        ],
      ),
    );
  }
}