import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../models/gang_model.dart';
import 'gang_timer_screen.dart';
import 'gang_chat_screen.dart';

class GangScreen extends StatefulWidget {
  const GangScreen({super.key});

  @override
  State<GangScreen> createState() => _GangScreenState();
}

class _GangScreenState extends State<GangScreen> {
  String currentUser = 'User';
  int selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    final name = await StorageService.getCurrentUserName();
    if (mounted) {
      setState(() => currentUser = name);
      _updateOnlineStatus(true);
    }
  }

  Future<void> _updateOnlineStatus(bool isOnline) async {
    if (currentUser.isEmpty || currentUser == 'User') return;
    try {
      final gangs = await FirebaseFirestore.instance
          .collection('gangs')
          .where('members', arrayContains: currentUser)
          .get();
      for (var doc in gangs.docs) {
        await doc.reference.update({
          'memberStatus.$currentUser.isOnline': isOnline,
          'memberStatus.$currentUser.lastActive': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint("Error update online: $e");
    }
  }

  @override
  void dispose() {
    _updateOnlineStatus(false);
    super.dispose();
  }

  String _generateGangCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    Random rnd = Random();
    return String.fromCharCodes(
        Iterable.generate(6, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));
  }

  Future<int?> _showDayPicker(int currentDays) async {
    int tempSelectedDay = currentDays;
    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) {
        return Container(
          height: 350,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Container(
                  width: 45,
                  height: 5,
                  decoration: BoxDecoration(
                      color: AppTheme.txtGrey.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10))),
              const SizedBox(height: 15),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Text('Pilih Jumlah Hari',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.txt)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text('Max 365 hari',
                          style: TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 11)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Stack(
                  children: [
                    Center(
                        child: Container(
                            height: 50,
                            margin: const EdgeInsets.symmetric(horizontal: 40),
                            decoration: BoxDecoration(
                                color: AppTheme.primary.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(12)))),
                    ListWheelScrollView.useDelegate(
                      itemExtent: 50,
                      perspective: 0.005,
                      diameterRatio: 1.2,
                      physics: const FixedExtentScrollPhysics(),
                      controller:
                      FixedExtentScrollController(initialItem: currentDays - 1),
                      onSelectedItemChanged: (index) =>
                      tempSelectedDay = index + 1,
                      childDelegate: ListWheelChildBuilderDelegate(
                        childCount: 365,
                        builder: (context, index) {
                          final day = index + 1;
                          final isSelected = day == tempSelectedDay;
                          return Center(
                              child: Text('$day Hari',
                                  style: TextStyle(
                                      fontSize: isSelected ? 24 : 20,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? AppTheme.primary
                                          : AppTheme.txtGrey)));
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 15),
                child: Row(
                  children: [
                    Expanded(
                        child: SizedBox(
                            height: 50,
                            child: OutlinedButton(
                                onPressed: () => Navigator.pop(context, null),
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.txt,
                                    side: BorderSide(
                                        color: AppTheme.border, width: 1.5),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                        BorderRadius.circular(14))),
                                child: const Text('Batal')))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: SizedBox(
                            height: 50,
                            child: ElevatedButton(
                                onPressed: () =>
                                    Navigator.pop(context, tempSelectedDay),
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.primary,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                        BorderRadius.circular(14))),
                                child: const Text('Pilih')))),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void joinGangByCode() {
    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Gabung via Kode'),
          content: TextField(
            controller: codeController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'Kode Gang',
                hintText: 'Contoh: A1B2C3',
                prefixIcon: Icon(Icons.key)),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final code = codeController.text.trim().toUpperCase();
                if (code.isEmpty) return;
                Navigator.pop(dialogContext);

                try {
                  final snapshot = await FirebaseFirestore.instance
                      .collection('gangs')
                      .where('gangCode', isEqualTo: code)
                      .get();
                  if (snapshot.docs.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Kode Gang tidak ditemukan!'),
                        backgroundColor: Colors.red));
                    return;
                  }

                  final doc = snapshot.docs.first;
                  final gang = GangData.fromFirestore(doc.data(), doc.id);

                  if (gang.expiresAt != null &&
                      gang.expiresAt!.isBefore(DateTime.now())) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Gang sudah kedaluwarsa!'),
                        backgroundColor: Colors.red));
                    return;
                  }

                  if (gang.members.contains(currentUser)) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content:
                        Text('Kamu sudah menjadi anggota Gang ini.')));
                    return;
                  }

                  if (!gang.pendingMembers.contains(currentUser)) {
                    await doc.reference.update({
                      'pendingMembers': FieldValue.arrayUnion([currentUser])
                    });
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Permintaan bergabung dikirim ke Leader.')));
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Kamu sudah mengirim permintaan.')));
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('Error: $e'), backgroundColor: Colors.red));
                }
              },
              child: const Text('Cari & Gabung'),
            ),
          ],
        );
      },
    );
  }

  void createGang() {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final targetController = TextEditingController(text: '10');
    final durationController = TextEditingController(text: '25');

    int selectedDays = 7;
    String selectedGangType = 'weekly';
    String selectedCategory = 'Belajar';

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Buat Gang Baru'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                            labelText: 'Nama Gang',
                            hintText: 'Contoh: Study Squad',
                            prefixIcon: Icon(Icons.groups))),
                    const SizedBox(height: 12),
                    TextField(
                        controller: descriptionController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'Deskripsi',
                            hintText: 'Apa tujuan Gang ini?',
                            prefixIcon: Icon(Icons.description))),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Kategori Gang',
                          prefixIcon: Icon(Icons.category)),
                      items: const [
                        DropdownMenuItem(
                            value: 'Belajar',
                            child: Text('Belajar',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'Bekerja',
                            child: Text('Bekerja',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'Olahraga',
                            child: Text('Olahraga',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'Hobi',
                            child: Text('Hobi',
                                overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val != null)
                          setDialogState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: selectedGangType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Tipe Gang',
                          prefixIcon: Icon(Icons.timer)),
                      items: const [
                        DropdownMenuItem(
                            value: 'weekly',
                            child: Text('Mingguan (Target Sesi)',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'daily',
                            child: Text('Beberapa Hari',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'one-time',
                            child: Text('Sekali Selesai (Langsung Bubar)',
                                overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val != null)
                          setDialogState(() => selectedGangType = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    if (selectedGangType == 'daily') ...[
                      InkWell(
                        onTap: () async {
                          final pickedDays = await _showDayPicker(selectedDays);
                          if (pickedDays != null)
                            setDialogState(() => selectedDays = pickedDays);
                        },
                        child: InputDecorator(
                            decoration: const InputDecoration(
                                labelText: 'Berapa Hari?',
                                prefixIcon: Icon(Icons.calendar_month)),
                            child: Text('$selectedDays Hari')),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (selectedGangType == 'weekly' ||
                        selectedGangType == 'daily') ...[
                      TextField(
                          controller: targetController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                              labelText: selectedGangType == 'weekly'
                                  ? 'Target Sesi Mingguan'
                                  : 'Target Sesi Harian',
                              prefixIcon: const Icon(Icons.flag))),
                      const SizedBox(height: 16),
                    ],
                    TextField(
                        controller: durationController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Durasi Fokus (Menit)',
                            prefixIcon: Icon(Icons.timer))),
                  ],
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Batal')),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    final target =
                        int.tryParse(targetController.text.trim()) ?? 10;
                    final duration =
                        int.tryParse(durationController.text.trim()) ?? 25;
                    if (name.isEmpty) return;

                    Navigator.pop(dialogContext);
                    try {
                      final code = _generateGangCode();
                      final int daysToAdd = selectedGangType == 'daily'
                          ? selectedDays
                          : (selectedGangType == 'weekly' ? 7 : 1);
                      final DateTime expiryDate = DateTime.now()
                          .add(Duration(days: daysToAdd));

                      await FirebaseFirestore.instance
                          .collection('gangs')
                          .add({
                        'name': name,
                        'description': descriptionController.text.trim().isEmpty
                            ? 'Komunitas fokus bersama.'
                            : descriptionController.text.trim(),
                        'purpose': selectedCategory,
                        'leader': currentUser,
                        'target': selectedGangType == 'one-time' ? 1 : target,
                        'completed': 0,
                        'focusDuration': duration,
                        'gangType': selectedGangType,
                        'durationDays': daysToAdd,
                        'gangCode': code,
                        'expiresAt': Timestamp.fromDate(expiryDate),
                        'members': [currentUser],
                        'pendingMembers': [],
                        'friends': [],
                        'memberStatus': {
                          currentUser: {
                            'isOnline': true,
                            'isFocusing': false
                          }
                        },
                        'created_at': FieldValue.serverTimestamp(),
                      });

                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gang dibuat! Kode: $code')));
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text('Gagal: $e'),
                          backgroundColor: Colors.red));
                    }
                  },
                  child: const Text('Buat'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _saveGang(GangData gang) async {
    try {
      if (gang.id.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('gangs')
            .doc(gang.id)
            .update(gang.toMap());
      }
    } catch (e) {
      debugPrint('Error updating gang: $e');
    }
  }

  // ================= HAPUS GANG (KHUSUS LEADER) =================
  Future<void> deleteGang(GangData gang) async {
    // Validasi: hanya leader yang boleh menghapus
    if (!isLeader(gang)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Hanya Leader yang bisa menghapus Gang ini!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Konfirmasi hapus
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Hapus Gang?'),
          ],
        ),
        content: Text(
          'Apakah kamu yakin ingin menghapus Gang "${gang.name}"?\n\n'
              '⚠️ Semua anggota (${gang.members.length} orang) akan kehilangan akses, '
              'chat & riwayat timer akan terhapus permanen.\n\n'
              'Tindakan ini TIDAK DAPAT DIBATALKAN.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      // Hapus semua pesan chat di subcollection 'chats' terlebih dahulu
      final chatsSnapshot = await FirebaseFirestore.instance
          .collection('gangs')
          .doc(gang.id)
          .collection('chats')
          .get();

      final batch = FirebaseFirestore.instance.batch();
      for (final doc in chatsSnapshot.docs) {
        batch.delete(doc.reference);
      }

      // Hapus dokumen gang utama
      batch.delete(
          FirebaseFirestore.instance.collection('gangs').doc(gang.id));

      await batch.commit();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gang "${gang.name}" berhasil dihapus permanen.'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      debugPrint('Error deleting gang: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menghapus Gang: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void addFriend(GangData gang) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Tambah Teman'),
          content: TextField(
              controller: controller,
              decoration: const InputDecoration(
                  labelText: 'Username teman',
                  hintText: 'Contoh: Salsa',
                  prefixIcon: Icon(Icons.person_add_alt_1))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final username = controller.text.trim();
                if (username.isEmpty) return;
                if (!gang.friends.contains(username))
                  gang.friends.add(username);
                if (!gang.pendingMembers.contains(username))
                  gang.pendingMembers.add(username);
                Navigator.pop(dialogContext);
                await _saveGang(gang);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Permintaan ke $username ditambahkan.')));
              },
              child: const Text('Kirim'),
            ),
          ],
        );
      },
    );
  }

  void requestToJoin(GangData gang) async {
    if (gang.members.contains(currentUser)) return;
    if (!gang.pendingMembers.contains(currentUser)) {
      gang.pendingMembers.add(currentUser);
      await _saveGang(gang);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Permintaan bergabung dikirim.')));
    }
  }

  bool isLeader(GangData gang) =>
      gang.leader.toLowerCase() == currentUser.toLowerCase();

  void approveMember(GangData gang, String member) async {
    if (!isLeader(gang)) return;
    gang.pendingMembers.remove(member);
    if (!gang.members.contains(member)) gang.members.add(member);
    await _saveGang(gang);
  }

  void rejectMember(GangData gang, String member) async {
    if (!isLeader(gang)) return;
    gang.pendingMembers.remove(member);
    await _saveGang(gang);
  }

  void removeMember(GangData gang, String member) async {
    if (!isLeader(gang) || member == gang.leader) return;
    gang.members.remove(member);
    gang.friends.remove(member);
    await _saveGang(gang);
  }

  void editFocusDuration(GangData gang, StateSetter setSheetState) {
    final durationController =
    TextEditingController(text: gang.focusDuration.toString());
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Atur Waktu Fokus'),
          content: TextField(
              controller: durationController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Durasi (Menit)',
                  prefixIcon: Icon(Icons.timer))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final newDuration = int.tryParse(durationController.text);
                if (newDuration != null && newDuration > 0) {
                  gang.focusDuration = newDuration;
                  setSheetState(() {});
                  Navigator.pop(dialogContext);
                  await _saveGang(gang);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );
  }

  void openGang(GangData gang) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void refreshSheet(VoidCallback action) {
              action();
              setSheetState(() {});
            }

            return SafeArea(
              child: DraggableScrollableSheet(
                expand: false,
                initialChildSize: 0.85,
                maxChildSize: 0.95,
                builder: (context, scrollController) {
                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(24),
                    children: [
                      Center(
                          child: Container(
                              width: 42,
                              height: 4,
                              decoration: BoxDecoration(
                                  color:
                                  AppTheme.txtGrey.withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(5)))),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                              child: Text(gang.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.txt))),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                                color: AppTheme.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10)),
                            child: Text('Kode: ${gang.gangCode}',
                                style: TextStyle(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.5)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(gang.description,
                          style: TextStyle(color: AppTheme.txtGrey)),
                      const SizedBox(height: 16),

                      if (gang.members.contains(currentUser))
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => GangChatScreen(
                                          gangId: gang.id,
                                          gangName: gang.name,
                                          currentUser: currentUser)));
                            },
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('Buka Chat Gang'),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.lightTeal,
                                foregroundColor: AppTheme.primary,
                                elevation: 0),
                          ),
                        ),
                      const SizedBox(height: 16),

                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                            color: AppTheme.bg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: AppTheme.border, width: 1.5)),
                        child: Row(
                          children: [
                            Icon(Icons.timer,
                                color: AppTheme.primary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(
                                    'Waktu Fokus: ${gang.focusDuration} Menit (+${gang.focusDuration * 3} XP)',
                                    style: TextStyle(
                                        color: AppTheme.txt,
                                        fontWeight: FontWeight.w600))),
                            if (isLeader(gang))
                              IconButton(
                                  onPressed: () =>
                                      editFocusDuration(gang, setSheetState),
                                  icon: Icon(Icons.edit,
                                      color: AppTheme.primary, size: 20)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (gang.members.contains(currentUser)) ...[
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => GangTimerScreen(
                                        gangName: gang.name,
                                        gangId: gang.id,
                                        durationMinutes:
                                        gang.focusDuration,
                                        isOneTime:
                                        gang.gangType == 'one-time',
                                      )));
                            },
                            icon: const Icon(Icons.play_circle_fill),
                            label: const Text('Mulai Gang Focus'),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12))),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      Text('Anggota (${gang.members.length})',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.txt)),
                      const SizedBox(height: 12),
                      ...gang.members.map((member) {
                        final statusData = gang.memberStatus[member]
                        as Map<String, dynamic>? ??
                            {};
                        final isOnline = statusData['isOnline'] ?? false;
                        final isFocusing = statusData['isFocusing'] ?? false;

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Stack(
                            children: [
                              CircleAvatar(
                                  backgroundColor: AppTheme.lightTeal,
                                  child: Text(
                                      member.isNotEmpty
                                          ? member[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(
                                          color: AppTheme.primary,
                                          fontWeight: FontWeight.bold))),
                              if (isOnline)
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                          color: Colors.green,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: AppTheme.card, width: 2))),
                                ),
                            ],
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                  child: Text(member,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: AppTheme.txt,
                                          fontWeight: FontWeight.bold))),
                              if (member.toLowerCase() ==
                                  gang.leader.toLowerCase()) ...[
                                const SizedBox(width: 4),
                                Icon(Icons.shield,
                                    color: AppTheme.primary, size: 16),
                              ],
                            ],
                          ),
                          subtitle: Text(
                              isFocusing
                                  ? 'Sedang Fokus ⏳'
                                  : (isOnline ? 'Online' : 'Offline'),
                              style: TextStyle(
                                  color: isFocusing
                                      ? AppTheme.primary
                                      : AppTheme.txtGrey,
                                  fontSize: 12,
                                  fontWeight: isFocusing
                                      ? FontWeight.bold
                                      : FontWeight.normal)),
                          trailing: isFocusing
                              ? Icon(Icons.timer, color: AppTheme.primary)
                              : null,
                        );
                      }),

                      if (isLeader(gang) &&
                          gang.pendingMembers.isNotEmpty) ...[
                        const Divider(height: 32),
                        Text('Permintaan Bergabung',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.txt)),
                        ...gang.pendingMembers.map((m) => ListTile(
                          title: Text(m,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                    onPressed: () => refreshSheet(
                                            () => approveMember(gang, m)),
                                    icon: const Icon(Icons.check,
                                        color: Colors.green)),
                                IconButton(
                                    onPressed: () => refreshSheet(
                                            () => rejectMember(gang, m)),
                                    icon: const Icon(Icons.close,
                                        color: Colors.red)),
                              ]),
                        ))
                      ],

                      // ================= TOMBOL HAPUS GANG (KHUSUS LEADER) =================
                      if (isLeader(gang)) ...[
                        const SizedBox(height: 24),
                        const Divider(height: 32),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.pop(sheetContext); // Tutup bottom sheet
                              await deleteGang(gang); // Konfirmasi hapus
                            },
                            icon: const Icon(Icons.delete_forever_rounded,
                                size: 20),
                            label: const Text('Hapus Gang Ini'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              side:
                              const BorderSide(color: Colors.red, width: 1.5),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Hanya Leader yang dapat menghapus Gang.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11, color: AppTheme.txtGrey),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _tabButton(String label, int index) {
    final active = selectedTab == index;
    return OutlinedButton(
      onPressed: () => setState(() => selectedTab = index),
      style: OutlinedButton.styleFrom(
        backgroundColor: active ? AppTheme.primary : AppTheme.card,
        foregroundColor: active ? Colors.white : AppTheme.txt,
        side: BorderSide(
            color: active ? AppTheme.primary : AppTheme.border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _gangCard(GangData gang, {required bool mine}) {
    final leader = isLeader(gang);
    final isPending = gang.pendingMembers
        .any((m) => m.toLowerCase() == currentUser.toLowerCase());

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    color: AppTheme.lightTeal,
                    borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.groups, color: AppTheme.primary, size: 27),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      gang.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.txt),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Leader: ${gang.leader} • ${gang.focusDuration}m',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                      TextStyle(fontSize: 12, color: AppTheme.txtGrey),
                    ),
                  ],
                ),
              ),
              if (mine)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (leader)
                      IconButton(
                        onPressed: () => deleteGang(gang),
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Hapus Gang',
                      ),
                    IconButton(
                      onPressed: () => openGang(gang),
                      icon: Icon(Icons.more_horiz, color: AppTheme.primary),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            gang.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style:
            TextStyle(fontSize: 13, color: AppTheme.txtGrey, height: 1.5),
          ),
          const SizedBox(height: 20),
          if (mine)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () => openGang(gang),
                icon: const Icon(Icons.meeting_room, size: 18),
                label: Text(
                  leader ? 'Kelola Gang' : 'Masuk Room Gang',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: isPending ? null : () => requestToJoin(gang),
                icon: Icon(isPending ? Icons.hourglass_top : Icons.person_add,
                    size: 18),
                label: Text(
                  isPending ? 'Menunggu Persetujuan' : 'Minta Bergabung',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyState(String title, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.border, width: 1.5)),
      child: Column(
        children: [
          Icon(Icons.groups_outlined, size: 48, color: AppTheme.primary),
          const SizedBox(height: 12),
          Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppTheme.txt)),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.txtGrey, fontSize: 12)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('gangs').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return Scaffold(body: Center(child: Text('Error: ${snapshot.error}')));
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData)
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));

        final docs = snapshot.data?.docs ?? [];
        final now = DateTime.now();

        final allGangs = docs
            .map((doc) => GangData.fromFirestore(
            doc.data() as Map<String, dynamic>, doc.id))
            .where((gang) =>
        gang.expiresAt == null || gang.expiresAt!.isAfter(now))
            .toList();

        final myGangs = allGangs
            .where((gang) => gang.members
            .any((m) => m.toLowerCase() == currentUser.toLowerCase()))
            .toList();
        final discoverGangs = allGangs
            .where((gang) => !gang.members
            .any((m) => m.toLowerCase() == currentUser.toLowerCase()))
            .toList();

        return Scaffold(
          backgroundColor: AppTheme.bg,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Pomodoro Gang',
                                    style: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.txt)),
                                const SizedBox(height: 6),
                                Text('Focus better, together.',
                                    style: TextStyle(color: AppTheme.txtGrey))
                              ])),
                      Icon(Icons.groups_rounded,
                          size: 35, color: AppTheme.primary),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                          child: SizedBox(
                              height: 56,
                              child: ElevatedButton.icon(
                                  onPressed: createGang,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Buat Gang',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis)))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: SizedBox(
                              height: 56,
                              child: OutlinedButton.icon(
                                  onPressed: joinGangByCode,
                                  icon: const Icon(Icons.search),
                                  label: const Text('Join Kode',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                          color: AppTheme.primary, width: 1.5),
                                      foregroundColor: AppTheme.primary)))),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                          child: _tabButton(
                              'My Gangs (${myGangs.length})', 0)),
                      const SizedBox(width: 12),
                      Expanded(child: _tabButton('Discover', 1)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (selectedTab == 0) ...[
                    if (myGangs.isEmpty)
                      _emptyState('Belum punya Gang',
                          'Buat Gang baru atau cari Gang di tab Discover.')
                    else
                      ...myGangs.map((gang) => _gangCard(gang, mine: true)),
                  ] else ...[
                    if (discoverGangs.isEmpty)
                      _emptyState('Tidak ada Gang lain',
                          'Belum ada Gang baru dari pengguna lain.')
                    else
                      ...discoverGangs
                          .map((gang) => _gangCard(gang, mine: false)),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}