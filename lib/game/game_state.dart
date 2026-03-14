import '../models/tile_type.dart';
import '../models/position.dart';
import '../models/direction.dart';
import '../models/game_action.dart';

/// 게임의 전체 상태를 불변 객체로 관리하는 클래스
class GameState {
  final List<List<FloorType>> floors;
  final Position playerPos;
  final Set<Position> boxes;
  final Set<Position> goals;
  final int rows;
  final int cols;
  final List<GameAction> actions; // 전체 액션 히스토리
  final List<GameAction> undoneActions; // Redo용 액션 히스토리

  const GameState({
    required this.floors,
    required this.playerPos,
    required this.boxes,
    required this.goals,
    required this.rows,
    required this.cols,
    this.actions = const [],
    this.undoneActions = const [],
  });

  /// 이동 횟수 (Move + Push)
  int get moveCount => actions.length;

  /// Push 횟수
  int get pushCount => actions.where((a) => a.isPush).length;

  /// 승리 판정: 모든 목표 지점에 상자가 있는지 확인
  bool get isCompleted => goals.every((goal) => boxes.contains(goal));

  /// 목표에 놓인 상자 개수
  int get boxesOnGoals =>
      goals.where((goal) => boxes.contains(goal)).length;

  /// 완성도 비율 (0.0 ~ 1.0)
  double get completionRate =>
      goals.isEmpty ? 1.0 : boxesOnGoals / goals.length;

  /// LURD 풀이 문자열
  String get solutionString {
    return actions.map((a) {
      final c = switch (a.direction) {
        Direction.up => 'u',
        Direction.down => 'd',
        Direction.left => 'l',
        Direction.right => 'r',
      };
      return a.isPush ? c.toUpperCase() : c;
    }).join();
  }

  /// 특정 위치가 벽인지 확인 (경계 밖과 empty도 벽으로 취급)
  bool isWall(Position pos) {
    if (pos.row < 0 || pos.row >= rows || pos.col < 0 || pos.col >= cols) {
      return true;
    }
    final floor = floors[pos.row][pos.col];
    return floor == FloorType.wall || floor == FloorType.empty;
  }

  /// 특정 위치에 상자가 있는지 확인
  bool hasBox(Position pos) => boxes.contains(pos);

  /// 특정 위치가 목표 지점인지 확인
  bool isGoal(Position pos) => goals.contains(pos);

  /// 불변 복사 패턴
  GameState copyWith({
    List<List<FloorType>>? floors,
    Position? playerPos,
    Set<Position>? boxes,
    Set<Position>? goals,
    int? rows,
    int? cols,
    List<GameAction>? actions,
    List<GameAction>? undoneActions,
  }) {
    return GameState(
      floors: floors ?? this.floors,
      playerPos: playerPos ?? this.playerPos,
      boxes: boxes ?? this.boxes,
      goals: goals ?? this.goals,
      rows: rows ?? this.rows,
      cols: cols ?? this.cols,
      actions: actions ?? this.actions,
      undoneActions: undoneActions ?? this.undoneActions,
    );
  }

  /// 주어진 방향으로 이동 시도. 이동 불가 시 null 반환.
  GameState? tryMove(Direction dir) {
    final newPlayerPos = playerPos.move(dir);

    // 벽으로 이동 불가
    if (isWall(newPlayerPos)) return null;

    // 상자가 있는 경우
    if (hasBox(newPlayerPos)) {
      final newBoxPos = newPlayerPos.move(dir);

      // 상자 앞에 벽이나 다른 상자가 있으면 밀 수 없음
      if (isWall(newBoxPos) || hasBox(newBoxPos)) return null;

      // 상자 밀기 성공 (Push 액션)
      final newBoxes = Set<Position>.from(boxes)
        ..remove(newPlayerPos)
        ..add(newBoxPos);

      return copyWith(
        playerPos: newPlayerPos,
        boxes: newBoxes,
        actions: [...actions, GameAction(ActionType.push, dir)],
        undoneActions: [], // Redo 히스토리 초기화
      );
    }

    // 빈 공간으로 이동 (Move 액션)
    return copyWith(
      playerPos: newPlayerPos,
      actions: [...actions, GameAction(ActionType.move, dir)],
      undoneActions: [],
    );
  }

  /// Move 1칸 Undo — 마지막 1칸 이동을 되돌림
  GameState? undoMove() {
    if (actions.isEmpty) return null;

    final lastAction = actions.last;
    final newActions = List<GameAction>.from(actions)..removeLast();
    final newUndone = [...undoneActions, lastAction];

    final prevPlayerPos = playerPos.move(lastAction.direction.opposite);

    if (lastAction.isPush) {
      // Push였으면 상자도 원래 위치로
      final boxCurrentPos = playerPos.move(lastAction.direction);
      final newBoxes = Set<Position>.from(boxes)
        ..remove(boxCurrentPos)
        ..add(playerPos);

      return copyWith(
        playerPos: prevPlayerPos,
        boxes: newBoxes,
        actions: newActions,
        undoneActions: newUndone,
      );
    }

    return copyWith(
      playerPos: prevPlayerPos,
      actions: newActions,
      undoneActions: newUndone,
    );
  }

  /// Redo — 마지막으로 되돌린 액션을 다시 실행
  GameState? redoMove() {
    if (undoneActions.isEmpty) return null;

    final action = undoneActions.last;
    final savedUndone = List<GameAction>.from(undoneActions)..removeLast();

    final newState = tryMove(action.direction);
    if (newState == null) return null;

    return newState.copyWith(undoneActions: savedUndone);
  }
}
