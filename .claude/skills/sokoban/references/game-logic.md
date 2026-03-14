# 게임 로직 레퍼런스

## 목차

1. [모델 정의](#모델-정의)
2. [엔진 분석 기반 설계 비교](#엔진-분석-기반-설계-비교)
3. [GameState 구현](#gamestate-구현)
4. [이동 알고리즘](#이동-알고리즘)
5. [데드락 감지](#데드락-감지)
6. [Undo 구현](#undo-구현)

---

## 모델 정의

### TileType (타일 타입)

맵을 구성하는 기본 타일 종류. 바닥 레이어와 오브젝트 레이어를 분리하여 관리한다.

```dart
/// 바닥 타일 타입 (고정 레이어)
enum FloorType {
  empty,  // 빈 공간 (맵 외부)
  wall,   // 벽 - 이동 불가
  floor,  // 바닥 - 이동 가능
  goal,   // 목표 지점 - 상자를 놓아야 하는 위치
}

/// 오브젝트 타입 (이동 가능 레이어)
enum ObjectType {
  none,    // 오브젝트 없음
  player,  // 플레이어
  box,     // 상자
}
```

**설계 의도**: 바닥과 오브젝트를 분리하면 "목표 위의 상자", "목표 위의 플레이어" 등의
복합 상태를 별도 타일 타입 없이 자연스럽게 표현할 수 있다.

### Position (좌표)

```dart
/// 격자 좌표를 나타내는 불변 클래스
class Position {
  final int row;
  final int col;

  const Position(this.row, this.col);

  /// 주어진 방향으로 이동한 새 좌표 반환
  Position move(Direction dir) {
    return Position(row + dir.dRow, col + dir.dCol);
  }

  @override
  bool operator ==(Object other) =>
      other is Position && row == other.row && col == other.col;

  @override
  int get hashCode => Object.hash(row, col);
}
```

### Direction (방향)

```dart
/// 이동 방향 (상하좌우)
enum Direction {
  up(-1, 0),
  down(1, 0),
  left(0, -1),
  right(0, 1);

  final int dRow;
  final int dCol;

  const Direction(this.dRow, this.dCol);
}
```

---

## 엔진 분석 기반 설계 비교

Sokoban-Engine(ref/Sokoban-Engine/) 오픈소스를 CoT/ToT 정밀 분석한 결과,
엔진의 단일 레이어 + Last Tile 패턴과 우리의 2레이어 분리 설계의 차이를 정리한다.

### 엔진의 단일 레이어 설계

엔진은 하나의 2D 배열(`level[][]`)에 모든 엔티티를 저장한다.

```
타일 종류: floor, wall, box, boxOnGoal, goal, player
```

**문제점**: 플레이어가 goal 위에 서 있으면 원래 타일 정보(goal)가 사라진다.
이를 해결하기 위해 Last Tile 패턴을 도입한다.

#### Last Tile 패턴

```
playerLastTile: 플레이어가 떠난 칸의 원래 타일 (floor 또는 goal)
boxesLastTiles[boxId]: 각 상자가 놓여있던 칸의 원래 타일
```

엔진은 엔티티가 이동할 때마다 "이전에 있던 칸의 원래 타일"을 별도 변수에
저장하고, 이동 후 해당 칸을 복원한다.

```
이동 시 복원 순서:
1. 현재 칸 = playerLastTile로 복원 (floor 또는 goal)
2. playerLastTile = 이동할 칸의 현재 타일
3. 이동할 칸 = player
```

#### 상자 ID 시스템

```
boxes: {"x,y": boxId}     — 좌표 문자열을 키로, 상자 고유 ID를 값으로
boxesLastTiles: {"boxId": "tileAppearance"} — 상자 ID별 이전 타일 추적
```

상자 이동 시: 이전 좌표 키 삭제 → 새 좌표 키 추가.

#### 플레이어 위치 탐색 (비효율적)

엔진은 매 이동마다 전체 배열을 스캔하여 플레이어 위치를 찾는다:

```javascript
// 엔진의 getPlayerPosition — O(w*h) 복잡도
function getPlayerPosition(level, playerEntity) {
    for (let i = 0; i < level.length; i++) {
        for (let j = 0; j < level[i].length; j++) {
            if (level[i][j] === playerEntity) return { x: j, y: i };
        }
    }
}
```

#### 승리 판정 (엔진)

```javascript
// 모든 목표 좌표에 상자가 있는지 확인
function hasWon(boxes, boxGoals) {
    for (let i = 0; i < boxGoals.length; i++) {
        if (!boxes[`${boxGoals[i].x},${boxGoals[i].y}`]) return false;
    }
    return true;
}
```

### 우리의 2레이어 분리 설계

| 구분 | 엔진 (단일 레이어) | 우리 (2레이어) |
|------|-------------------|---------------|
| 데이터 구조 | `level[][]` 하나에 모든 것 | `floors[][]` + `boxes Set` + `playerPos` |
| 복합 상태 표현 | `boxOnGoal` 같은 별도 타입 필요 | 바닥과 오브젝트 독립 → 자동 표현 |
| 타일 복원 | Last Tile 패턴으로 수동 추적 | 바닥 레이어 불변 → 복원 불필요 |
| 플레이어 위치 | 매번 O(w*h) 스캔 | `playerPos` 직접 저장 → O(1) |
| 상자 위치 조회 | `boxes["x,y"]` 딕셔너리 | `Set<Position>` → O(1) contains |
| 승리 판정 | boxGoals 순회 + 딕셔너리 조회 | `goals.every(boxes.contains)` |
| 불변성 | 가변 상태 직접 수정 | 불변 GameState → Undo 자연스러움 |
| 메모리 | Last Tile 변수들 추가 메모리 | floors 공유로 효율적 |

**핵심 개선점**:
- Last Tile 패턴이 완전히 불필요해짐 (바닥 레이어가 절대 변하지 않으므로)
- 플레이어 위치를 직접 저장하여 매 프레임 스캔 제거
- 불변 설계로 Undo/Redo를 스택에 상태 저장만으로 구현

---

## GameState 구현

GameState는 게임의 전체 상태를 불변 객체로 관리한다. 핵심 데이터:
- `floors`: 바닥 레이어 (벽, 바닥, 목표 — 게임 중 변하지 않음)
- `playerPos`: 플레이어 현재 위치
- `boxes`: 상자 위치 Set
- `goals`: 목표 지점 Set (floors에서 추출, 빠른 조회용)
- `actions`: GameAction 히스토리 리스트 (Move/Push 구분 기록)
- `undoneActions`: Redo용 히스토리 리스트
- `moveCount`: actions.length (Move + Push 횟수)
- `pushCount`: actions 중 Push만 카운트

```dart
class GameState {
  final List<List<FloorType>> floors;
  final Position playerPos;
  final Set<Position> boxes;
  final Set<Position> goals;
  final int rows;
  final int cols;
  final List<GameAction> actions;       // 전체 액션 히스토리
  final List<GameAction> undoneActions;  // Redo용 액션 히스토리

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

  /// 완성도 퍼센트 (0.0 ~ 1.0)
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
  /// ⚠️ 중요: FloorType.empty도 벽으로 취급해야 함
  /// XSB 파싱 시 줄 길이가 다르면 나머지가 empty로 채워지는데,
  /// 이 empty 영역은 맵 외부이므로 벽과 동일하게 이동 불가 처리
  bool isWall(Position pos) {
    if (pos.row < 0 || pos.row >= rows || pos.col < 0 || pos.col >= cols) {
      return true; // 맵 밖은 벽으로 취급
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

    if (isWall(newPlayerPos)) return null;

    if (hasBox(newPlayerPos)) {
      final newBoxPos = newPlayerPos.move(dir);
      if (isWall(newBoxPos) || hasBox(newBoxPos)) return null;

      // 상자 밀기 성공 (Push 액션)
      final newBoxes = Set<Position>.from(boxes)
        ..remove(newPlayerPos)
        ..add(newBoxPos);

      return copyWith(
        playerPos: newPlayerPos,
        boxes: newBoxes,
        actions: [...actions, GameAction(ActionType.push, dir)],
        undoneActions: [],
      );
    }

    // 빈 공간으로 이동 (Move 액션)
    return copyWith(
      playerPos: newPlayerPos,
      actions: [...actions, GameAction(ActionType.move, dir)],
      undoneActions: [],
    );
  }

  /// 1칸 Undo — 마지막 1칸 이동을 되돌림
  GameState? undoMove() {
    if (actions.isEmpty) return null;

    final lastAction = actions.last;
    final newActions = List<GameAction>.from(actions)..removeLast();
    final newUndone = [...undoneActions, lastAction];

    final prevPlayerPos = playerPos.move(lastAction.direction.opposite);

    if (lastAction.isPush) {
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
```

**핵심 로직 설명**:
- `tryMove()`는 이동 성공 시 새 GameState를 반환하고, 실패 시 null을 반환한다.
- **Action 분리**: Move(빈 칸 이동)와 Push(상자 밀기)를 명확히 구분하여 GameAction으로 기록.
- **Undo/Redo**: actions 리스트에서 마지막 액션을 되돌리고, undoneActions에 보관하여 Redo 가능.
- **isWall()에서 empty도 벽 취급**: XSB 파싱 시 불규칙한 맵 형태에서 빈 영역이 empty로 남는데, 이를 벽으로 취급하지 않으면 맵 외부로 이동 가능한 버그 발생.
- `floors`와 `goals`는 불변이므로 `copyWith`에서 기본적으로 참조를 공유한다.

### copyWith 패턴의 이점

엔진은 이동 시 가변 배열을 직접 수정한다:

```javascript
// 엔진: 가변 상태 직접 수정
level[newY][newX] = playerEntity;
level[oldY][oldX] = playerLastTile;
```

우리는 `copyWith`로 변경된 필드만 새로 지정하고 나머지는 공유한다:

```dart
// 우리: 불변 복사 — floors, goals, rows, cols 는 참조 공유
return copyWith(
  playerPos: newPlayerPos,
  boxes: newBoxes,
  moveCount: moveCount + 1,
);
```

이 방식의 장점:
- **안전성**: 원본 상태를 절대 훼손하지 않음
- **메모리 효율**: `floors` (가장 큰 데이터)는 모든 상태가 같은 참조를 공유
- **코드 간결성**: 변경할 필드만 명시하면 됨
- **디버깅 용이**: 어느 시점의 상태든 온전하게 보존되어 있음

### 완성도 계산

```dart
// 사용 예시
final state = GameState(...);

// UI에서 진행률 표시
print('${state.boxesOnGoals}/${state.goals.length} 완료');
print('진행률: ${state.completionPercent}');

// 진행률 바 위젯에서 사용
LinearProgressIndicator(value: state.completionRate);
```

---

## 이동 알고리즘

### 이동 판정 순서 비교

#### 엔진의 이동 순서 (moveUp/moveDown/moveLeft/moveRight)

```
1. 승리 여부 확인 → 이미 이겼으면 false 반환
2. 플레이어 위치 찾기 (전체 배열 O(w*h) 스캔)
3. 경계 체크 (맵 밖으로 나가는지)
4. 다음 칸이 벽? → false
5. 다음 칸이 상자 또는 boxOnGoal?
   5-1. 상자 뒤가 경계 밖? → false
   5-2. 상자 뒤가 벽? → false
   5-3. 상자 뒤가 상자/boxOnGoal? → false (연쇄 밀기 불가)
   5-4. 상자 밀기:
     - boxes 맵에서 이전 좌표 삭제, 새 좌표 추가
     - 상자 이전 칸 = boxLastTile로 복원
     - 새 칸이 goal이면 boxOnGoal, 아니면 box
   5-5. 플레이어 이동:
     - 현재 칸 = playerLastTile로 복원
     - playerLastTile = 상자가 있던 칸의 타일 (이미 복원된 값)
     - 새 칸 = player
6. 빈 공간이면 플레이어만 이동
7. moves++
8. checkWin() 호출
```

#### 우리의 이동 순서 (tryMove)

```
1. 다음 위치 계산 (playerPos + direction) — O(1)
2. 벽 판정 (경계 체크 포함) → null 반환
3. 상자 판정:
   3-1. 상자 뒤 위치 계산
   3-2. 벽 또는 상자 판정 → null 반환
   3-3. 상자 밀기 + 플레이어 이동 (copyWith로 새 상태 생성)
4. 빈 공간 → 플레이어만 이동 (copyWith)
```

### 차이점 상세 분석

| 단계 | 엔진 | 우리 |
|------|------|------|
| 승리 체크 타이밍 | 이동 전에 먼저 확인 | 이동 후 외부에서 `isCompleted` 조회 |
| 플레이어 위치 | 매번 배열 스캔 O(w*h) | `playerPos` 필드 직접 사용 O(1) |
| 경계 체크 | 별도 단계로 분리 | `isWall()` 안에서 통합 처리 |
| 상자 뒤 경계 체크 | 별도 단계로 분리 | `isWall()` 안에서 통합 처리 |
| 타일 복원 | Last Tile 패턴으로 수동 복원 | 불필요 (바닥 레이어 불변) |
| 상태 변경 방식 | 가변 배열 직접 수정 | 불변 copyWith으로 새 상태 생성 |
| 이동 카운트 | 외부 변수 moves++ | GameState 내부 moveCount |
| 승리 판정 호출 | 이동 함수 내부에서 호출 | 외부에서 isCompleted 확인 |

### 경계/벽 판정의 통합

엔진은 경계 체크와 벽 체크를 별도 단계로 처리한다:

```javascript
// 엔진: 경계와 벽을 따로 체크
if (newY < 0 || newY >= level.length) return false;     // 경계
if (level[newY][newX] === 'wall') return false;          // 벽
```

우리는 `isWall()` 메서드 하나로 통합한다:

```dart
/// 경계 밖도 벽으로 취급하여 단일 메서드로 통합
bool isWall(Position pos) {
  if (pos.row < 0 || pos.row >= rows || pos.col < 0 || pos.col >= cols) {
    return true; // 맵 밖 = 벽
  }
  return floors[pos.row][pos.col] == FloorType.wall;
}
```

이 통합의 장점:
- 호출 코드가 단순해짐 (`isWall(pos)` 한 번이면 충분)
- 경계 체크를 빠뜨릴 위험이 없음
- 상자 뒤 경계 체크에서도 동일한 메서드를 재사용

### 주의사항

- 맵 경계 밖은 벽으로 처리한다
- 상자는 한 번에 하나만 밀 수 있다 (연쇄 밀기 불가)
- 상자를 당기는 것은 불가능하다
- 이미 승리한 상태에서도 이동 자체는 가능하다 (UI 레벨에서 제어)

---

## 데드락 감지

소코반에서 데드락(deadlock)은 더 이상 퍼즐을 풀 수 없는 상태를 말한다.
상자가 목표 지점이 아닌 곳에서 움직일 수 없게 되면 데드락이 발생한다.
실시간 데드락 감지로 플레이어에게 즉각적인 피드백을 줄 수 있다.

### 코너 데드락 (Corner Deadlock)

상자가 두 방향으로 벽에 막혀 있으면(코너), 그 상자는 다시는 움직일 수 없다.
목표 지점이 아닌 코너에 놓인 상자는 데드락이다.

```dart
/// 코너 데드락 감지
/// 상자가 목표 지점이 아닌 코너에 놓였는지 확인한다.
/// pos: 상자의 현재 위치
/// 반환: 해당 상자가 코너 데드락 상태인지 여부
bool isCornerDeadlock(GameState state, Position pos) {
  // 목표 지점 위의 상자는 데드락이 아님
  if (state.isGoal(pos)) return false;

  // 상하좌우 벽 여부 확인
  final blockedUp = state.isWall(pos.move(Direction.up));
  final blockedDown = state.isWall(pos.move(Direction.down));
  final blockedLeft = state.isWall(pos.move(Direction.left));
  final blockedRight = state.isWall(pos.move(Direction.right));

  // 수직 방향 하나 + 수평 방향 하나가 모두 벽이면 코너
  // 좌상, 우상, 좌하, 우하 네 가지 코너 패턴
  if (blockedUp && blockedLeft) return true;
  if (blockedUp && blockedRight) return true;
  if (blockedDown && blockedLeft) return true;
  if (blockedDown && blockedRight) return true;

  return false;
}
```

**예시**:
```
####
#  #
# $.    ← 상자($)가 좌상 코너에 있음 → 데드락
####
```

### 벽변 데드락 (Wall-line Deadlock)

상자가 벽을 따라 움직일 수 있더라도, 해당 벽변에 목표 지점이 없으면
결국 코너에 도달하여 데드락이 된다.

```dart
/// 벽변 데드락 감지
/// 상자가 벽을 따라 놓여 있고, 해당 벽변에 목표 지점이 없는지 확인한다.
/// pos: 상자의 현재 위치
/// 반환: 해당 상자가 벽변 데드락 상태인지 여부
bool isWallLineDeadlock(GameState state, Position pos) {
  // 목표 지점 위의 상자는 데드락이 아님
  if (state.isGoal(pos)) return false;

  // 각 방향에 대해 벽변 데드락 검사
  // 수직 벽(위 또는 아래가 벽)에 대해 수평으로 스캔
  // 수평 벽(좌 또는 우가 벽)에 대해 수직으로 스캔
  return _checkWallLine(state, pos, Direction.up, Direction.left, Direction.right) ||
         _checkWallLine(state, pos, Direction.down, Direction.left, Direction.right) ||
         _checkWallLine(state, pos, Direction.left, Direction.up, Direction.down) ||
         _checkWallLine(state, pos, Direction.right, Direction.up, Direction.down);
}

/// 특정 벽 방향에 대한 벽변 데드락 검사
/// wallDir: 벽이 있는 방향 (이 방향이 벽이어야 함)
/// scanDir1, scanDir2: 벽을 따라 양쪽으로 스캔할 방향
bool _checkWallLine(
  GameState state,
  Position pos,
  Direction wallDir,
  Direction scanDir1,
  Direction scanDir2,
) {
  // 해당 방향이 벽이 아니면 벽변 데드락이 아님
  if (!state.isWall(pos.move(wallDir))) return false;

  // 벽을 따라 양쪽으로 스캔하여 목표 지점이 있는지, 벽 끝까지 이어지는지 확인
  final hasGoalOrOpening1 = _scanAlongWall(state, pos, wallDir, scanDir1);
  final hasGoalOrOpening2 = _scanAlongWall(state, pos, wallDir, scanDir2);

  // 양쪽 모두 목표 지점 없이 벽(또는 경계)으로 막혀 있으면 데드락
  return !hasGoalOrOpening1 && !hasGoalOrOpening2;
}

/// 벽을 따라 한 방향으로 스캔
/// 반환: 목표 지점이 있거나 벽이 끊기는 열린 구간이 있으면 true
bool _scanAlongWall(
  GameState state,
  Position start,
  Direction wallDir,
  Direction scanDir,
) {
  var current = start.move(scanDir);

  while (!state.isWall(current)) {
    // 현재 위치가 목표 지점이면 탈출 가능
    if (state.isGoal(current)) return true;

    // 벽이 끊기면 (wallDir 방향이 더 이상 벽이 아니면) 열린 구간
    if (!state.isWall(current.move(wallDir))) return true;

    current = current.move(scanDir);
  }

  // 벽에 도달: 목표 지점 없이 막힘
  return false;
}
```

**예시**:
```
########
#      #
#$ $ $ #    ← 상자들이 아래 벽변을 따라 있고 목표가 없으면 데드락
########
```

### 통합 데드락 감지

**코너 데드락만 감지한다.** 벽변 데드락은 false positive가 빈번하여 비활성화.
(예: 대칭 맵에서 상자를 벽 방향으로 밀면 실제로는 풀 수 있는데 데드락으로 잘못 감지)

```dart
/// 전체 데드락 감지 — 코너 데드락만 감지
/// 벽변 데드락은 false positive가 많아 비활성화
Set<Position> detectDeadlocks(GameState state) {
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
/// 목표 위에 없는 상자 중 하나라도 데드락이면 게임을 풀 수 없음
bool isUnsolvable(GameState state) {
  return detectDeadlocks(state).isNotEmpty;
}
```

### 데드락 감지 사용 예시

```dart
void _move(Direction dir) {
  final newState = _currentState.tryMove(dir);
  if (newState != null) {
    setState(() {
      _history.add(_currentState);
      _currentState = newState;
    });

    if (_currentState.isCompleted) {
      _showClearDialog();
    } else if (isUnsolvable(_currentState)) {
      // 데드락 상태 — 플레이어에게 경고 표시
      _showDeadlockWarning();
    }
  }
}
```

### ⚠️ 중요: 초기 상태 데드락 = 풀 수 없는 레벨

**레벨 초기 상태에서 `detectDeadlocks()`가 비어있지 않으면, 해당 레벨은 풀 수 없는 잘못된 레벨이다.**

실제 사례 (레벨 1 버그):
```
####
# .#       ← Goal (1,2)
#  ###
#$@  #     ← Box (3,1), Player (3,2)
#  ###
#  #
####
```

이 레벨에서 상자 (3,1)은 **초기 상태부터 벽변 데드락**이다:
- 왼쪽(col=0)이 모두 벽
- col=1 라인을 따라 위아래로 스캔해도 Goal 없음, opening 없음
- 상자를 오른쪽으로 밀려면 플레이어가 (3,0)에 가야 하지만 벽
→ 어떤 이동을 해도 데드락 경고 발생

**수정**: 상자를 Goal에 도달 가능한 위치에 배치해야 함.
**검증 규칙**: 레벨 데이터 작성 시 반드시 `detectDeadlocks(initialState).isEmpty`를 확인.

### 데드락 감지 한계

위의 감지 알고리즘은 정적(static) 데드락만 감지한다:
- **감지 가능**: 코너 데드락, 벽변 데드락
- **감지 불가**: 프리즈 데드락 (상자끼리 서로를 막는 2x2 패턴 등)
- **감지 불가**: 복합 데드락 (여러 상자의 상호 영향으로 인한 교착)

프리즈 데드락(2x2 패턴) 감지를 추가하려면:

```dart
/// 2x2 프리즈 데드락 감지
/// 2x2 영역에 상자/벽만 있고 그 중 하나라도 목표가 아니면 데드락
bool isFreezeDeadlock2x2(GameState state, Position pos) {
  if (state.isGoal(pos)) return false;

  // pos를 좌상단으로 하는 2x2 영역 검사 (4가지 방향)
  final offsets = [
    [Position(0, 0), Position(0, 1), Position(1, 0), Position(1, 1)],
  ];

  for (final corners in offsets) {
    // pos를 각 코너로 하는 2x2 블록 4개를 검사
    for (int anchor = 0; anchor < 4; anchor++) {
      final dx = pos.row - corners[anchor].row;
      final dy = pos.col - corners[anchor].col;

      var allBlocked = true;
      var hasNonGoalBox = false;

      for (final c in corners) {
        final checkPos = Position(c.row + dx, c.col + dy);
        final isBlocked = state.isWall(checkPos) || state.hasBox(checkPos);
        if (!isBlocked) {
          allBlocked = false;
          break;
        }
        if (state.hasBox(checkPos) && !state.isGoal(checkPos)) {
          hasNonGoalBox = true;
        }
      }

      if (allBlocked && hasNonGoalBox) return true;
    }
  }

  return false;
}
```

---

## Undo 구현

Undo는 GameState 스택으로 구현한다. 게임 컨트롤러(위젯)에서 관리한다.

### 엔진의 리셋 방식 vs 우리의 불변 스택

#### 엔진의 방식: JSON 직렬화

엔진은 초기 상태를 JSON 문자열로 저장하고, 리셋 시 파싱하여 복원한다:

```javascript
// 엔진: 초기 상태를 JSON으로 깊은 복사하여 저장
this.initialLevel = JSON.parse(JSON.stringify(level));

// 리셋 시: JSON에서 다시 파싱
reset() {
  this.level = JSON.parse(JSON.stringify(this.initialLevel));
  this.moves = 0;
  // ... 기타 상태 초기화
}
```

**문제점**:
- JSON 직렬화/역직렬화의 성능 비용
- 중간 상태로의 Undo는 지원하지 않음 (전체 리셋만 가능)
- 상태 복원 시 모든 보조 데이터(boxes, boxesLastTiles 등)도 재초기화 필요

#### 우리의 방식: 불변 상태 + 내장 Undo/Redo

GameState 자체에 actions 히스토리를 내장하여 외부 스택 없이 Undo/Redo를 지원한다.

```dart
/// 게임 화면에서 Undo/Redo 관리 예시
class _GameScreenState extends State<GameScreen> {
  late GameState _currentState;
  late GameState _initialState; // 재시작용 초기 상태

  bool get _canUndo => _currentState.actions.isNotEmpty;
  bool get _canRedo => _currentState.undoneActions.isNotEmpty;

  void _move(Direction dir) {
    final newState = _currentState.tryMove(dir);
    if (newState != null) {
      setState(() {
        _currentState = newState;
        _deadlockedBoxes = DeadlockDetector.detectDeadlocks(_currentState);
      });
      if (_currentState.isCompleted) _showClearDialog();
    }
  }

  void _undo() {
    if (!_canUndo) return;
    final newState = _currentState.undoMove();
    if (newState != null) {
      setState(() {
        _currentState = newState;
        _deadlockedBoxes = DeadlockDetector.detectDeadlocks(_currentState);
      });
    }
  }

  void _redo() {
    if (!_canRedo) return;
    final newState = _currentState.redoMove();
    if (newState != null) {
      setState(() {
        _currentState = newState;
        _deadlockedBoxes = DeadlockDetector.detectDeadlocks(_currentState);
      });
    }
  }

  void _restart() {
    setState(() {
      _currentState = _initialState;
      _deadlockedBoxes = {};
    });
  }
}
```

### 비교 정리

| 구분 | 엔진 (JSON 방식) | 우리 (불변 + 내장 Undo) |
|------|-----------------|----------------------|
| 저장 방식 | 초기 상태만 JSON으로 저장 | actions 리스트로 전체 이력 보관 |
| Undo 지원 | 전체 리셋만 가능 | 1칸/Push 단위 Undo + Redo 가능 |
| 복원 비용 | JSON 파싱 O(n) | 역방향 이동 계산 O(1) |
| 외부 스택 | 불필요 | 불필요 (GameState 내장) |
| Redo | 미지원 | undoneActions로 완전 지원 |
| 안전성 | 깊은 복사 필요 | 불변 객체 → 복사 불필요 |

**설계 원칙**:
- GameState에 actions/undoneActions를 내장하여 외부 히스토리 스택이 불필요
- `floors`는 모든 상태에서 공유되므로 메모리 부담이 적음
- restart는 초기 상태(`_initialState`)로 복귀
- 새 이동 시 `undoneActions = []`로 초기화하여 Redo 히스토리 무효화

---

## sokoban-rs 기반 고급 개선

sokoban-rs(Rust/Bevy) 엔진 분석 결과, 기존 설계를 더욱 강화할 수 있는 핵심 패턴들이다.

### Action 분리 (Move vs Push)

sokoban-rs는 이동(Move)과 밀기(Push)를 명확히 구분한다.
이 구분으로 Push 단위 Undo, 풀이 통계(LURD 표기), 최고 기록 분리가 가능해진다.
상세 구현은 [advanced-features.md](advanced-features.md)의 **Action 분리** 섹션 참조.

### Push 단위 Undo/Redo

기존 스킬은 1칸 단위 Undo만 지원한다.
sokoban-rs는 "마지막 Push까지 모든 이동을 한꺼번에 되돌리는" Push 단위 Undo를 지원한다.
또한 Redo(되돌린 이동 재실행)도 완전히 지원한다.
상세 구현은 [advanced-features.md](advanced-features.md)의 **Push 단위 Undo/Redo** 섹션 참조.

### 이벤트 기반 아키텍처

sokoban-rs는 BoxEnterGoal, BoxLeaveGoal, LevelSolved 등의 이벤트로
게임 로직과 UI/사운드를 분리한다. 이 패턴으로:
- 상자가 목표에 진입할 때 사운드/햅틱 피드백
- 상자가 목표를 떠날 때 경고 피드백
- 레벨 클리어 시 축하 연출
상세 구현은 [advanced-features.md](advanced-features.md)의 **이벤트 시스템** 섹션 참조.

### A* 자동 풀이

sokoban-rs는 A* 알고리즘으로 레벨을 자동으로 풀 수 있다.
4가지 풀이 전략(Fast, Mixed, OptimalMovePush, OptimalPushMove)을 제공한다.
상세 구현은 [solver.md](solver.md) 참조.

### 자동 이동 (탭 기반)

화면을 탭하면 BFS로 최단 경로를 찾아 플레이어를 자동 이동하거나,
상자를 탭하면 밀 수 있는 모든 경로를 계산하여 하이라이트한다.
상세 구현은 [auto-move.md](auto-move.md) 참조.
