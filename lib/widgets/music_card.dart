import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/music_service.dart';
import '../screens/music_player_screen.dart';

class MusicCard extends StatelessWidget {
  const MusicCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MusicService.instance,
      builder: (context, _) {
        final hasPlaylist = MusicService.instance.hasPlaylist;
        final current = MusicService.instance.current;
        final isPlaying = MusicService.instance.isPlaying;
        final isLocked = hasPlaylist &&
            current.price > 0 &&
            !MusicService.instance.isTrackOwned(current.title);

        // ================= STATE: PLAYLIST KOSONG =================
        if (!hasPlaylist) {
          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MusicPlayerScreen()),
              );
            },
            child: Container(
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
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: AppTheme.txtGrey.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(Icons.music_off,
                        color: AppTheme.txtGrey, size: 26),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Belum Ada Lagu',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppTheme.txt),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Admin belum menambahkan lagu. Tap untuk buka.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppTheme.txtGrey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppTheme.txtGrey),
                ],
              ),
            ),
          );
        }

        // ================= STATE: ADA LAGU =================
        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MusicPlayerScreen()),
            );
          },
          child: Container(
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
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: current.color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(current.icon, color: current.color, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        current.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: AppTheme.txt),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isLocked
                            ? 'Terkunci • ${current.price} XP • Tap to open'
                            : (isPlaying
                            ? 'Sedang diputar • Tap to open'
                            : '${current.artist} • Tap to play'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isLocked
                              ? Colors.orange
                              : (isPlaying
                              ? AppTheme.primary
                              : AppTheme.txtGrey),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    if (isLocked) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const MusicPlayerScreen()),
                      );
                    } else {
                      MusicService.instance.togglePlay();
                    }
                  },
                  icon: Icon(
                    isLocked
                        ? Icons.lock_outline_rounded
                        : (isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded),
                    color: isLocked ? Colors.orange : AppTheme.primary,
                    size: 40,
                  ),
                  tooltip:
                  isLocked ? 'Buka untuk beli' : (isPlaying ? 'Pause' : 'Play'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}