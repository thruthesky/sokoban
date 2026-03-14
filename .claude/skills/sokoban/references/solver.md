# A* 자동 풀이기 레퍼런스

## 목차

1. [개요](#개요)
2. [풀이 전략](#풀이-전략)
3. [A* 알고리즘 구현](#a-알고리즘-구현)
4. [휴리스틱 함수](#휴리스틱-함수)
5. [상태 정규화](#상태-정규화)
6. [프리즈 데드락 감지](#프리즈-데드락-감지)
7. [터널 감지 최적화](#터널-감지-최적화)
8. [하한값 사전 계산](#하한값-사전-계산)
9. [Flutter 구현 가이드](#flutter-구현-가이드)

---

## 개요

sokoban-rs 엔진에서 분석한 A* 기반 자동 풀이기 설계.
소코반은 PSPACE-complete 문제이므로, 휴리스틱과 최적화가 핵심이다.

### 핵심 구성 요소

| 구성 요소 | 역할 | sokoban-rs 위치 |
|----------|------|----------------|
| Solver | A* 탐색 메인 루프 | `solve/solver.rs` |
| State | 탐색 상태 (플레이어+상자 위치+액션) | `solve/state.rs` |
| 휴리스틱 | 상태 평가 함수 | `solve/state.rs` |
| 하한값 | 목표까지 최소 비용 사전 계산 | `solve/solver.rs` |
| 데드락 감지 | 프리즈 데드락 재귀 감지 | `solve/state.rs` |
| 터널 감지 | 연속 푸시 최적화 | `solve/solver.rs` |

---

## 풀이 전략

sokoban-rs는 4가지 풀이 전략을 제공한다. 각 전략은 휴리스틱 가중치를 다르게 설정한다.

```dart
/// 풀이 전략 열거형
enum SolveStrategy {
  /// 속도 우선 — 빠르게 해답 찾기 (최적이 아닐 수 있음)
  fast,

  /// 균형 — 속도와 이동 수 균형
  mixed,

  /// 최소 이동 수 우선 (Push 수는 2순위)
  optimalMovePush,

  /// 최소 Push 수 우선 (이동 수는 2순위)
  optimalPushMove,
}
```

### 전략별 휴리스틱 가중치

```dart
/// 전략별 휴리스틱 계산
int calculateHeuristic(SolveStrategy strategy, int lowerBound, int moves, int pushes) {
  switch (strategy) {
    case SolveStrategy.fast:
      // 하한을 훨씬 중요시 → 빠르게 목표에 근접
      return lowerBound * 10000 + moves;

    case SolveStrategy.mixed:
      // 하한과 이동 수를 동등하게 고려
      return lowerBound + moves;

    case SolveStrategy.optimalMovePush:
      // 이동 수 최우선, Push 수 2순위, 하한 3순위
      return moves * 100000000 + pushes * 10000 + lowerBound;

    case SolveStrategy.optimalPushMove:
      // Push 수 최우선, 이동 수 2순위, 하한 3순위
      return pushes * 100000000 + moves * 10000 + lowerBound;
  }
}
```

**설계 의도**: 가중치의 자릿수 분리(10000, 100000000)로 우선순위를 명확히 구분한다.
Fast 전략은 하한값에 높은 가중치를 부여하여 목표에 가까운 상태를 먼저 탐색한다.

---

## A* 알고리즘 구현

### 핵심 데이터 구조

```dart
/// 풀이기 상태
class SolverState {
  final Position playerPos;
  final Set<Position> boxPositions;
  final List<SolveAction> actions; // Move/Push 구분된 액션 히스토리
  final int heuristic; // 낮을수록 우선 탐색

  /// 목표 도달 여부
  bool isSolved(Solver solver) {
    return boxPositions.containsAll(solver.goalPositions);
  }
}

/// 풀이 액션 (이동과 Push 구분)
enum SolveActionType { move, push }

class SolveAction {
  final SolveActionType type;
  final Direction direction;

  bool get isPush => type == SolveActionType.push;
  int get moves => 1; // 이동이든 Push든 1칸 이동
}

/// 풀이기 메인 클래스
class Solver {
  final List<List<FloorType>> floors;
  final Set<Position> goalPositions;
  final SolveStrategy strategy;
  final LowerBoundMethod lowerBoundMethod;

  // 사전 계산된 하한값 맵
  late final Map<Position, int> _lowerBounds;

  // 터널 위치 집합
  late final Set<(Position, Direction)> _tunnels;

  // 방문한 상태 (정규화된 해시)
  final Set<int> _visited = {};

  // A* 우선순위 큐 (최소 힙)
  final _heap = PriorityQueue<SolverState>(
    (a, b) => a.heuristic.compareTo(b.heuristic),
  );
}
```

### A* 탐색 루프

```dart
/// A* 탐색 메인 루프
/// 반환: 풀이 액션 리스트 (실패 시 null)
Future<List<SolveAction>?> solve({
  required Duration timeout,
  void Function(int statesExplored)? onProgress,
}) async {
  final stopwatch = Stopwatch()..start();

  // 초기 상태의 정규화 해시를 visited에 추가
  final initialState = _heap.first;
  _visited.add(initialState.normalizedHash(this));

  while (_heap.isNotEmpty) {
    // 타임아웃 체크
    if (stopwatch.elapsed >= timeout) return null;

    // 주기적으로 UI 업데이트 허용 (Flutter 비동기)
    if (_visited.length % 1000 == 0) {
      await Future.delayed(Duration.zero);
      onProgress?.call(_visited.length);
    }

    final state = _heap.removeFirst();

    // 목표 상태 확인
    if (state.isSolved(this)) {
      return state.actions;
    }

    // 후속 상태 생성 및 탐색
    for (final successor in state.successors(this)) {
      final hash = successor.normalizedHash(this);
      if (_visited.contains(hash)) continue; // 이미 방문
      _visited.add(hash);
      _heap.add(successor);
    }
  }

  return null; // 풀이 불가
}
```

### 후속 상태 생성

```dart
/// 현재 상태에서 가능한 모든 후속 상태 생성
/// 핵심: 플레이어가 아닌 "박스 Push" 관점으로 탐색
List<SolverState> successors(Solver solver) {
  final result = <SolverState>[];

  // 플레이어 도달 가능 영역 계산 (BFS)
  final reachable = _playerReachableArea(solver);

  // 모든 상자에 대해 모든 방향으로 Push 시도
  for (final boxPos in boxPositions) {
    for (final pushDir in Direction.values) {
      final newBoxPos = boxPos.move(pushDir);

      // 상자가 이동할 위치에 벽/다른 상자가 있으면 불가
      if (_isBlocked(newBoxPos, solver)) continue;

      // 플레이어가 상자 뒤에 올 수 있는지 확인
      final playerNeeded = boxPos.move(pushDir.opposite);
      if (_isBlocked(playerNeeded, solver)) continue;
      if (!reachable.contains(playerNeeded)) continue;

      // 프리즈 데드락 감지
      final newBoxPositions = Set<Position>.from(boxPositions)
        ..remove(boxPos)
        ..add(newBoxPos);

      if (!solver.goalPositions.contains(newBoxPos) &&
          isFreezeDeadlock(solver.floors, newBoxPos, newBoxPositions, {})) {
        continue; // 데드락 상태 건너뜀
      }

      // 플레이어 이동 경로 계산 (현재 위치 → 상자 뒤)
      final playerPath = _findPath(playerPos, playerNeeded, solver);
      if (playerPath == null) continue;

      // 액션 히스토리 구성
      final newActions = List<SolveAction>.from(actions);

      // 이동 경로의 각 단계를 Move 액션으로 추가
      for (int i = 0; i < playerPath.length - 1; i++) {
        final dir = Direction.fromDelta(
          playerPath[i + 1].row - playerPath[i].row,
          playerPath[i + 1].col - playerPath[i].col,
        );
        newActions.add(SolveAction(type: SolveActionType.move, direction: dir));
      }

      // Push 액션 추가
      newActions.add(SolveAction(type: SolveActionType.push, direction: pushDir));

      // 터널 건너뛰기 (연속 Push)
      var finalBoxPos = newBoxPos;
      while (solver.tunnels.contains((finalBoxPos.move(pushDir.opposite), pushDir))) {
        final nextBoxPos = finalBoxPos.move(pushDir);
        if (_isBlocked(nextBoxPos, solver)) break;
        finalBoxPos = nextBoxPos;
        newActions.add(SolveAction(type: SolveActionType.push, direction: pushDir));
      }

      if (finalBoxPos != newBoxPos) {
        newBoxPositions.remove(newBoxPos);
        newBoxPositions.add(finalBoxPos);
      }

      final newPlayerPos = finalBoxPos.move(pushDir.opposite);
      result.add(SolverState(
        playerPos: newPlayerPos,
        boxPositions: newBoxPositions,
        actions: newActions,
        heuristic: calculateHeuristic(
          solver.strategy,
          _lowerBound(newBoxPositions, solver),
          newActions.where((a) => true).length,
          newActions.where((a) => a.isPush).length,
        ),
      ));
    }
  }

  return result;
}
```

---

## 휴리스틱 함수

### 하한값 계산 방식

```dart
/// 하한값 계산 방법
enum LowerBoundMethod {
  /// 최소 Push 거리 — 각 상자에서 가장 가까운 목표까지의 Push 수 합
  minimumPush,

  /// 최소 이동 거리 — 각 상자에서 가장 가까운 목표까지의 이동 수 합 (기본값)
  minimumMove,

  /// 맨해튼 거리 — 단순 |dx| + |dy| 합 (가장 빠르지만 부정확)
  manhattanDistance,
}
```

### 맨해튼 거리 (가장 단순)

```dart
/// 맨해튼 거리 하한
int manhattanLowerBound(Set<Position> boxes, Set<Position> goals) {
  int total = 0;
  for (final box in boxes) {
    int minDist = 999999;
    for (final goal in goals) {
      final dist = (box.row - goal.row).abs() + (box.col - goal.col).abs();
      if (dist < minDist) minDist = dist;
    }
    total += minDist;
  }
  return total;
}
```

### 최소 이동 거리 (BFS 기반)

```dart
/// 각 목표에서 역 BFS로 모든 위치까지의 최단 이동 거리 사전 계산
Map<Position, int> computeMinimumMoveLowerBounds(
  List<List<FloorType>> floors,
  Set<Position> goals,
) {
  final bounds = <Position, int>{};

  for (final goal in goals) {
    // 목표에서 역 BFS
    final visited = <Position, int>{goal: 0};
    final queue = Queue<Position>()..add(goal);

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      final currentDist = visited[current]!;

      for (final dir in Direction.values) {
        final next = current.move(dir);
        if (visited.containsKey(next)) continue;
        if (_isWall(floors, next)) continue;

        visited[next] = currentDist + 1;
        queue.add(next);

        // 기존 최솟값과 비교하여 더 작으면 업데이트
        final existing = bounds[next];
        if (existing == null || currentDist + 1 < existing) {
          bounds[next] = currentDist + 1;
        }
      }
    }
  }

  return bounds;
}

/// 상자 집합의 하한값 계산
int lowerBound(Set<Position> boxes, Map<Position, int> bounds) {
  int total = 0;
  for (final box in boxes) {
    total += bounds[box] ?? 999999; // 도달 불가 위치는 매우 큰 값
  }
  return total;
}
```

---

## 상태 정규화

같은 상자 배치에서 플레이어가 도달 가능한 영역이 같으면 동일한 상태로 취급한다.

### 플레이어 도달 가능 영역

```dart
/// BFS로 플레이어가 도달 가능한 영역 계산 (상자는 벽으로 취급)
Set<Position> playerReachableArea(
  Position playerPos,
  List<List<FloorType>> floors,
  Set<Position> boxPositions,
) {
  final visited = <Position>{playerPos};
  final queue = Queue<Position>()..add(playerPos);

  while (queue.isNotEmpty) {
    final current = queue.removeFirst();
    for (final dir in Direction.values) {
      final next = current.move(dir);
      if (visited.contains(next)) continue;
      if (_isWall(floors, next)) continue;
      if (boxPositions.contains(next)) continue; // 상자는 벽으로 취급
      visited.add(next);
      queue.add(next);
    }
  }

  return visited;
}
```

### 정규화된 플레이어 위치

```dart
/// 도달 가능 영역의 앵커 포인트로 정규화
/// (가장 작은 row, col 좌표를 앵커로 사용)
Position normalizedPlayerPos(
  Position playerPos,
  List<List<FloorType>> floors,
  Set<Position> boxPositions,
) {
  final area = playerReachableArea(playerPos, floors, boxPositions);

  // 영역 내 가장 작은 (row, col) 좌표를 앵커로
  return area.reduce((a, b) {
    if (a.row != b.row) return a.row < b.row ? a : b;
    return a.col < b.col ? a : b;
  });
}

/// 정규화된 상태 해시
int normalizedHash(Solver solver) {
  final normPlayerPos = normalizedPlayerPos(playerPos, solver.floors, boxPositions);
  return Object.hash(normPlayerPos, Object.hashAll(boxPositions.toList()..sort()));
}
```

**설계 의도**: 플레이어가 같은 영역 안에 있으면 상자를 밀 수 있는 가능성이 동일하므로,
정규화로 중복 상태 탐색을 크게 줄인다.

---

## 프리즈 데드락 감지

sokoban-rs의 재귀적 프리즈 데드락 감지를 Dart로 변환.
2x2 패턴뿐 아니라 상자끼리 서로를 막는 모든 패턴을 감지한다.

```dart
/// 프리즈 데드락 감지 (재귀적)
/// 상자가 어떤 방향으로도 이동할 수 없는지 확인
/// visited: 재귀 순환 방지용
bool isFreezeDeadlock(
  List<List<FloorType>> floors,
  Position boxPos,
  Set<Position> allBoxes,
  Set<Position> visited,
) {
  // 이미 방문한 상자 (순환 참조 방지)
  if (visited.contains(boxPos)) return true;
  visited.add(boxPos);

  // 수직 방향으로 이동 가능한지 확인
  final blockedVertically = _isBlockedInAxis(
    floors, boxPos, allBoxes, visited,
    Direction.up, Direction.down,
  );

  // 수평 방향으로 이동 가능한지 확인
  final blockedHorizontally = _isBlockedInAxis(
    floors, boxPos, allBoxes, visited,
    Direction.left, Direction.right,
  );

  visited.remove(boxPos);

  // 수직 AND 수평 모두 막혀있으면 프리즈 데드락
  return blockedVertically && blockedHorizontally;
}

/// 특정 축(수직 또는 수평)에서 상자가 막혀있는지 확인
bool _isBlockedInAxis(
  List<List<FloorType>> floors,
  Position boxPos,
  Set<Position> allBoxes,
  Set<Position> visited,
  Direction dir1,
  Direction dir2,
) {
  final pos1 = boxPos.move(dir1);
  final pos2 = boxPos.move(dir2);

  // 한쪽이라도 벽이면 그 방향은 막힘
  final blocked1 = _isWall(floors, pos1) ||
      (allBoxes.contains(pos1) &&
          isFreezeDeadlock(floors, pos1, allBoxes, visited));

  final blocked2 = _isWall(floors, pos2) ||
      (allBoxes.contains(pos2) &&
          isFreezeDeadlock(floors, pos2, allBoxes, visited));

  // 양쪽 모두 막혀있어야 해당 축에서 이동 불가
  return blocked1 || blocked2;
  // 주의: 한쪽만 막혀도 해당 축에서는 이동 불가
  // (상자는 밀기만 가능하므로 반대편에서 밀 수 없다면 이동 불가)
}
```

**sokoban-rs와의 차이점**:
- sokoban-rs는 벽이 아닌 다른 상자가 있을 때 재귀적으로 그 상자의 프리즈 여부를 확인
- `visited` Set으로 상자 A→B→A 순환 참조를 방지
- 목표 위가 아닌 상자만 데드락으로 판정 (목표 위의 상자는 괜찮음)

---

## 터널 감지 최적화

터널은 상자가 한 방향으로만 밀 수 있는 좁은 통로다.
터널을 감지하면 연속 Push를 한 번에 처리하여 탐색 공간을 줄인다.

```dart
/// 터널 위치 사전 계산
/// 반환: (위치, 방향) 쌍의 집합 — 해당 위치에서 해당 방향으로 연속 Push 가능
Set<(Position, Direction)> detectTunnels(List<List<FloorType>> floors) {
  final tunnels = <(Position, Direction)>{};
  final rows = floors.length;
  final cols = floors[0].length;

  for (int r = 1; r < rows - 1; r++) {
    for (int c = 1; c < cols - 1; c++) {
      if (floors[r][c] == FloorType.wall) continue;
      final pos = Position(r, c);

      // 목표 위치는 터널이 아님 (상자가 멈춰야 하므로)
      if (floors[r][c] == FloorType.goal) continue;

      // 수평 터널: 위아래가 모두 벽
      if (_isWall(floors, pos.move(Direction.up)) &&
          _isWall(floors, pos.move(Direction.down))) {
        tunnels.add((pos, Direction.left));
        tunnels.add((pos, Direction.right));
      }

      // 수직 터널: 좌우가 모두 벽
      if (_isWall(floors, pos.move(Direction.left)) &&
          _isWall(floors, pos.move(Direction.right))) {
        tunnels.add((pos, Direction.up));
        tunnels.add((pos, Direction.down));
      }
    }
  }

  return tunnels;
}
```

**사용 예시**: 후속 상태 생성 시 터널 위치에서는 상자를 자동으로 끝까지 밀어서
중간 상태들을 건너뛴다. 이는 탐색 노드 수를 크게 줄인다.

---

## 하한값 사전 계산

### 최소 Push 하한 (역 BFS)

```dart
/// 각 목표에서 역방향으로 상자를 "당겨서" 최소 Push 수 계산
/// (실제로는 목표에서 시작하여 상자를 밀어내는 시뮬레이션)
Map<Position, int> computeMinimumPushLowerBounds(
  List<List<FloorType>> floors,
  Set<Position> goals,
) {
  final bounds = <Position, int>{};

  for (final goal in goals) {
    bounds[goal] = 0;

    // 목표 주변에서 시작 가능한 Pull 방향 찾기
    for (final pullDir in Direction.values) {
      final boxAfterPull = goal.move(pullDir);
      final playerAfterPull = boxAfterPull.move(pullDir);

      if (!_isWall(floors, boxAfterPull) && !_isWall(floors, playerAfterPull)) {
        _computeMinPushFrom(
          floors, goal, playerAfterPull, bounds, {},
        );
        break;
      }
    }
  }

  return bounds;
}

/// 역 BFS로 최소 Push 거리 계산
void _computeMinPushFrom(
  List<List<FloorType>> floors,
  Position goalPos,
  Position playerPos,
  Map<Position, int> bounds,
  Set<Position> visited,
) {
  final queue = Queue<(Position, Position, int)>()
    ..add((goalPos, playerPos, 0));

  while (queue.isNotEmpty) {
    final (boxPos, plPos, pushCount) = queue.removeFirst();
    final stateKey = Object.hash(boxPos, plPos);
    if (visited.contains(stateKey)) continue;
    visited.add(stateKey);

    // 최솟값 업데이트
    final existing = bounds[boxPos];
    if (existing == null || pushCount < existing) {
      bounds[boxPos] = pushCount;
    }

    // 역방향 Pull 시뮬레이션
    for (final pullDir in Direction.values) {
      final newBoxPos = boxPos.move(pullDir);
      final newPlayerPos = newBoxPos.move(pullDir);

      if (_isWall(floors, newBoxPos) || _isWall(floors, newPlayerPos)) continue;

      queue.add((newBoxPos, newPlayerPos, pushCount + 1));
    }
  }
}
```

---

## Flutter 구현 가이드

### 비동기 풀이 (UI 블로킹 방지)

```dart
/// Flutter에서 풀이기 사용 예시
class SolverWidget extends StatefulWidget {
  final GameState gameState;
  const SolverWidget({super.key, required this.gameState});

  @override
  State<SolverWidget> createState() => _SolverWidgetState();
}

class _SolverWidgetState extends State<SolverWidget> {
  bool _isSolving = false;
  int _statesExplored = 0;
  List<SolveAction>? _solution;

  Future<void> _startSolving() async {
    setState(() {
      _isSolving = true;
      _statesExplored = 0;
    });

    final solver = Solver(
      floors: widget.gameState.floors,
      goalPositions: widget.gameState.goals,
      strategy: SolveStrategy.fast,
      lowerBoundMethod: LowerBoundMethod.minimumMove,
    );

    // 초기 상태 설정
    solver.initialize(
      playerPos: widget.gameState.playerPos,
      boxPositions: widget.gameState.boxes,
    );

    final solution = await solver.solve(
      timeout: const Duration(seconds: 30),
      onProgress: (count) {
        setState(() => _statesExplored = count);
      },
    );

    setState(() {
      _isSolving = false;
      _solution = solution;
    });
  }

  /// 풀이를 게임에 적용 (자동 재생)
  Future<void> _playSolution(List<SolveAction> solution) async {
    for (final action in solution) {
      // 각 이동을 일정 간격으로 실행
      await Future.delayed(const Duration(milliseconds: 200));
      // 게임 상태에 action.direction 적용
    }
  }
}
```

### Isolate 사용 (무거운 풀이)

```dart
/// 대규모 레벨은 별도 Isolate에서 풀이
Future<List<SolveAction>?> solveInIsolate(GameState state) async {
  return await Isolate.run(() {
    final solver = Solver(
      floors: state.floors,
      goalPositions: state.goals,
      strategy: SolveStrategy.fast,
    );
    solver.initialize(
      playerPos: state.playerPos,
      boxPositions: state.boxes,
    );
    // Isolate 내에서는 동기 실행
    return solver.solveSync(timeout: const Duration(seconds: 60));
  });
}
```

### 풀이 통계

```dart
/// 풀이 결과 통계
class SolveResult {
  final List<SolveAction>? actions;
  final int statesExplored;
  final Duration elapsed;
  final bool timedOut;

  int get moves => actions?.length ?? 0;
  int get pushes => actions?.where((a) => a.isPush).length ?? 0;

  String get solutionString {
    if (actions == null) return '';
    return actions!.map((a) {
      final c = switch (a.direction) {
        Direction.up => 'u',
        Direction.down => 'd',
        Direction.left => 'l',
        Direction.right => 'r',
      };
      return a.isPush ? c.toUpperCase() : c;
    }).join();
  }
}
```

### LURD 표기법

sokoban-rs에서 사용하는 표준 풀이 표기:
- `u/d/l/r` — 이동 (Move)
- `U/D/L/R` — 밀기 (Push)
- 예: `rrUUlDDrruuLLdd` — 오른쪽2, 위Push2, 왼쪽, 아래Push2, ...

### 구현 우선순위

| 순서 | 기능 | 난이도 | 필수 여부 |
|------|------|--------|---------|
| 1 | 맨해튼 거리 하한 | 낮음 | 필수 |
| 2 | BFS 기반 최소 이동 하한 | 중간 | 권장 |
| 3 | 프리즈 데드락 감지 | 중간 | 권장 |
| 4 | 상태 정규화 | 중간 | 필수 |
| 5 | 터널 감지 | 높음 | 선택 |
| 6 | 최소 Push 하한 | 높음 | 선택 |
| 7 | Isolate 풀이 | 중간 | 권장 |
