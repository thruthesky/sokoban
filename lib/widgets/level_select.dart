import 'package:flutter/material.dart';
import '../data/levels.dart';
import 'game_screen.dart';

/// 레벨 선택 화면
class LevelSelectScreen extends StatelessWidget {
  const LevelSelectScreen({super.key});

  // 레벨별 난이도 정보
  static const List<Map<String, dynamic>> _levelInfo = [
    {'difficulty': '입문', 'boxes': 1, 'color': Colors.green},
    {'difficulty': '입문', 'boxes': 1, 'color': Colors.green},
    {'difficulty': '쉬움', 'boxes': 2, 'color': Colors.lightGreen},
    {'difficulty': '쉬움', 'boxes': 2, 'color': Colors.lightGreen},
    {'difficulty': '보통', 'boxes': 4, 'color': Colors.orange},
    {'difficulty': '보통', 'boxes': 2, 'color': Colors.orange},
    {'difficulty': '보통', 'boxes': 3, 'color': Colors.orange},
    {'difficulty': '어려움', 'boxes': 4, 'color': Colors.deepOrange},
    {'difficulty': '어려움', 'boxes': 4, 'color': Colors.deepOrange},
    {'difficulty': '매우 어려움', 'boxes': 5, 'color': Colors.red},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sokoban - 레벨 선택'),
        centerTitle: true,
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 1.5,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: defaultLevels.length,
        itemBuilder: (context, index) {
          final info = index < _levelInfo.length
              ? _levelInfo[index]
              : {'difficulty': '???', 'boxes': 0, 'color': Colors.grey};

          return Card(
            elevation: 3,
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => GameScreen(levelIndex: index),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '레벨 ${index + 1}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (info['color'] as Color).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        info['difficulty'] as String,
                        style: TextStyle(
                          color: info['color'] as Color,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '상자 ${info['boxes']}개',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
