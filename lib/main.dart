import 'package:flutter/material.dart';
import 'data/levels.dart';
import 'game/level_parser.dart';
import 'game/deadlock_detector.dart';
import 'models/direction.dart';
import 'widgets/level_select.dart';

void main() {
  // 앱 시작 시 모든 레벨 파싱 및 게임 로직 검증
  _validateAllLevels();
  runApp(const SokobanApp());
}

/// 모든 레벨 데이터 및 게임 로직 검증
void _validateAllLevels() {
  debugPrint('=== Sokoban 레벨 검증 시작 ===');

  for (int i = 0; i < defaultLevels.length; i++) {
    try {
      final state = LevelParser.parse(defaultLevels[i]);
      debugPrint(
        '레벨 ${i + 1}: OK '
        '(${state.rows}x${state.cols}, '
        '상자: ${state.boxes.length}, '
        '목표: ${state.goals.length}, '
        '플레이어: ${state.playerPos})',
      );

      // 이동 테스트: 4방향 모두 시도
      for (final dir in Direction.values) {
        final newState = state.tryMove(dir);
        if (newState != null) {
          // Move/Push 구분 확인
          final action = newState.actions.last;
          final typeStr = action.isPush ? 'Push' : 'Move';
          debugPrint('  ${dir.name}: $typeStr → ${newState.playerPos}');
        }
      }

      // 데드락 감지 테스트
      final deadlocks = DeadlockDetector.detectDeadlocks(state);
      if (deadlocks.isNotEmpty) {
        debugPrint('  초기 데드락 상자: $deadlocks');
      }

      debugPrint('  완성도: ${(state.completionRate * 100).toStringAsFixed(0)}%');
    } catch (e) {
      debugPrint('레벨 ${i + 1}: 실패 - $e');
    }
  }

  _testUndoRedo();
  _testLevel2Clear();
  _testEdgeCases();

  debugPrint('=== Sokoban 레벨 검증 완료 ===');
}

/// Undo/Redo 테스트
void _testUndoRedo() {
  debugPrint('\n--- Undo/Redo 테스트 ---');

  final state = LevelParser.parse(defaultLevels[1]);
  debugPrint('초기: 플레이어=${state.playerPos}');

  // 왼쪽 → 상자 밀기 (Push)
  final s1 = state.tryMove(Direction.left)!;
  debugPrint('왼쪽(Push): 플레이어=${s1.playerPos}, 상자=${s1.boxes}, LURD=${s1.solutionString}');

  // 아래로 이동 (Move)
  final s2 = s1.tryMove(Direction.down)!;
  debugPrint('아래(Move): 플레이어=${s2.playerPos}, LURD=${s2.solutionString}');

  // Undo 1칸 → 아래 이동 취소
  final u1 = s2.undoMove()!;
  debugPrint('Undo 1: 플레이어=${u1.playerPos}, LURD=${u1.solutionString}');
  assert(u1.playerPos == s1.playerPos, 'Undo 1 실패: 위치 불일치');

  // Redo → 아래 이동 복원
  final r1 = u1.redoMove()!;
  debugPrint('Redo 1: 플레이어=${r1.playerPos}, LURD=${r1.solutionString}');
  assert(r1.playerPos == s2.playerPos, 'Redo 1 실패: 위치 불일치');

  // Undo 2칸 → Push까지 취소
  final u2 = r1.undoMove()!;
  final u3 = u2.undoMove()!;
  debugPrint('Undo 2: 플레이어=${u3.playerPos}');
  assert(u3.playerPos == state.playerPos, 'Undo 2 실패: 초기 위치와 불일치');
  assert(u3.boxes.length == state.boxes.length && u3.boxes.containsAll(state.boxes), 'Undo 2 실패: 상자 위치 불일치');

  debugPrint('Undo/Redo 테스트 통과!');
  debugPrint('--- Undo/Redo 테스트 완료 ---\n');
}

/// 레벨 2 클리어 시뮬레이션
void _testLevel2Clear() {
  debugPrint('\n--- 레벨 2 클리어 시뮬레이션 ---');
  // 레벨 2:
  // #####
  // #   #
  // # $@#     ← 플레이어(2,3), 상자(2,2)
  // # . #     ← 목표(3,2)
  // #####
  //
  // 풀이: 상자를 왼쪽으로 밀고(불가 - 벽), 아래로 밀어야 함
  // 1. 왼쪽(Push): 상자 (2,2)→(2,1), 플레이어 (2,3)→(2,2)
  // 2. 아래(Move): 플레이어 (2,2)→(3,2) — 안됨, 상자 없으므로 Move
  // 전략: 상자를 아래로 밀어야 함 → 상자 위로 가야 함
  // 1. up: 플레이어 (2,3)→(1,3) Move
  // 2. left: 플레이어 (1,3)→(1,2) Move
  // 3. down: 플레이어 (1,2)→(2,2) — 상자 있음! Push → 상자 (2,2)→(3,2)
  // 3번에서 목표(3,2)에 상자가 도착 → 클리어!

  var s = LevelParser.parse(defaultLevels[1]);
  debugPrint('초기: 플레이어=${s.playerPos}, 상자=${s.boxes}, 목표=${s.goals}');

  s = s.tryMove(Direction.up)!;
  debugPrint('1. up(Move): 플레이어=${s.playerPos}');

  s = s.tryMove(Direction.left)!;
  debugPrint('2. left(Move): 플레이어=${s.playerPos}');

  s = s.tryMove(Direction.down)!;
  debugPrint('3. down(Push): 플레이어=${s.playerPos}, 상자=${s.boxes}');

  debugPrint('클리어 여부: ${s.isCompleted}');
  debugPrint('LURD: ${s.solutionString}');
  debugPrint('이동수: ${s.moveCount}, Push수: ${s.pushCount}');
  assert(s.isCompleted, '레벨 2 클리어 실패!');

  debugPrint('레벨 2 클리어 시뮬레이션 통과!');
  debugPrint('--- 레벨 2 클리어 시뮬레이션 완료 ---\n');
}

/// 엣지 케이스 테스트
void _testEdgeCases() {
  debugPrint('\n--- 엣지 케이스 테스트 ---');

  // 1. 벽으로 이동 불가
  final state = LevelParser.parse(defaultLevels[1]);
  final wallMove = state.tryMove(Direction.right); // 오른쪽은 벽
  assert(wallMove == null, '벽으로 이동이 가능하면 안 됨');
  debugPrint('1. 벽 충돌 차단: OK');

  // 2. 상자를 벽 쪽으로 밀 수 없음
  // 레벨 2에서 상자(2,2)를 왼쪽으로 밀면 (2,1)로 이동
  final s1 = state.tryMove(Direction.left)!; // Push → 상자 (2,1)
  // 상자(2,1)을 다시 왼쪽으로 밀려면 플레이어가 (2,2)에서 왼쪽 → (2,1)은 상자
  // 상자(2,1) 왼쪽은 (2,0) = 벽 → 밀 수 없음
  final cantPush = s1.tryMove(Direction.left);
  assert(cantPush == null, '벽 쪽으로 상자 밀기가 가능하면 안 됨');
  debugPrint('2. 벽 쪽 상자 밀기 차단: OK');

  // 3. 데드락 감지 테스트
  // 레벨 2에서 상자를 왼쪽으로 밀면 (2,1) → 코너 데드락 (위=벽, 왼쪽=벽)
  final deadlocks = DeadlockDetector.detectDeadlocks(s1);
  assert(deadlocks.isNotEmpty, '코너 데드락이 감지되어야 함');
  debugPrint('3. 코너 데드락 감지: OK (데드락 상자: $deadlocks)');

  // 4. Move와 Push 액션 구분
  final s2 = state.tryMove(Direction.up)!; // Move
  assert(s2.actions.last.isMove, 'Move 액션이어야 함');
  assert(!s2.actions.last.isPush, 'Push 액션이면 안 됨');
  final s3 = state.tryMove(Direction.left)!; // Push
  assert(s3.actions.last.isPush, 'Push 액션이어야 함');
  debugPrint('4. Move/Push 액션 구분: OK');

  // 5. LURD 문자열 검증
  var s = LevelParser.parse(defaultLevels[1]);
  s = s.tryMove(Direction.up)!;
  s = s.tryMove(Direction.left)!;
  s = s.tryMove(Direction.down)!; // Push
  assert(s.solutionString == 'ulD', 'LURD 문자열이 "ulD"여야 함 (실제: ${s.solutionString})');
  debugPrint('5. LURD 문자열: OK (${s.solutionString})');

  // 6. Restart 테스트 (초기 상태 복원)
  final initial = LevelParser.parse(defaultLevels[0]);
  var moved = initial.tryMove(Direction.up)!;
  moved = moved.tryMove(Direction.up)!;
  // 초기 상태와 비교 — playerPos가 다르고, actions가 있음
  assert(moved.playerPos != initial.playerPos, '이동 후 위치가 달라야 함');
  assert(moved.moveCount == 2, '이동 횟수가 2여야 함');
  // 초기 상태는 변하지 않음 (불변 객체)
  assert(initial.moveCount == 0, '초기 상태의 이동 횟수는 0이어야 함');
  debugPrint('6. 불변 상태 보장: OK');

  // 7. completionRate 테스트
  assert(initial.completionRate >= 0.0 && initial.completionRate <= 1.0,
      '완성도가 0~1 범위여야 함');
  debugPrint('7. 완성도 범위: OK (${(initial.completionRate * 100).toStringAsFixed(0)}%)');

  debugPrint('엣지 케이스 테스트 모두 통과!');
  debugPrint('--- 엣지 케이스 테스트 완료 ---\n');
}

class SokobanApp extends StatelessWidget {
  const SokobanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sokoban',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3498DB)),
        useMaterial3: true,
      ),
      darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3498DB),
          brightness: Brightness.dark,
        ),
      ),
      home: const LevelSelectScreen(),
    );
  }
}
