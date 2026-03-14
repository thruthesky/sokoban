# 자동 이동 레퍼런스

## 목차

1. [개요](#개요)
2. [플레이어 자동 이동](#플레이어-자동-이동)
3. [박스 Push 경로 계산](#박스-push-경로-계산)
4. [상태 머신 통합](#상태-머신-통합)
5. [Flutter UI 구현](#flutter-ui-구현)

---

## 개요

sokoban-rs 엔진에서 분석한 자동 이동/자동 푸시 시스템.
플레이어가 화면을 탭하면 BFS로 최단 경로를 찾아 자동으로 이동하거나,
상자를 탭하면 해당 상자를 밀 수 있는 모든 경로를 계산한다.

### 핵심 모드

| 모드 | 트리거 | 동작 |
|------|--------|------|
| 플레이어 이동 | 빈 바닥 탭 | 플레이어를 해당 위치로 BFS 최단 경로 이동 |
| 박스 선택 | 상자 탭 | 상자를 밀 수 있는 모든 목적지를 하이라이트 |
| 박스 이동 | 하이라이트된 위치 탭 | 플레이어를 적절한 위치로 이동 후 상자 Push |

---

## 플레이어 자동 이동

### BFS 경로 탐색

```dart
/// 플레이어 현재 위치에서 목표 위치까지의 최단 경로 계산
/// 상자와 벽은 장애물로 취급
/// 반환: 경로 위치 리스트 (시작 포함, 도달 불가 시 null)
List<Position>? findPlayerPath(
  GameState state,
  Position target,
) {
  if (state.playerPos == target) return [target];
  if (state.isWall(target) || state.hasBox(target)) return null;

  final visited = <Position, Position?>{state.playerPos: null};
  final queue = Queue<Position>()..add(state.playerPos);

  while (queue.isNotEmpty) {
    final current = queue.removeFirst();

    for (final dir in Direction.values) {
      final next = current.move(dir);
      if (visited.containsKey(next)) continue;
      if (state.isWall(next) || state.hasBox(next)) continue;

      visited[next] = current;

      if (next == target) {
        // 경로 역추적
        final path = <Position>[next];
        var pos = next;
        while (visited[pos] != null) {
          pos = visited[pos]!;
          path.add(pos);
        }
        return path.reversed.toList();
      }

      queue.add(next);
    }
  }

  return null; // 도달 불가
}

/// 경로를 방향 리스트로 변환
List<Direction> pathToDirections(List<Position> path) {
  final directions = <Direction>[];
  for (int i = 0; i < path.length - 1; i++) {
    final dr = path[i + 1].row - path[i].row;
    final dc = path[i + 1].col - path[i].col;
    directions.add(Direction.fromDelta(dr, dc));
  }
  return directions;
}
```

### 자동 이동 실행

```dart
/// 플레이어를 목표 위치로 자동 이동 (게임 상태 업데이트)
/// 이동 큐에 방향을 추가하여 부드럽게 실행
void autoMovePlayer(
  Position target,
  GameState state,
  List<GameState> history,
  Queue<Direction> moveQueue,
) {
  final path = findPlayerPath(state, target);
  if (path == null) return; // 도달 불가

  final directions = pathToDirections(path);
  moveQueue.addAll(directions);
}
```

---

## 박스 Push 경로 계산

sokoban-rs의 `box_pushable_paths_with_positions` 함수를 Dart로 변환.
상자를 선택했을 때, 밀어서 도달할 수 있는 모든 위치와 경로를 계산한다.

### PushState 정의

```dart
/// 박스 Push 상태 (위치 + 마지막 Push 방향)
class PushState {
  final Position boxPosition;
  final Direction pushDirection;

  const PushState(this.boxPosition, this.pushDirection);

  @override
  bool operator ==(Object other) =>
      other is PushState &&
      boxPosition == other.boxPosition &&
      pushDirection == other.pushDirection;

  @override
  int get hashCode => Object.hash(boxPosition, pushDirection);
}
```

### 박스 Push 가능 경로 계산

```dart
/// 특정 상자를 밀어서 도달할 수 있는 모든 경로 계산
/// 반환: PushState → 경로 (상자가 지나가는 위치 리스트) 맵
Map<PushState, List<Position>> boxPushablePaths(
  GameState state,
  Position boxPosition,
) {
  final paths = <PushState, List<Position>>{};
  final queue = Queue<PushState>();

  // 현재 상자 위치에서 밀기 가능한 초기 방향 찾기
  final allBoxes = state.boxes;
  final playerReachable = _computeReachable(
    state, state.playerPos, allBoxes,
  );

  for (final pushDir in Direction.values) {
    // 플레이어가 상자 뒤에 올 수 있는지 확인
    final playerNeeded = boxPosition.move(pushDir.opposite);
    if (state.isWall(playerNeeded)) continue;
    if (!playerReachable.contains(playerNeeded)) continue;

    final initialState = PushState(boxPosition, pushDir);
    paths[initialState] = [boxPosition];
    queue.add(initialState);
  }

  // BFS로 모든 Push 경로 탐색
  while (queue.isNotEmpty) {
    final current = queue.removeFirst();

    // 현재 상자 위치에서의 상자 배치
    final currentBoxes = Set<Position>.from(allBoxes)
      ..remove(boxPosition)
      ..add(current.boxPosition);

    // 플레이어가 상자를 밀기 위해 있어야 할 위치
    final playerPos = current.boxPosition.move(current.pushDirection.opposite);

    // 플레이어 도달 가능 영역 (현재 상자 배치 기준)
    final reachable = _computeReachable(state, playerPos, currentBoxes);

    // 다음 Push 방향 탐색
    for (final nextPushDir in Direction.values) {
      final newBoxPos = current.boxPosition.move(nextPushDir);

      // 벽이나 다른 상자 체크
      if (state.isWall(newBoxPos)) continue;
      if (currentBoxes.contains(newBoxPos)) continue;

      // 플레이어가 밀기 위한 위치에 도달 가능한지
      final nextPlayerNeeded = current.boxPosition.move(nextPushDir.opposite);
      if (state.isWall(nextPlayerNeeded)) continue;
      if (!reachable.contains(nextPlayerNeeded)) continue;

      final nextState = PushState(newBoxPos, nextPushDir);
      if (paths.containsKey(nextState)) continue; // 이미 방문

      // 경로 기록
      final newPath = List<Position>.from(paths[current]!)..add(newBoxPos);
      paths[nextState] = newPath;
      queue.add(nextState);
    }
  }

  // 시작 위치와 같은 경로 제거
  paths.removeWhere((state, _) => state.boxPosition == boxPosition);

  return paths;
}

/// BFS 도달 가능 영역
Set<Position> _computeReachable(
  GameState state,
  Position start,
  Set<Position> boxes,
) {
  final visited = <Position>{start};
  final queue = Queue<Position>()..add(start);

  while (queue.isNotEmpty) {
    final current = queue.removeFirst();
    for (final dir in Direction.values) {
      final next = current.move(dir);
      if (visited.contains(next)) continue;
      if (state.isWall(next) || boxes.contains(next)) continue;
      visited.add(next);
      queue.add(next);
    }
  }

  return visited;
}
```

### 최단 Push 경로 선택

```dart
/// 특정 목표 위치로 상자를 밀기 위한 최단 경로 선택
List<Position>? shortestPushPath(
  Map<PushState, List<Position>> paths,
  Position targetPosition,
) {
  List<Position>? shortest;

  for (final entry in paths.entries) {
    if (entry.key.boxPosition != targetPosition) continue;
    if (shortest == null || entry.value.length < shortest.length) {
      shortest = entry.value;
    }
  }

  return shortest;
}
```

---

## 상태 머신 통합

sokoban-rs의 상태 머신(Main, AutoSolve, AutoMove)을 Flutter에 적용.

### 앱 상태 정의

```dart
/// 게임 화면의 상태 모드
enum GameMode {
  /// 일반 플레이 모드 — 직접 이동
  playing,

  /// 자동 이동 모드 — 탭으로 이동
  autoMove,

  /// 박스 선택 모드 — 상자를 탭하여 Push 경로 표시
  boxSelect,

  /// 자동 풀이 모드 — A* 풀이 재생 중
  autoSolve,
}

/// 자동 이동 상태
class AutoMoveState {
  final GameMode mode;
  final Position? selectedBox; // 선택된 상자 위치
  final Map<PushState, List<Position>>? pushPaths; // Push 가능 경로
  final Set<Position>? highlightedPositions; // 하이라이트할 위치

  const AutoMoveState({
    this.mode = GameMode.playing,
    this.selectedBox,
    this.pushPaths,
    this.highlightedPositions,
  });
}
```

### 탭 처리 로직

```dart
/// 화면 탭 처리
void _handleTap(Position tapPosition) {
  switch (_autoMoveState.mode) {
    case GameMode.playing:
    case GameMode.autoMove:
      if (_currentState.hasBox(tapPosition)) {
        // 상자 탭 → 박스 선택 모드
        final paths = boxPushablePaths(_currentState, tapPosition);
        final highlights = paths.keys.map((s) => s.boxPosition).toSet();

        setState(() {
          _autoMoveState = AutoMoveState(
            mode: GameMode.boxSelect,
            selectedBox: tapPosition,
            pushPaths: paths,
            highlightedPositions: highlights,
          );
        });
      } else if (!_currentState.isWall(tapPosition)) {
        // 빈 바닥 탭 → 플레이어 자동 이동
        autoMovePlayer(tapPosition, _currentState, _history, _moveQueue);
      }
      break;

    case GameMode.boxSelect:
      if (_autoMoveState.highlightedPositions?.contains(tapPosition) ?? false) {
        // 하이라이트된 위치 탭 → 상자 Push 실행
        _executePushToTarget(tapPosition);
      } else if (_currentState.hasBox(tapPosition) &&
                 tapPosition != _autoMoveState.selectedBox) {
        // 다른 상자 탭 → 새로운 상자 선택
        final paths = boxPushablePaths(_currentState, tapPosition);
        final highlights = paths.keys.map((s) => s.boxPosition).toSet();
        setState(() {
          _autoMoveState = AutoMoveState(
            mode: GameMode.boxSelect,
            selectedBox: tapPosition,
            pushPaths: paths,
            highlightedPositions: highlights,
          );
        });
      } else {
        // 그 외 → 선택 해제
        setState(() {
          _autoMoveState = const AutoMoveState(mode: GameMode.playing);
        });
      }
      break;

    case GameMode.autoSolve:
      // 풀이 중에는 탭 무시
      break;
  }
}

/// 상자를 목표 위치로 Push 실행
void _executePushToTarget(Position target) {
  final path = shortestPushPath(_autoMoveState.pushPaths!, target);
  if (path == null) return;

  // 경로의 각 Push 단계를 실행
  for (int i = 0; i < path.length - 1; i++) {
    final boxPos = path[i];
    final nextBoxPos = path[i + 1];
    final pushDir = Direction.fromDelta(
      nextBoxPos.row - boxPos.row,
      nextBoxPos.col - boxPos.col,
    );

    // 1. 플레이어를 상자 뒤로 이동
    final playerNeeded = boxPos.move(pushDir.opposite);
    autoMovePlayer(playerNeeded, _currentState, _history, _moveQueue);

    // 2. Push 방향으로 이동 (상자 밀기)
    _moveQueue.add(pushDir);
  }

  setState(() {
    _autoMoveState = const AutoMoveState(mode: GameMode.playing);
  });
}
```

---

## Flutter UI 구현

### Push 가능 위치 하이라이트

```dart
/// 박스 선택 모드에서 Push 가능 위치를 반투명 색상으로 표시
void _drawHighlights(
  Canvas canvas,
  double tileSize,
  Set<Position> highlights,
  Position selectedBox,
) {
  // 선택된 상자 강조
  final selectedPaint = Paint()
    ..color = const Color(0xFF3498DB).withValues(alpha: 0.4)
    ..style = PaintingStyle.fill;

  final selectedRect = Rect.fromLTWH(
    selectedBox.col * tileSize,
    selectedBox.row * tileSize,
    tileSize,
    tileSize,
  );
  canvas.drawRect(selectedRect, selectedPaint);

  // Push 가능 목적지 표시
  final highlightPaint = Paint()
    ..color = const Color(0xFF2ECC71).withValues(alpha: 0.3)
    ..style = PaintingStyle.fill;

  for (final pos in highlights) {
    final rect = Rect.fromLTWH(
      pos.col * tileSize,
      pos.row * tileSize,
      tileSize,
      tileSize,
    );
    canvas.drawRect(rect, highlightPaint);

    // 점선 테두리
    final borderPaint = Paint()
      ..color = const Color(0xFF2ECC71).withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRect(rect.deflate(2), borderPaint);
  }
}
```

### 이동 큐 기반 애니메이션

sokoban-rs의 입력 버퍼링 시스템을 Flutter에 적용.

```dart
/// 이동 큐 — 방향을 큐에 넣으면 타이머가 순차 실행
class MoveQueue {
  final Queue<Direction> _directions = Queue();
  Timer? _timer;
  final Duration moveInterval;
  final void Function(Direction) onMove;

  MoveQueue({
    this.moveInterval = const Duration(milliseconds: 100),
    required this.onMove,
  });

  bool get isEmpty => _directions.isEmpty;
  bool get isNotEmpty => _directions.isNotEmpty;

  void add(Direction dir) {
    _directions.add(dir);
    _startProcessing();
  }

  void addAll(Iterable<Direction> dirs) {
    _directions.addAll(dirs);
    _startProcessing();
  }

  void clear() {
    _directions.clear();
    _timer?.cancel();
    _timer = null;
  }

  void _startProcessing() {
    if (_timer != null) return; // 이미 처리 중
    _processNext();
  }

  void _processNext() {
    if (_directions.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }

    final dir = _directions.removeFirst();
    onMove(dir);

    _timer = Timer(moveInterval, _processNext);
  }

  void dispose() {
    _timer?.cancel();
  }
}
```

### Direction 확장

```dart
extension DirectionExtension on Direction {
  /// 반대 방향
  Direction get opposite => switch (this) {
    Direction.up => Direction.down,
    Direction.down => Direction.up,
    Direction.left => Direction.right,
    Direction.right => Direction.left,
  };

  /// 델타 값으로부터 Direction 생성
  static Direction fromDelta(int dRow, int dCol) {
    if (dRow == -1) return Direction.up;
    if (dRow == 1) return Direction.down;
    if (dCol == -1) return Direction.left;
    return Direction.right;
  }
}
```
