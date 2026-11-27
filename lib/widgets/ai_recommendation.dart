import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/ai_service.dart';
import '../services/storage_service.dart';
import 'bottom_nav.dart';

class AiRecommendation extends StatefulWidget {
  const AiRecommendation({super.key});

  @override
  State<AiRecommendation> createState() => _AiRecommendationState();
}

class _AiRecommendationState extends State<AiRecommendation> {
  bool isLoading = true;
  bool isAiActive = false;
  List<AiRecommendationItem> recommendations = [];

  @override
  void initState() {
    super.initState();
    _loadRecommendations();
  }

  Future<void> _loadRecommendations() async {
    if (!mounted) return;
    setState(() => isLoading = true);

    final today = await StorageService.loadTodayPomodoro();
    final streak = await StorageService.loadStreak();
    final xp = await StorageService.loadXp();
    final hasKey = await AiService.hasApiKey();

    final items = await AiService.get3Recommendations(
      todayPomodoro: today,
      streak: streak,
      totalXp: xp,
    );

    if (mounted) {
      setState(() {
        recommendations = items;
        isAiActive = hasKey;
        isLoading = false;
      });
    }
  }

  IconData _getIconForCategory(String iconType, int step) {
    final type = iconType.toLowerCase();
    if (type.contains('book') || type.contains('read') || type.contains('buku') || type.contains('baca')) {
      return Icons.menu_book_rounded;
    }
    if (type.contains('journal') || type.contains('write') || type.contains('catat') || type.contains('tulis')) {
      return Icons.edit_note_rounded;
    }
    if (type.contains('code') || type.contains('study') || type.contains('belajar') || type.contains('koding')) {
      return Icons.code_rounded;
    }
    if (type.contains('exercise') || type.contains('stretch') || type.contains('olahraga') || type.contains('fisik')) {
      return Icons.fitness_center_rounded;
    }
    if (type.contains('rest') || type.contains('relax') || type.contains('meditat') || type.contains('rehat') || type.contains('santai')) {
      return Icons.self_improvement_rounded;
    }
    if (step == 1) return Icons.menu_book_rounded;
    if (step == 2) return Icons.code_rounded;
    return Icons.fitness_center_rounded;
  }

  Color _getStepColor(int step) {
    if (step == 1) return AppTheme.primary;
    if (step == 2) return const Color(0xFF3F51B5);
    return const Color(0xFFE57373);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: AppTheme.isDarkMode ? 0.3 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // HEADER AI (TANPA TOMBOL REFRESH)
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppTheme.primary,
                      AppTheme.darkTeal,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Focus AI Assistant',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.txt,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isAiActive
                                ? Colors.green.withValues(alpha: 0.15)
                                : Colors.amber.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isAiActive ? Colors.green : Colors.amber,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isAiActive ? Icons.psychology : Icons.bolt,
                                size: 12,
                                color: isAiActive ? Colors.green : Colors.amber[800],
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isAiActive ? 'Gemini AI' : 'Standar',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isAiActive ? Colors.green : Colors.amber[900],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '3 Rencana Aktivitas Produktif Hari Ini',
                      style: TextStyle(color: AppTheme.txtGrey, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text(
                      'Menyusun 3 rekomendasi harian...',
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
          else if (recommendations.isNotEmpty)
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recommendations.length,
              separatorBuilder: (context, index) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final item = recommendations[index];
                final stepColor = _getStepColor(item.step);
                final iconData = _getIconForCategory(item.categoryIcon, item.step);

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.bg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppTheme.border.withValues(alpha: 0.8),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ITEM TOP ROW (ICON, TITLE, TAG)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: stepColor.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                              border: Border.all(color: stepColor, width: 1.5),
                            ),
                            child: Center(
                              child: Icon(iconData, color: stepColor, size: 18),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: AppTheme.txt,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            flex: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: stepColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.tag,
                                style: TextStyle(
                                  color: stepColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        item.description,
                        style: TextStyle(
                          color: AppTheme.txtGrey,
                          height: 1.4,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // ITEM BOTTOM ROW (DURATION & MULAI BUTTON)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Icon(Icons.timer_outlined, size: 15, color: stepColor),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    item.duration,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: stepColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () {
                              BottomNav.navNotifier.value = 1;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Memulai: ${item.title} 🚀'),
                                  backgroundColor: AppTheme.darkTeal,
                                  behavior: SnackBarBehavior.floating,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: stepColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Text(
                                    'Mulai',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 14),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}