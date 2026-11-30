import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import 'gang_timer_screen.dart';

class GangScreen extends StatefulWidget {
  const GangScreen({super.key});

  @override
  State<GangScreen> createState() => _GangScreenState();
}

class GangData {
  String id;
  String name;
  String description;
  String purpose;
  String leader;
  int target;
  int completed;
  int focusDuration;
  int durationDays;
  String gangType;
  List<String> members;
  List<String> pendingMembers;
  List<String> friends;

  GangData({
    this.id = '',
    required this.name,
    required this.description,
    required this.purpose,
    required this.leader,
    this.target = 10,
    this.completed = 0,
    this.focusDuration = 25,
    this.durationDays = 7,
    this.gangType = 'weekly',
    List<String>? members,
    List<String>? pendingMembers,
    List<String>? friends,
  })  : members = members ?? [],
        pendingMembers = pendingMembers ?? [],
        friends = friends ?? [];

  factory GangData.fromFirestore(Map<String, dynamic> data, String docId) {
    return GangData(
      id: docId,
      name: data['name'] ?? '',
      description: data['description'] ?? '',
      purpose: data['purpose'] ?? 'Belajar',
      leader: data['leader'] ?? '',
      target: (data['target'] as num?)?.toInt() ?? 10,
      completed: (data['completed'] as num?)?.toInt() ?? 0,
      focusDuration: (data['focusDuration'] as num?)?.toInt() ?? 25,
      durationDays: (data['durationDays'] as num?)?.toInt() ?? 7,
      gangType: data['gangType'] ?? 'weekly',
      members: (data['members'] as List?)?.map((e) => e.toString()).toList() ?? [],
      pendingMembers: (data['pendingMembers'] as List?)?.map((e) => e.toString()).toList() ?? [],
      friends: (data['friends'] as List?)?.map((e) => e.toString()).toList() ?? [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'description': description,
      'purpose': purpose,
      'leader': leader,
      'target': target,
      'completed': completed,
      'focusDuration': focusDuration,
      'durationDays': durationDays,
      'gangType': gangType,
      'members': members,
      'pendingMembers': pendingMembers,
      'friends': friends,
      'updated_at': FieldValue.serverTimestamp(),
    };
  }
}

class _GangScreenState extends State<GangScreen> {
  String currentUser = 'User';
  final Set<String> sentRequests = {};
  int selectedTab = 0;
  bool _isSeeding = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    final name = await StorageService.getCurrentUserName();
    if (mounted) {
      setState(() {
        currentUser = name;
      });
    }
  }

  Future<void> _ensureDefaultGangs(List<DocumentSnapshot> docs) async {
    if (docs.isEmpty && !_isSeeding) {
      _isSeeding = true;
      try {
        final defaultGangs = [
          {
            'name': 'Focus Squad',
            'description': 'Belajar bersama agar lebih konsisten.',
            'purpose': 'Belajar',
            'leader': 'Rahmania',
            'members': ['Rahmania', 'Andina', 'Fathur', 'Rahma'],
            'pendingMembers': ['Dina'],
            'friends': ['Andina', 'Fathur', 'Rahma'],
            'completed': 6,
            'target': 10,
            'focusDuration': 25,
            'gangType': 'weekly',
            'durationDays': 7,
            'created_at': FieldValue.serverTimestamp(),
          },
          {
            'name': 'Productivity Club',
            'description': 'Saling mendukung untuk menyelesaikan pekerjaan.',
            'purpose': 'Bekerja',
            'leader': 'Andina',
            'members': ['Andina', 'Rahmania'],
            'pendingMembers': [],
            'friends': ['Andina'],
            'completed': 3,
            'target': 8,
            'focusDuration': 45,
            'gangType': 'one-time',
            'durationDays': 1,
            'created_at': FieldValue.serverTimestamp(),
          },
        ];

        for (var gang in defaultGangs) {
          await FirebaseFirestore.instance.collection('gangs').add(gang);
        }
      } catch (e) {
        debugPrint('Error seeding default gangs: $e');
      } finally {
        _isSeeding = false;
      }
    }
  }

  Future<void> _saveGang(GangData gang) async {
    try {
      if (gang.id.isNotEmpty) {
        await FirebaseFirestore.instance.collection('gangs').doc(gang.id).update(gang.toMap());
      }
    } catch (e) {
      debugPrint('Error updating gang: $e');
    }
  }

  Future<void> _deleteGang(String docId) async {
    try {
      if (docId.isNotEmpty) {
        await FirebaseFirestore.instance.collection('gangs').doc(docId).delete();
      }
    } catch (e) {
      debugPrint('Error deleting gang: $e');
    }
  }

  // ================= FUNGSI WHEEL PICKER HARI =================
  Future<int?> _showDayPicker(int currentDays) async {
    int tempSelectedDay = currentDays;

    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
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
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 15),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Text(
                      'Pilih Jumlah Hari',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.txt),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Max 365 hari',
                        style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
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
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    ListWheelScrollView.useDelegate(
                      itemExtent: 50,
                      perspective: 0.005,
                      diameterRatio: 1.2,
                      physics: const FixedExtentScrollPhysics(),
                      controller: FixedExtentScrollController(initialItem: currentDays - 1),
                      onSelectedItemChanged: (index) {
                        tempSelectedDay = index + 1;
                      },
                      childDelegate: ListWheelChildBuilderDelegate(
                        childCount: 365,
                        builder: (context, index) {
                          final day = index + 1;
                          final isSelected = day == tempSelectedDay;
                          return Center(
                            child: Text(
                              '$day Hari',
                              style: TextStyle(
                                fontSize: isSelected ? 24 : 20,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                color: isSelected ? AppTheme.primary : AppTheme.txtGrey,
                              ),
                            ),
                          );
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
                            side: BorderSide(color: AppTheme.border, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('Batal'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, tempSelectedDay),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('Pilih'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void createGang() {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final targetController = TextEditingController(text: '10');
    final durationController = TextEditingController(text: '25');

    // State lokal untuk Dialog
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
                        prefixIcon: Icon(Icons.groups),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Deskripsi',
                        hintText: 'Apa tujuan Gang ini?',
                        prefixIcon: Icon(Icons.description),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // DROPDOWN KATEGORI
                    DropdownButtonFormField<String>(
                      value: selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Kategori Gang',
                        prefixIcon: Icon(Icons.category),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Belajar', child: Text('Belajar', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Bekerja', child: Text('Bekerja', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Olahraga', child: Text('Olahraga', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'Hobi', child: Text('Hobi', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    // DROPDOWN TIPE GANG
                    DropdownButtonFormField<String>(
                      value: selectedGangType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Tipe Gang',
                        prefixIcon: Icon(Icons.timer),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'weekly',
                            child: Text('Mingguan (Target Sesi)', overflow: TextOverflow.ellipsis)
                        ),
                        DropdownMenuItem(
                            value: 'daily',
                            child: Text('Beberapa Hari', overflow: TextOverflow.ellipsis)
                        ),
                        DropdownMenuItem(
                            value: 'one-time',
                            child: Text('Sekali Selesai (Langsung Bubar)', overflow: TextOverflow.ellipsis)
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedGangType = val);
                      },
                    ),
                    const SizedBox(height: 16),

                    // INPUT JUMLAH HARI (MUNCUL JIKA 'daily', MENGGUNAKAN PICKER)
                    if (selectedGangType == 'daily') ...[
                      InkWell(
                        onTap: () async {
                          final pickedDays = await _showDayPicker(selectedDays);
                          if (pickedDays != null) {
                            setDialogState(() => selectedDays = pickedDays);
                          }
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Berapa Hari?',
                            prefixIcon: Icon(Icons.calendar_month),
                            helperText: 'Tap untuk memilih (Min 1, Max 365)',
                          ),
                          child: Text(
                            '$selectedDays Hari',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.txt,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // INPUT TARGET SESI
                    if (selectedGangType == 'weekly' || selectedGangType == 'daily') ...[
                      TextField(
                        controller: targetController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: selectedGangType == 'weekly' ? 'Target Sesi Mingguan' : 'Target Sesi Harian',
                          hintText: 'Contoh: 10',
                          prefixIcon: const Icon(Icons.flag),
                          helperText: 'Jumlah sesi fokus yang harus diselesaikan.',
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextField(
                      controller: durationController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Durasi Fokus (Menit)',
                        hintText: 'Contoh: 25',
                        prefixIcon: Icon(Icons.timer),
                        helperText: 'Durasi timer yang akan digunakan seluruh anggota.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Sebagai pembuat Gang, kamu otomatis menjadi Leader. Kamu bisa mengubah pengaturan ini nanti.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    final target = int.tryParse(targetController.text.trim()) ?? 10;
                    final duration = int.tryParse(durationController.text.trim()) ?? 25;

                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nama Gang wajib diisi.')));
                      return;
                    }
                    if ((selectedGangType == 'weekly' || selectedGangType == 'daily') && (target <= 0 || target > 100)) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Target sesi harus antara 1 - 100.')));
                      return;
                    }
                    if (duration <= 0 || duration > 1440) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Durasi fokus harus antara 1 - 1440 menit.')));
                      return;
                    }

                    Navigator.pop(dialogContext);

                    try {
                      final existing = await FirebaseFirestore.instance.collection('gangs').where('name', isEqualTo: name).get();
                      if (existing.docs.isNotEmpty) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nama Gang sudah digunakan.')));
                        return;
                      }

                      int finalTarget = 1;
                      if (selectedGangType == 'weekly' || selectedGangType == 'daily') {
                        finalTarget = target;
                      }

                      await FirebaseFirestore.instance.collection('gangs').add({
                        'name': name,
                        'description': descriptionController.text.trim().isEmpty ? 'Komunitas fokus bersama.' : descriptionController.text.trim(),
                        'purpose': selectedCategory,
                        'leader': currentUser,
                        'target': finalTarget,
                        'completed': 0,
                        'focusDuration': duration,
                        'gangType': selectedGangType,
                        'durationDays': selectedGangType == 'daily' ? selectedDays : (selectedGangType == 'weekly' ? 7 : 1),
                        'members': [currentUser],
                        'pendingMembers': [],
                        'friends': [],
                        'created_at': FieldValue.serverTimestamp(),
                      });

                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gang berhasil dibuat! Kamu adalah Leader 🎉')));
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal membuat Gang: $e'), backgroundColor: Colors.red));
                    }
                  },
                  child: const Text('Buat Gang'),
                ),
              ],
            );
          },
        );
      },
    );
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
              prefixIcon: Icon(Icons.person_add_alt_1),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final username = controller.text.trim();
                if (username.isEmpty) return;
                if (username.toLowerCase() == currentUser.toLowerCase()) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kamu tidak bisa menambahkan diri sendiri.')));
                  return;
                }
                if (gang.members.any((member) => member.toLowerCase() == username.toLowerCase())) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Teman sudah menjadi anggota Gang.')));
                  return;
                }

                if (!gang.friends.contains(username)) gang.friends.add(username);
                if (!gang.pendingMembers.contains(username)) gang.pendingMembers.add(username);

                Navigator.pop(dialogContext);
                await _saveGang(gang);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Permintaan ke $username ditambahkan ke daftar persetujuan Leader.')));
              },
              child: const Text('Kirim Permintaan'),
            ),
          ],
        );
      },
    );
  }

  void requestToJoin(GangData gang) async {
    if (gang.members.contains(currentUser)) return;
    if (gang.pendingMembers.contains(currentUser)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permintaan kamu sudah dikirim.')));
      return;
    }
    gang.pendingMembers.add(currentUser);
    await _saveGang(gang);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Permintaan bergabung ke ${gang.name} dikirim ke Leader.')));
  }

  bool isLeader(GangData gang) => gang.leader.toLowerCase() == currentUser.toLowerCase();

  void approveMember(GangData gang, String member) async {
    if (!isLeader(gang)) return;
    gang.pendingMembers.remove(member);
    if (!gang.members.contains(member)) gang.members.add(member);
    await _saveGang(gang);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$member sekarang menjadi anggota Gang.')));
  }

  void rejectMember(GangData gang, String member) async {
    if (!isLeader(gang)) return;
    gang.pendingMembers.remove(member);
    await _saveGang(gang);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Permintaan $member ditolak.')));
  }

  void removeMember(GangData gang, String member) async {
    if (!isLeader(gang) || member == gang.leader) return;
    gang.members.remove(member);
    gang.friends.remove(member);
    await _saveGang(gang);
  }

  void deleteGang(GangData gang) {
    if (!isLeader(gang)) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Gang?'),
        content: Text('Gang "${gang.name}" akan dihapus dari database.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await _deleteGang(gang.id);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gang ${gang.name} telah dihapus.')));
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void editFocusDuration(GangData gang, StateSetter setSheetState) {
    final durationController = TextEditingController(text: gang.focusDuration.toString());

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Atur Waktu Fokus'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Masukkan durasi fokus (dalam menit):'),
              const SizedBox(height: 16),
              TextField(
                controller: durationController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Durasi (Menit)',
                  hintText: 'Contoh: 25',
                  prefixIcon: Icon(Icons.timer),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final newDuration = int.tryParse(durationController.text);
                if (newDuration != null && newDuration > 0 && newDuration <= 1440) {
                  gang.focusDuration = newDuration;
                  setSheetState(() {});
                  Navigator.pop(dialogContext);
                  await _saveGang(gang);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Masukkan angka antara 1 - 1440 menit.'), backgroundColor: Colors.red),
                  );
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );
  }

  void editTarget(GangData gang, StateSetter setSheetState) {
    final targetController = TextEditingController(text: gang.target.toString());

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Atur Target Sesi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Masukkan jumlah sesi fokus yang harus diselesaikan:'),
              const SizedBox(height: 16),
              TextField(
                controller: targetController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Target Sesi',
                  hintText: 'Contoh: 10',
                  prefixIcon: Icon(Icons.flag),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final newTarget = int.tryParse(targetController.text);
                if (newTarget != null && newTarget > 0 && newTarget <= 100) {
                  gang.target = newTarget;
                  setSheetState(() {});
                  Navigator.pop(dialogContext);
                  await _saveGang(gang);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Masukkan angka antara 1 - 100.'), backgroundColor: Colors.red),
                  );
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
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
                initialChildSize: 0.8,
                maxChildSize: 0.95,
                builder: (context, scrollController) {
                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(24),
                    children: [
                      Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: AppTheme.txtGrey.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(5)))),
                      const SizedBox(height: 24),
                      Text(gang.name, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: gang.gangType == 'one-time'
                                  ? Colors.orange.withValues(alpha: 0.2)
                                  : (gang.gangType == 'daily'
                                  ? Colors.purple.withValues(alpha: 0.2)
                                  : Colors.blue.withValues(alpha: 0.2)),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              gang.gangType == 'one-time'
                                  ? 'SEKALI SELESAI'
                                  : (gang.gangType == 'daily'
                                  ? '${gang.durationDays} HARI'
                                  : 'MINGGUAN'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: gang.gangType == 'one-time'
                                    ? Colors.orange[800]
                                    : (gang.gangType == 'daily' ? Colors.purple[800] : Colors.blue[800]),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Kategori: ${gang.purpose}',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(gang.description, style: TextStyle(color: AppTheme.txtGrey)),
                      const SizedBox(height: 16),

                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                            color: AppTheme.bg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.border, width: 1.5)
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.timer, color: AppTheme.primary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('Waktu Fokus: ${gang.focusDuration} Menit (+${gang.focusDuration * 3} XP)', style: TextStyle(color: AppTheme.txt, fontWeight: FontWeight.w600)),
                            ),
                            if (isLeader(gang))
                              IconButton(
                                onPressed: () => editFocusDuration(gang, setSheetState),
                                icon: Icon(Icons.edit, color: AppTheme.primary, size: 20),
                                tooltip: 'Atur Waktu',
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (gang.gangType != 'one-time')
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.bg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.border, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.flag, color: AppTheme.primary, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Target Sesi: ${gang.target} kali',
                                  style: TextStyle(color: AppTheme.txt, fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (isLeader(gang))
                                IconButton(
                                  onPressed: () => editTarget(gang, setSheetState),
                                  icon: Icon(Icons.edit, color: AppTheme.primary, size: 20),
                                  tooltip: 'Atur Target',
                                ),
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
                              Navigator.push(context, MaterialPageRoute(
                                  builder: (_) => GangTimerScreen(
                                    gangName: gang.name,
                                    gangId: gang.id,
                                    durationMinutes: gang.focusDuration,
                                    isOneTime: gang.gangType == 'one-time',
                                  )
                              ));
                            },
                            icon: const Icon(Icons.play_circle_fill),
                            label: const Text('Mulai Gang Focus'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      LinearProgressIndicator(value: gang.target == 0 ? 0 : (gang.completed / gang.target).clamp(0.0, 1.0), minHeight: 8, color: AppTheme.primary, backgroundColor: AppTheme.border, borderRadius: BorderRadius.circular(8)),
                      const SizedBox(height: 8),
                      Text(
                        gang.gangType == 'one-time'
                            ? 'Sekali Selesai (Langsung Bubar)'
                            : (gang.gangType == 'daily'
                            ? 'Progress: ${gang.completed}/${gang.target} sesi (${gang.durationDays} hari)'
                            : 'Progress: ${gang.completed}/${gang.target} sesi'),
                        style: TextStyle(color: AppTheme.txtGrey),
                      ),
                      const SizedBox(height: 24),
                      if (isLeader(gang)) ...[
                        Text('Permintaan Bergabung', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                        const SizedBox(height: 12),
                        if (gang.pendingMembers.isEmpty)
                          Text('Belum ada permintaan baru.', style: TextStyle(color: AppTheme.txt))
                        else
                          ...gang.pendingMembers.toList().map(
                                (member) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(backgroundColor: AppTheme.lightTeal, child: Text(member.isNotEmpty ? member[0].toUpperCase() : '?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold))),
                              title: Text(member, style: TextStyle(color: AppTheme.txt, fontWeight: FontWeight.bold)),
                              subtitle: Text('Menunggu persetujuan', style: TextStyle(color: AppTheme.txtGrey)),
                              trailing: Wrap(
                                spacing: 2,
                                children: [
                                  IconButton(tooltip: 'Terima', onPressed: () => refreshSheet(() => approveMember(gang, member)), icon: const Icon(Icons.check_circle, color: Colors.green)),
                                  IconButton(tooltip: 'Tolak', onPressed: () => refreshSheet(() => rejectMember(gang, member)), icon: const Icon(Icons.cancel, color: Colors.red)),
                                ],
                              ),
                            ),
                          ),
                        const Divider(height: 32),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Anggota', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                          if (isLeader(gang))
                            TextButton.icon(onPressed: () { Navigator.pop(sheetContext); addFriend(gang); }, icon: const Icon(Icons.person_add), label: const Text('Tambah')),
                        ],
                      ),
                      ...gang.members.map(
                            (member) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(backgroundColor: AppTheme.lightTeal, child: Text(member.isNotEmpty ? member[0].toUpperCase() : '?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold))),
                          title: Text(member, style: TextStyle(color: AppTheme.txt, fontWeight: FontWeight.bold)),
                          subtitle: Text(member.toLowerCase() == gang.leader.toLowerCase() ? 'Leader' : 'Anggota', style: TextStyle(color: AppTheme.txtGrey)),
                          trailing: member.toLowerCase() == gang.leader.toLowerCase()
                              ? Icon(Icons.shield, color: AppTheme.primary)
                              : isLeader(gang)
                              ? IconButton(tooltip: 'Hapus anggota', onPressed: () => refreshSheet(() => removeMember(gang, member)), icon: const Icon(Icons.person_remove, color: Colors.red))
                              : null,
                        ),
                      ),
                      if (isLeader(gang)) ...[
                        const SizedBox(height: 24),
                        OutlinedButton.icon(
                          onPressed: () { Navigator.pop(sheetContext); deleteGang(gang); },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Hapus Gang'),
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: const BorderSide(color: Colors.red, width: 1.5), minimumSize: const Size(double.infinity, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        ),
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

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('gangs').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: AppTheme.bg,
            body: Center(child: Text('Error memuat Gang: ${snapshot.error}', style: TextStyle(color: AppTheme.txt))),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return Scaffold(
            backgroundColor: AppTheme.bg,
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          _ensureDefaultGangs(docs);
        }

        final allGangs = docs.map((doc) {
          final data = doc.data() as Map<String, dynamic>;
          return GangData.fromFirestore(data, doc.id);
        }).toList();

        final myGangs = allGangs.where((gang) => gang.members.any((m) => m.toLowerCase() == currentUser.toLowerCase())).toList();
        final discoverGangs = allGangs.where((gang) => !gang.members.any((m) => m.toLowerCase() == currentUser.toLowerCase())).toList();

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
                            Text('Pomodoro Gang', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                            const SizedBox(height: 6),
                            Text('Focus better, together.', style: TextStyle(color: AppTheme.txtGrey)),
                          ],
                        ),
                      ),
                      Icon(Icons.groups_rounded, size: 35, color: AppTheme.primary),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: AppTheme.lightTeal, borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lightbulb_outline, color: AppTheme.primary, size: 28),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Apa itu Pomodoro Gang?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              Text('Komunitas fokus bersama teman. Buat target, pantau progres Pomodoro, dan saling memotivasi. Leader bisa mengatur durasi timer dan target sesi untuk seluruh anggota.', style: TextStyle(color: AppTheme.primary, height: 1.5, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(onPressed: createGang, icon: const Icon(Icons.add), label: const Text('Create New Gang')),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: _tabButton('My Gangs (${myGangs.length})', 0)),
                      const SizedBox(width: 12),
                      Expanded(child: _tabButton('Discover', 1)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (selectedTab == 0) ...[
                    if (myGangs.isEmpty)
                      _emptyState('Belum punya Gang', 'Buat Gang baru atau cari Gang di tab Discover untuk diikuti.')
                    else
                      ...myGangs.map((gang) => _gangCard(gang, mine: true)),
                  ] else ...[
                    if (discoverGangs.isEmpty)
                      _emptyState('Tidak ada Gang lain', 'Belum ada Gang baru dari pengguna lain.')
                    else
                      ...discoverGangs.map((gang) => _gangCard(gang, mine: false)),
                  ],
                  const SizedBox(height: 32),
                  Text('Peran dalam Gang', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                  const SizedBox(height: 12),
                  _roleInfo(Icons.shield, 'Leader', 'Membuat Gang, mengatur waktu fokus (timer) dan target sesi, mengelola anggota, serta menerima atau menolak permintaan masuk.'),
                  _roleInfo(Icons.person, 'Member', 'Mengikuti target Pomodoro dan durasi timer yang telah diatur oleh Leader.'),
                ],
              ),
            ),
          ),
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
        side: BorderSide(color: active ? AppTheme.primary : AppTheme.border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        minimumSize: const Size(0, 48),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  Widget _gangCard(GangData gang, {required bool mine}) {
    final leader = isLeader(gang);
    final isPending = gang.pendingMembers.any((m) => m.toLowerCase() == currentUser.toLowerCase());

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.border, width: 1.5)
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: AppTheme.lightTeal, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.groups, color: AppTheme.primary, size: 27)
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // BADGE JUMLAH ANGGOTA
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.people_alt_rounded, size: 12, color: AppTheme.primary),
                              const SizedBox(width: 4),
                              Text(
                                '${gang.members.length} Anggota',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.primary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(gang.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.txt)),
                    const SizedBox(height: 4),
                    Text('Leader: ${gang.leader} • ${gang.focusDuration}m', style: TextStyle(fontSize: 12, color: AppTheme.txtGrey)),
                  ],
                ),
              ),
              if (mine) IconButton(onPressed: () => openGang(gang), icon: Icon(Icons.more_horiz, color: AppTheme.primary)),
            ],
          ),
          const SizedBox(height: 16),
          Text(gang.description, style: TextStyle(fontSize: 13, color: AppTheme.txtGrey, height: 1.5)),
          const SizedBox(height: 8),
          // KATEGORI GANG
          Row(
            children: [
              Icon(
                  gang.purpose == 'Belajar' ? Icons.menu_book
                      : gang.purpose == 'Bekerja' ? Icons.work
                      : gang.purpose == 'Olahraga' ? Icons.fitness_center
                      : Icons.star,
                  size: 14, color: AppTheme.primary
              ),
              const SizedBox(width: 4),
              Text(
                gang.purpose,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primary),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: gang.gangType == 'one-time'
                      ? Colors.orange.withValues(alpha: 0.15)
                      : (gang.gangType == 'daily'
                      ? Colors.purple.withValues(alpha: 0.15)
                      : Colors.blue.withValues(alpha: 0.15)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  gang.gangType == 'one-time'
                      ? 'SEKALI SELESAI'
                      : (gang.gangType == 'daily'
                      ? '${gang.durationDays} HARI'
                      : 'MINGGUAN'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: gang.gangType == 'one-time'
                        ? Colors.orange[800]
                        : (gang.gangType == 'daily' ? Colors.purple[800] : Colors.blue[800]),
                  ),
                ),
              ),
              Text(
                gang.gangType == 'one-time' ? 'Sekali Selesai' : '${gang.completed}/${gang.target}',
                style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: gang.gangType == 'one-time' ? 0.0 : (gang.target > 0 ? (gang.completed / gang.target).clamp(0.0, 1.0) : 0.0),
            minHeight: 8,
            color: AppTheme.primary,
            backgroundColor: AppTheme.border,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 20),
          if (mine)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () => openGang(gang),
                icon: const Icon(Icons.meeting_room),
                label: Text(leader ? 'Kelola Gang' : 'Masuk Room Gang'),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: isPending ? null : () => requestToJoin(gang),
                icon: Icon(isPending ? Icons.hourglass_top : Icons.person_add),
                label: Text(isPending ? 'Menunggu Persetujuan' : 'Minta Bergabung'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  side: BorderSide(color: AppTheme.primary, width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.border, width: 1.5)),
      child: Column(
        children: [
          Icon(Icons.groups_outlined, size: 48, color: AppTheme.primary),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.txt)),
          const SizedBox(height: 6),
          Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: AppTheme.txtGrey, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _roleInfo(IconData icon, String role, String description) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.border, width: 1.5)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppTheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(role, style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.txt)),
                const SizedBox(height: 4),
                Text(description, style: TextStyle(color: AppTheme.txtGrey, fontSize: 12, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}