# 고급 기능 레퍼런스

## 목차

1. [Action 분리 (Move vs Push)](#action-분리)
2. [Push 단위 Undo/Redo](#push-단위-undoredo)
3. [이벤트 시스템](#이벤트-시스템)
4. [입력 버퍼링](#입력-버퍼링)
5. [최고 기록 관리](#최고-기록-관리)
6. [부드러운 이동 (Lerp 보간)](#부드러운-이동)
7. [줌/카메라 제어](#줌카메라-제어)
8. [레벨 데이터베이스](#레벨-데이터베이스)

---

## Action 분리

sokoban-rs는 이동(Move)과 밀기(Push)를 명확히 구분하여 기록한다.
이 구분이 Push 단위 Undo, 풀이 통계, LURD 표기에 필수적이다.

### Action 모델

```dart
/// 게임 액션 타입
enum ActionType {
  move, // 플레이어만 이동 (빈 칸으로)
  push, // 플레이어 이동 + 상자 밀기
}

/// 게임 액션 (이동 기록 단위)
class GameAction {
  final ActionType type;
  final Direction direction;

  const GameAction(this.type, this.direction);

  bool get isMove => type == ActionType.move;
  bool get isPush => type == ActionType.push;
}
```

### 개선된 GameState

```dart
class GameState {
  final List<List<FloorType>> floors;
  final Position playerPos;
  final Set<Position> boxes;
  final Set<Position> goals;
  final int rows;
  final int cols;
  final List<GameAction> actions; // 전체 액션 히스토리
  final List<GameAction> undoneActions; // Redo용 액션 히스토리

  /// 이동 횟수 (Move + Push)
  int get moveCount => actions.length;

  /// Push 횟수
  int get pushCount => actions.where((a) => a.isPush).length;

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

  /// 이동 시도 (Action 분리 포함)
  GameState? tryMove(Direction dir) {
    final newPlayerPos = playerPos.move(dir);

    if (isWall(newPlayerPos)) return null;

    if (hasBox(newPlayerPos)) {
      final newBoxPos = newPlayerPos.move(dir);
      if (isWall(newBoxPos) || hasBox(newBoxPos)) return null;

      // Push 액션 기록
      return copyWith(
        playerPos: newPlayerPos,
        boxes: Set<Position>.from(boxes)
          ..remove(newPlayerPos)
          ..add(newBoxPos),
        actions: [...actions, GameAction(ActionType.push, dir)],
        undoneActions: [], // Redo 히스토리 초기화
      );
    }

    // Move 액션 기록
    return copyWith(
      playerPos: newPlayerPos,
      actions: [...actions, GameAction(ActionType.move, dir)],
      undoneActions: [],
    );
  }
}
```

---

## Push 단위 Undo/Redo

sokoban-rs는 Move 단위 Undo 외에 Push 단위 Undo를 지원한다.
Push 단위 Undo는 마지막 Push(상자 밀기)까지 모든 이동을 한꺼번에 되돌린다.

### 구현

```dart
extension UndoRedoExtension on GameState {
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

  /// Push 단위 Undo — 마지막 Push까지 모든 이동을 되돌림
  /// 예: [Move, Move, Push, Move, Move] → Push까지 3칸 Undo
  GameState? undoPush() {
    if (actions.isEmpty) return null;

    var state = this;
    // 마지막 Push를 찾을 때까지 역재생
    while (state.actions.isNotEmpty) {
      final lastAction = state.actions.last;
      final newState = state.undoMove();
      if (newState == null) break;
      state = newState;

      if (lastAction.isPush) break; // Push를 되돌렸으면 완료
    }

    return state;
  }

  /// Move 1칸 Redo
  GameState? redoMove() {
    if (undoneActions.isEmpty) return null;

    final action = undoneActions.last;
    final savedUndone = List<GameAction>.from(undoneActions)..removeLast();

    // tryMove를 실행하되 undoneActions를 보존
    final newState = tryMove(action.direction);
    if (newState == null) return null;

    return newState.copyWith(undoneActions: savedUndone);
  }

  /// Push 단위 Redo — 다음 Push까지 모든 이동을 재실행
  GameState? redoPush() {
    if (undoneActions.isEmpty) return null;

    var state = this;
    while (state.undoneActions.isNotEmpty) {
      final action = state.undoneActions.last;
      final newState = state.redoMove();
      if (newState == null) break;
      state = newState;

      if (action.isPush) break;
    }

    return state;
  }
}
```

### Undo 방식 비교

| 구분 | 기존 스킬 (스택) | sokoban-rs 방식 (Action) |
|------|----------------|------------------------|
| 데이터 구조 | `List<GameState>` 스택 | `List<GameAction>` 히스토리 |
| Undo 단위 | 항상 1칸 | Move 또는 Push 단위 선택 |
| Redo 지원 | 미구현 | 완전 지원 |
| 메모리 사용 | 높음 (전체 상태 복사) | 낮음 (액션만 저장) |
| 풀이 기록 | 불가 | LURD 문자열로 기록 가능 |
| 최고 기록 | 불가 | Move/Push 수 분리 집계 |

**참고**: 두 방식을 병행할 수도 있다. GameState 스택은 빠른 Undo에 유리하고,
Action 리스트는 풀이 기록과 통계에 유리하다.

---

## 이벤트 시스템

sokoban-rs의 이벤트 기반 아키텍처를 Flutter에 적용.
이벤트를 통해 게임 로직과 UI/사운드를 분리한다.

### 이벤트 정의

```dart
/// 게임 이벤트 타입
enum GameEventType {
  boxEnterGoal,    // 상자가 목표에 진입
  boxLeaveGoal,    // 상자가 목표를 떠남
  levelSolved,     // 레벨 클리어
  playerMoved,     // 플레이어 이동 완료
  boxPushed,       // 상자 Push 완료
  deadlockDetected, // 데드락 감지
}

/// 게임 이벤트
class GameEvent {
  final GameEventType type;
  final Position? position; // 관련 위치 (상자/플레이어)
  final Direction? direction; // 이동 방향

  const GameEvent(this.type, {this.position, this.direction});
}
```

### 이벤트 발행 로직

```dart
/// 이동 처리 후 이벤트 발행
List<GameEvent> processMove(Direction dir) {
  final events = <GameEvent>[];
  final prevState = _currentState;

  final newState = _currentState.tryMove(dir);
  if (newState == null) return events;

  // 목표 위의 상자 개수 변화 감지
  final prevOnGoal = prevState.goals
      .where((g) => prevState.hasBox(g)).length;
  final newOnGoal = newState.goals
      .where((g) => newState.hasBox(g)).length;

  if (newOnGoal > prevOnGoal) {
    events.add(const GameEvent(GameEventType.boxEnterGoal));
  } else if (newOnGoal < prevOnGoal) {
    events.add(const GameEvent(GameEventType.boxLeaveGoal));
  }

  // 상태 업데이트
  _history.add(_currentState);
  _currentState = newState;

  events.add(GameEvent(
    GameEventType.playerMoved,
    direction: dir,
  ));

  // 승리 판정
  if (_currentState.isCompleted) {
    events.add(const GameEvent(GameEventType.levelSolved));
  }

  // 데드락 감지
  if (!_currentState.isCompleted && isUnsolvable(_currentState)) {
    events.add(const GameEvent(GameEventType.deadlockDetected));
  }

  return events;
}
```

### 이벤트 핸들러 (사운드)

```dart
/// 이벤트에 따른 사운드 재생
void handleGameEvents(List<GameEvent> events) {
  for (final event in events) {
    switch (event.type) {
      case GameEventType.boxEnterGoal:
        _playSound('correct.wav');
        // 햅틱 피드백
        HapticFeedback.mediumImpact();
        break;

      case GameEventType.boxLeaveGoal:
        _playSound('wrong.wav');
        break;

      case GameEventType.levelSolved:
        _playSound('success.wav');
        HapticFeedback.heavyImpact();
        break;

      case GameEventType.deadlockDetected:
        _playSound('warning.wav');
        HapticFeedback.heavyImpact();
        break;

      case GameEventType.playerMoved:
      case GameEventType.boxPushed:
        // 이동 사운드 (선택적)
        break;
    }
  }
}
```

---

## 입력 버퍼링

sokoban-rs의 입력 큐 시스템. 빠른 연속 입력을 큐에 저장하여 순차 처리한다.

### 구현

```dart
/// 입력 버퍼 — 빠른 연속 입력을 버퍼링하여 부드럽게 처리
class InputBuffer {
  final Queue<Direction> _queue = Queue();
  static const int maxSize = 5; // 최대 버퍼 크기

  /// 입력 추가 (버퍼 크기 제한)
  void add(Direction dir) {
    if (_queue.length >= maxSize) return; // 버퍼 초과 시 무시
    _queue.add(dir);
  }

  /// 다음 입력 소비
  Direction? consume() {
    return _queue.isNotEmpty ? _queue.removeFirst() : null;
  }

  /// 버퍼 비우기 (이동 불가 시)
  void clear() => _queue.clear();

  bool get isEmpty => _queue.isEmpty;
  bool get isNotEmpty => _queue.isNotEmpty;
}
```

### 타이머 기반 처리

```dart
/// 고정 시간 간격으로 버퍼 처리
class _GameScreenState extends State<GameScreen> {
  final _inputBuffer = InputBuffer();
  Timer? _moveTimer;
  static const _moveInterval = Duration(milliseconds: 100);

  void _onDirectionInput(Direction dir) {
    _inputBuffer.add(dir);
    _startMoveTimer();
  }

  void _startMoveTimer() {
    _moveTimer ??= Timer.periodic(_moveInterval, (_) {
      final dir = _inputBuffer.consume();
      if (dir == null) {
        _moveTimer?.cancel();
        _moveTimer = null;
        return;
      }
      _executeMove(dir);
    });
  }

  void _executeMove(Direction dir) {
    final events = processMove(dir);
    handleGameEvents(events);
    setState(() {});
  }
}
```

---

## 최고 기록 관리

sokoban-rs의 `tb_snapshot` 테이블 구조를 Flutter에 적용.
최소 이동 수(Best Move)와 최소 Push 수(Best Push)를 분리 관리한다.

### 기록 모델

```dart
/// 레벨별 최고 기록
class LevelRecord {
  final int levelId;
  final String? bestMoveSolution; // LURD 문자열 (최소 이동)
  final int? bestMoveCount;      // 최소 이동 수
  final int? bestMovePushCount;  // 해당 풀이의 Push 수
  final String? bestPushSolution; // LURD 문자열 (최소 Push)
  final int? bestPushCount;      // 최소 Push 수
  final int? bestPushMoveCount;  // 해당 풀이의 이동 수
  final DateTime? solvedAt;

  bool get isSolved => bestMoveSolution != null;
}
```

### SharedPreferences 기반 저장

```dart
/// 간단한 기록 저장 (SharedPreferences)
class RecordManager {
  static const _prefix = 'sokoban_record_';

  /// 기록 업데이트
  Future<void> updateRecord(int levelId, GameState state) async {
    final prefs = await SharedPreferences.getInstance();
    final moveCount = state.moveCount;
    final pushCount = state.pushCount;
    final solution = state.solutionString;

    // 최소 이동 수 기록
    final prevBestMove = prefs.getInt('${_prefix}${levelId}_bestMove');
    if (prevBestMove == null || moveCount < prevBestMove) {
      await prefs.setInt('${_prefix}${levelId}_bestMove', moveCount);
      await prefs.setString('${_prefix}${levelId}_bestMoveSolution', solution);
    }

    // 최소 Push 수 기록
    final prevBestPush = prefs.getInt('${_prefix}${levelId}_bestPush');
    if (prevBestPush == null || pushCount < prevBestPush) {
      await prefs.setInt('${_prefix}${levelId}_bestPush', pushCount);
      await prefs.setString('${_prefix}${levelId}_bestPushSolution', solution);
    }

    // 클리어 시각
    await prefs.setString(
      '${_prefix}${levelId}_solvedAt',
      DateTime.now().toIso8601String(),
    );
  }

  /// 다음 미해결 레벨 찾기
  Future<int?> nextUnsolvedLevel(int currentId, int totalLevels) async {
    final prefs = await SharedPreferences.getInstance();
    for (int i = currentId + 1; i < totalLevels; i++) {
      if (prefs.getInt('${_prefix}${i}_bestMove') == null) {
        return i;
      }
    }
    // 뒤에 없으면 처음부터 검색
    for (int i = 0; i < currentId; i++) {
      if (prefs.getInt('${_prefix}${i}_bestMove') == null) {
        return i;
      }
    }
    return null; // 모든 레벨 클리어
  }
}
```

---

## 부드러운 이동

sokoban-rs의 Lerp 보간 이동을 Flutter에 최적화.

### Lerp 보간 함수

```dart
/// 선형 보간 (sokoban-rs의 smooth_tile_motion 대응)
/// factor: 0.0~1.0 (sokoban-rs 기본값: 0.3)
double lerp(double a, double b, double factor) {
  return a + (b - a) * factor;
}

/// 프레임마다 현재 위치를 목표 위치로 보간
/// threshold 이하이면 스냅 (미세 진동 방지)
Offset smoothMove(Offset current, Offset target, double factor, {double threshold = 0.001}) {
  final dx = (target.dx - current.dx).abs();
  final dy = (target.dy - current.dy).abs();

  return Offset(
    dx > threshold ? lerp(current.dx, target.dx, factor) : target.dx,
    dy > threshold ? lerp(current.dy, target.dy, factor) : target.dy,
  );
}
```

### Ticker 기반 보간 (Flutter)

```dart
/// Ticker를 사용한 프레임 기반 부드러운 이동
class SmoothMoveController extends ChangeNotifier {
  final Map<Position, Offset> _currentOffsets = {};
  final Map<Position, Offset> _targetOffsets = {};
  final double lerpFactor;

  SmoothMoveController({this.lerpFactor = 0.3});

  /// 목표 위치 설정
  void setTarget(Position entity, double x, double y) {
    _targetOffsets[entity] = Offset(x, y);
    _currentOffsets.putIfAbsent(entity, () => Offset(x, y));
  }

  /// 프레임 업데이트
  void tick() {
    bool changed = false;
    for (final entry in _targetOffsets.entries) {
      final current = _currentOffsets[entry.key]!;
      final target = entry.value;
      final newOffset = smoothMove(current, target, lerpFactor);

      if (newOffset != current) {
        _currentOffsets[entry.key] = newOffset;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Offset getOffset(Position entity) {
    return _currentOffsets[entity] ?? _targetOffsets[entity] ?? Offset.zero;
  }
}
```

---

## 줌/카메라 제어

sokoban-rs의 카메라 줌 기능을 Flutter에 적용.

```dart
/// 줌 가능한 게임 보드 래퍼
class ZoomableGameBoard extends StatefulWidget {
  final GameState state;
  final Direction lastDirection;

  const ZoomableGameBoard({
    super.key,
    required this.state,
    this.lastDirection = Direction.down,
  });

  @override
  State<ZoomableGameBoard> createState() => _ZoomableGameBoardState();
}

class _ZoomableGameBoardState extends State<ZoomableGameBoard> {
  double _scale = 1.0;
  static const double _minScale = 0.5;
  static const double _maxScale = 3.0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // 핀치 줌
      onScaleUpdate: (details) {
        setState(() {
          _scale = (_scale * details.scale).clamp(_minScale, _maxScale);
        });
      },
      child: InteractiveViewer(
        minScale: _minScale,
        maxScale: _maxScale,
        child: GameBoard(
          state: widget.state,
          lastDirection: widget.lastDirection,
        ),
      ),
    );
  }

  /// 키보드 줌 (sokoban-rs: = / -)
  void zoomIn() {
    setState(() {
      _scale = (_scale * 1.25).clamp(_minScale, _maxScale);
    });
  }

  void zoomOut() {
    setState(() {
      _scale = (_scale / 1.25).clamp(_minScale, _maxScale);
    });
  }
}
```

---

## 레벨 데이터베이스

sokoban-rs의 SQLite 레벨 관리를 Flutter의 sqflite로 적용.

### 스키마

```dart
/// 레벨 데이터베이스 스키마 (sokoban-rs 대응)
const createLevelTable = '''
  CREATE TABLE IF NOT EXISTS levels (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT,
    author TEXT,
    comments TEXT,
    map TEXT NOT NULL,
    width INTEGER NOT NULL,
    height INTEGER NOT NULL,
    hash TEXT NOT NULL UNIQUE
  )
''';

const createSnapshotTable = '''
  CREATE TABLE IF NOT EXISTS snapshots (
    level_id INTEGER,
    actions TEXT,
    solved_at TEXT DEFAULT (datetime('now')),
    best_move INTEGER DEFAULT 0,
    best_push INTEGER DEFAULT 0,
    PRIMARY KEY (level_id, best_move, best_push),
    FOREIGN KEY (level_id) REFERENCES levels(id) ON DELETE CASCADE
  )
''';
```

### 레벨 정규화 해시

```dart
/// 레벨 정규화 해시 — 같은 레벨 중복 방지
/// sokoban-rs의 normalized_hash 대응
String normalizedLevelHash(GameState state) {
  // 레벨을 정규화 (회전/반전 중 가장 작은 표현)
  final xsb = LevelParser.toXsb(state);

  // SHA-256 해시
  final bytes = utf8.encode(xsb);
  final digest = sha256.convert(bytes);
  return digest.toString();
}
```

### 레벨 임포트

```dart
/// 레벨 파일 임포트 (.sok, .xsb)
Future<int> importLevels(Database db, String fileContent) async {
  final results = LevelParser.parseMultiLevel(fileContent);
  int imported = 0;

  await db.transaction((txn) async {
    for (final result in results) {
      if (!result.isValid) continue;

      final state = result.gameState!;
      final hash = normalizedLevelHash(state);

      try {
        await txn.insert('levels', {
          'map': LevelParser.toXsb(state),
          'width': state.cols,
          'height': state.rows,
          'hash': hash,
        });
        imported++;
      } catch (_) {
        // 중복 해시 → 이미 존재하는 레벨, 무시
      }
    }
  });

  return imported;
}
```
