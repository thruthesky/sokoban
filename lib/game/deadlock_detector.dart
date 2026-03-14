import '../models/position.dart';
import '../models/direction.dart';
import 'game_state.dart';

/// 데드락 감지 유틸리티
class DeadlockDetector {
  /// 코너 데드락 감지
  /// 상자가 목표 지점이 아닌 코너에 놓였는지 확인
  static bool isCornerDeadlock(GameState state, Position pos) {
    if (state.isGoal(pos)) return false;

    final blockedUp = state.isWall(pos.move(Direction.up));
    final blockedDown = state.isWall(pos.move(Direction.down));
    final blockedLeft = state.isWall(pos.move(Direction.left));
    final blockedRight = state.isWall(pos.move(Direction.right));

    if (blockedUp && blockedLeft) return true;
    if (blockedUp && blockedRight) return true;
    if (blockedDown && blockedLeft) return true;
    if (blockedDown && blockedRight) return true;

    return false;
  }

  /// 벽변 데드락 감지
  static bool isWallLineDeadlock(GameState state, Position pos) {
    if (state.isGoal(pos)) return false;

    return _checkWallLine(state, pos, Direction.up, Direction.left, Direction.right) ||
        _checkWallLine(state, pos, Direction.down, Direction.left, Direction.right) ||
        _checkWallLine(state, pos, Direction.left, Direction.up, Direction.down) ||
        _checkWallLine(state, pos, Direction.right, Direction.up, Direction.down);
  }

  static bool _checkWallLine(
    GameState state,
    Position pos,
    Direction wallDir,
    Direction scanDir1,
    Direction scanDir2,
  ) {
    if (!state.isWall(pos.move(wallDir))) return false;

    final hasGoalOrOpening1 = _scanAlongWall(state, pos, wallDir, scanDir1);
    final hasGoalOrOpening2 = _scanAlongWall(state, pos, wallDir, scanDir2);

    return !hasGoalOrOpening1 && !hasGoalOrOpening2;
  }

  static bool _scanAlongWall(
    GameState state,
    Position start,
    Direction wallDir,
    Direction scanDir,
  ) {
    var current = start.move(scanDir);

    while (!state.isWall(current)) {
      if (state.isGoal(current)) return true;
      if (!state.isWall(current.move(wallDir))) return true;
      current = current.move(scanDir);
    }

    return false;
  }

  /// 전체 데드락 감지 — 데드락 상태의 상자 위치 Set 반환
  /// 코너 데드락만 감지 (벽변 데드락은 false positive가 많아 비활성화)
  static Set<Position> detectDeadlocks(GameState state) {
    final deadlocked = <Position>{};

    for (final boxPos in state.boxes) {
      if (state.isGoal(boxPos)) continue;

      if (isCornerDeadlock(state, boxPos)) {
        deadlocked.add(boxPos);
      }
    }

    return deadlocked;
  }

  /// 게임이 풀 수 없는 상태인지 확인
  static bool isUnsolvable(GameState state) {
    return detectDeadlocks(state).isNotEmpty;
  }
}
