import 'package:cloud_firestore/cloud_firestore.dart';

class GangMember {
  final String name;
  final bool isOnline;
  final bool isFocusing;

  GangMember({
    required this.name,
    this.isOnline = false,
    this.isFocusing = false,
  });

  factory GangMember.fromMap(String name, Map<String, dynamic>? data) {
    return GangMember(
      name: name,
      isOnline: data?['isOnline'] ?? false,
      isFocusing: data?['isFocusing'] ?? false,
    );
  }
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
  String gangCode; // Kode unik untuk search
  DateTime? expiresAt; // Waktu gang hilang
  List<String> members;
  List<String> pendingMembers;
  List<String> friends;
  Map<String, dynamic> memberStatus; // Untuk titik hijau & status fokus
  DateTime? timerEndTime; // Sinkronisasi timer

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
    this.gangCode = '',
    this.expiresAt,
    List<String>? members,
    List<String>? pendingMembers,
    List<String>? friends,
    Map<String, dynamic>? memberStatus,
    this.timerEndTime,
  })  : members = members ?? [],
        pendingMembers = pendingMembers ?? [],
        friends = friends ?? [],
        memberStatus = memberStatus ?? {};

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
      gangCode: data['gangCode'] ?? '',
      expiresAt: (data['expiresAt'] as Timestamp?)?.toDate(),
      members: (data['members'] as List?)?.map((e) => e.toString()).toList() ?? [],
      pendingMembers: (data['pendingMembers'] as List?)?.map((e) => e.toString()).toList() ?? [],
      friends: (data['friends'] as List?)?.map((e) => e.toString()).toList() ?? [],
      memberStatus: data['memberStatus'] as Map<String, dynamic>? ?? {},
      timerEndTime: (data['timerEndTime'] as Timestamp?)?.toDate(),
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
      'gangCode': gangCode,
      'expiresAt': expiresAt != null ? Timestamp.fromDate(expiresAt!) : null,
      'members': members,
      'pendingMembers': pendingMembers,
      'friends': friends,
      'memberStatus': memberStatus,
      'timerEndTime': timerEndTime != null ? Timestamp.fromDate(timerEndTime!) : null,
      'updated_at': FieldValue.serverTimestamp(),
    };
  }
}