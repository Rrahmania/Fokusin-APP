import 'package:flutter/material.dart';

class MusicTrack {
  final String id;
  final String title;
  final String artist;
  final String duration;
  final int durationSeconds;
  final IconData icon;
  final Color color;
  final int price; // 0 = Gratis
  final String filePath;

  MusicTrack({
    this.id = '',
    required this.title,
    required this.artist,
    required this.duration,
    required this.durationSeconds,
    required this.icon,
    required this.color,
    required this.filePath,
    this.price = 0, // Default gratis
  });

  int get requiredXp => price;

  factory MusicTrack.fromFirestore(Map<String, dynamic> data, String docId) {
    return MusicTrack(
      id: docId,
      title: data['title'] ?? 'Lagu Tanpa Judul',
      artist: data['artist'] ?? 'Admin',
      duration: data['duration'] ?? '3:00',
      durationSeconds: (data['durationSeconds'] as num?)?.toInt() ?? 180,
      icon: Icons.music_note,
      color: Color((data['color'] as num?)?.toInt() ?? 0xFF4FC3F7),
      filePath: data['filePath'] ?? data['url'] ?? '',
      price: (data['price'] as num?)?.toInt() ??
          (data['requiredXp'] as num?)?.toInt() ??
          0,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'artist': artist,
      'duration': duration,
      'durationSeconds': durationSeconds,
      'color': color.toARGB32(),
      'filePath': filePath,
      'price': price,
    };
  }

  String toStorageString() {
    return '$title|$artist|$duration|$durationSeconds|${color.toARGB32()}|$price|$filePath|$id';
  }

  static MusicTrack fromStorageString(String str) {
    final parts = str.split('|');
    if (parts.length >= 7) {
      return MusicTrack(
        id: parts.length >= 8 ? parts[7] : '',
        title: parts[0],
        artist: parts[1],
        duration: parts[2],
        durationSeconds: int.tryParse(parts[3]) ?? 180,
        color: Color(int.tryParse(parts[4]) ?? 0xFF4FC3F7),
        icon: Icons.music_note,
        price: int.tryParse(parts[5]) ?? 0,
        filePath: parts[6],
      );
    }
    return MusicTrack(
      title: parts.isNotEmpty ? parts[0] : 'Custom Track',
      artist: parts.length > 1 ? parts[1] : 'Admin',
      duration: '3:00',
      durationSeconds: 180,
      icon: Icons.music_note,
      color: const Color(0xFF4FC3F7),
      filePath: 'music/piano.mp3',
      price: 0,
    );
  }
}

final List<MusicTrack> defaultPlaylist = [];