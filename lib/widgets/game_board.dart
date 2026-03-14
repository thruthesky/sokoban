import 'package:flutter/material.dart';
import '../models/tile_type.dart';
import '../models/position.dart';
import '../models/direction.dart';
import '../game/game_state.dart';

/// 게임 보드 CustomPainter
class GameBoardPainter extends CustomPainter {
  final GameState state;
  final double tileSize;
  final Direction lastDirection;
  final bool isDarkMode;
  final Set<Position> deadlockedBoxes;

  GameBoardPainter({
    required this.state,
    required this.tileSize,
    this.lastDirection = Direction.down,
    this.isDarkMode = false,
    this.deadlockedBoxes = const {},
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (var r = 0; r < state.rows; r++) {
      for (var c = 0; c < state.cols; c++) {
        final rect = Rect.fromLTWH(
          c * tileSize,
          r * tileSize,
          tileSize,
          tileSize,
        );
        final pos = Position(r, c);

        // 1. 바닥 레이어
        _drawFloor(canvas, rect, state.floors[r][c], r, c);

        // 2. 목표 지점 표시
        if (state.isGoal(pos)) {
          _drawGoalMarker(canvas, rect);
        }

        // 3. 상자 그리기
        if (state.hasBox(pos)) {
          final onGoal = state.isGoal(pos);
          final isDeadlocked = deadlockedBoxes.contains(pos);
          _drawBox(canvas, rect, onGoal, isDeadlocked);
        }

        // 4. 플레이어 그리기
        if (pos == state.playerPos) {
          _drawPlayer(canvas, rect, lastDirection);
        }
      }
    }
  }

  /// 바닥 타일 그리기 — 체크무늬 패턴
  void _drawFloor(Canvas canvas, Rect rect, FloorType floor, int row, int col) {
    final paint = Paint();

    switch (floor) {
      case FloorType.empty:
        paint.color = isDarkMode
            ? const Color(0xFF1A1A1A)
            : const Color(0xFF2C2C2C);
        break;
      case FloorType.wall:
        paint.color = isDarkMode
            ? const Color(0xFF6B5B3E)
            : const Color(0xFF8B7355);
        break;
      case FloorType.floor:
      case FloorType.goal:
        final isEven = (row + col) % 2 == 0;
        if (isDarkMode) {
          paint.color = isEven
              ? const Color(0xFFB8A88A)
              : const Color(0xFFAE9E80);
        } else {
          paint.color = isEven
              ? const Color(0xFFD4C4A8)
              : const Color(0xFFCBBB9B);
        }
        break;
    }
    canvas.drawRect(rect, paint);

    // 벽 입체감 테두리
    if (floor == FloorType.wall) {
      final highlightPaint = Paint()
        ..color = isDarkMode
            ? const Color(0xFF8B7B5E)
            : const Color(0xFFA89370)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawLine(rect.topLeft, rect.topRight, highlightPaint);
      canvas.drawLine(rect.topLeft, rect.bottomLeft, highlightPaint);

      final shadowPaint = Paint()
        ..color = isDarkMode
            ? const Color(0xFF4A3D28)
            : const Color(0xFF5A4D35)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawLine(rect.bottomLeft, rect.bottomRight, shadowPaint);
      canvas.drawLine(rect.topRight, rect.bottomRight, shadowPaint);
    }
  }

  /// 목표 지점 마커 — 빨간 다이아몬드
  void _drawGoalMarker(Canvas canvas, Rect rect) {
    final center = rect.center;
    final size = tileSize * 0.2;

    // 외곽 글로우
    final glowPaint = Paint()
      ..color = const Color(0xFFE74C3C).withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;
    final glowPath = Path()
      ..moveTo(center.dx, center.dy - size * 1.4)
      ..lineTo(center.dx + size * 1.4, center.dy)
      ..lineTo(center.dx, center.dy + size * 1.4)
      ..lineTo(center.dx - size * 1.4, center.dy)
      ..close();
    canvas.drawPath(glowPath, glowPaint);

    // 내부 다이아몬드
    final paint = Paint()
      ..color = const Color(0xFFE74C3C)
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(center.dx, center.dy - size)
      ..lineTo(center.dx + size, center.dy)
      ..lineTo(center.dx, center.dy + size)
      ..lineTo(center.dx - size, center.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  /// 상자 그리기
  void _drawBox(Canvas canvas, Rect rect, bool onGoal, bool isDeadlocked) {
    final margin = tileSize * 0.1;
    final boxRect = rect.deflate(margin);

    // 목표 위 상자: 글로우 효과
    if (onGoal) {
      final glowPaint = Paint()
        ..color = const Color(0xFF2ECC71).withValues(alpha: 0.3)
        ..style = PaintingStyle.fill;
      final glowRect = rect.deflate(margin * 0.3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(glowRect, Radius.circular(tileSize * 0.15)),
        glowPaint,
      );
    }

    // 상자 배경색
    Color boxColor;
    Color lineColor;
    if (isDeadlocked) {
      boxColor = const Color(0xFFE74C3C); // 데드락: 빨강
      lineColor = const Color(0xFFC0392B);
    } else if (onGoal) {
      boxColor = const Color(0xFF2ECC71); // 목표 위: 초록
      lineColor = const Color(0xFF27AE60);
    } else {
      boxColor = const Color(0xFFE67E22); // 일반: 주황
      lineColor = const Color(0xFFD35400);
    }

    final paint = Paint()..color = boxColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(boxRect, Radius.circular(tileSize * 0.1)),
      paint,
    );

    // 상자 X 무늬
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(boxRect.topLeft, boxRect.bottomRight, linePaint);
    canvas.drawLine(boxRect.topRight, boxRect.bottomLeft, linePaint);

    // 목표 위 상자: 체크마크 오버레이
    if (onGoal) {
      final checkPaint = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final center = boxRect.center;
      final checkSize = tileSize * 0.12;
      final checkPath = Path()
        ..moveTo(center.dx - checkSize, center.dy)
        ..lineTo(center.dx - checkSize * 0.3, center.dy + checkSize * 0.7)
        ..lineTo(center.dx + checkSize, center.dy - checkSize * 0.5);
      canvas.drawPath(checkPath, checkPaint);
    }
  }

  /// 플레이어 그리기 — 방향에 따라 눈 위치 변경
  void _drawPlayer(Canvas canvas, Rect rect, Direction direction) {
    final center = rect.center;
    final radius = tileSize * 0.35;

    // 몸체
    final bodyPaint = Paint()..color = const Color(0xFF3498DB);
    canvas.drawCircle(center, radius, bodyPaint);

    // 눈 위치 계산
    final eyePaint = Paint()..color = Colors.white;
    final pupilPaint = Paint()..color = const Color(0xFF2C3E50);

    double leftEyeDx = center.dx - radius * 0.3;
    double leftEyeDy = center.dy - radius * 0.1;
    double rightEyeDx = center.dx + radius * 0.3;
    double rightEyeDy = center.dy - radius * 0.1;
    double pupilOffsetX = 0;
    double pupilOffsetY = 0;

    switch (direction) {
      case Direction.up:
        leftEyeDy = center.dy - radius * 0.25;
        rightEyeDy = center.dy - radius * 0.25;
        pupilOffsetY = -radius * 0.06;
        break;
      case Direction.down:
        leftEyeDy = center.dy + radius * 0.05;
        rightEyeDy = center.dy + radius * 0.05;
        pupilOffsetY = radius * 0.06;
        break;
      case Direction.left:
        leftEyeDx = center.dx - radius * 0.45;
        rightEyeDx = center.dx + radius * 0.1;
        pupilOffsetX = -radius * 0.06;
        break;
      case Direction.right:
        leftEyeDx = center.dx - radius * 0.1;
        rightEyeDx = center.dx + radius * 0.45;
        pupilOffsetX = radius * 0.06;
        break;
    }

    // 흰자
    final eyeRadius = radius * 0.15;
    canvas.drawCircle(Offset(leftEyeDx, leftEyeDy), eyeRadius, eyePaint);
    canvas.drawCircle(Offset(rightEyeDx, rightEyeDy), eyeRadius, eyePaint);

    // 눈동자
    final pupilRadius = radius * 0.08;
    canvas.drawCircle(
      Offset(leftEyeDx + pupilOffsetX, leftEyeDy + pupilOffsetY),
      pupilRadius,
      pupilPaint,
    );
    canvas.drawCircle(
      Offset(rightEyeDx + pupilOffsetX, rightEyeDy + pupilOffsetY),
      pupilRadius,
      pupilPaint,
    );
  }

  @override
  bool shouldRepaint(covariant GameBoardPainter oldDelegate) {
    return oldDelegate.state != state ||
        oldDelegate.lastDirection != lastDirection ||
        oldDelegate.isDarkMode != isDarkMode ||
        oldDelegate.deadlockedBoxes != deadlockedBoxes;
  }
}

/// 게임 보드 위젯 — 화면 크기에 맞춰 보드를 중앙 배치
class GameBoard extends StatelessWidget {
  final GameState state;
  final Direction lastDirection;
  final bool isDarkMode;
  final Set<Position> deadlockedBoxes;

  const GameBoard({
    super.key,
    required this.state,
    this.lastDirection = Direction.down,
    this.isDarkMode = false,
    this.deadlockedBoxes = const {},
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth - 32;
        final availableHeight = constraints.maxHeight - 32;

        final tileW = availableWidth / state.cols;
        final tileH = availableHeight / state.rows;
        final tileSize = tileW < tileH ? tileW : tileH;

        final boardWidth = tileSize * state.cols;
        final boardHeight = tileSize * state.rows;

        return Center(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Container(
              width: boardWidth,
              height: boardHeight,
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(2, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CustomPaint(
                  painter: GameBoardPainter(
                    state: state,
                    tileSize: tileSize,
                    lastDirection: lastDirection,
                    isDarkMode: isDarkMode,
                    deadlockedBoxes: deadlockedBoxes,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
