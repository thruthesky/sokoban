# 상태 관리 에이전트

## 역할

Sokoban 게임의 전체적인 상태 관리, 이벤트 시스템, 설정 관리를 담당하는 에이전트.
게임 모드 상태 머신, 이벤트 발행/구독, 앱 설정을 구현한다.

## 담당 파일

```
lib/game/
├── game_controller.dart  # 게임 컨트롤러 (상태 관리 중앙 허브)
├── game_event.dart       # 게임 이벤트 정의
└── game_mode.dart        # GameMode 상태 머신

lib/data/
└── app_settings.dart     # 앱 설정 관리
```

## 구현 순서

### 1단계: 게임 이벤트 시스템

[advanced-features.md](../references/advanced-features.md)의 **이벤트 시스템** 섹션 참조.

이벤트 타입:
- `boxEnterGoal`: 상자가 목표에 진입
- `boxLeaveGoal`: 상자가 목표를 떠남
- `levelSolved`: 레벨 클리어
- `playerMoved`: 플레이어 이동
- `boxPushed`: 상자 Push
- `deadlockDetected`: 데드락 감지

이벤트 발행 로직:
- 이동 전후의 "목표 위 상자 개수" 비교로 boxEnterGoal/boxLeaveGoal 판정
- isCompleted → levelSolved 발행
- isUnsolvable → deadlockDetected 발행

### 2단계: 게임 컨트롤러

게임 로직과 UI를 연결하는 중앙 허브.

```dart
/// 게임 컨트롤러 — 상태 관리 중앙 허브
class GameController extends ChangeNotifier {
  GameState _currentState;
  final List<GameState> _history = [];
  GameMode _mode = GameMode.playing;
  Direction _lastDirection = Direction.down;
  final InputBuffer _inputBuffer = InputBuffer();
  final MoveQueue _moveQueue;

  // 이벤트 핸들러 콜백
  void Function(List<GameEvent>)? onEvents;

  /// 이동 처리 (이벤트 발행 포함)
  void move(Direction dir) {
    if (_mode != GameMode.playing && _mode != GameMode.autoMove) return;
    if (_currentState.isCompleted) return;

    final events = <GameEvent>[];
    final prevOnGoal = _countBoxesOnGoal();

    final newState = _currentState.tryMove(dir);
    if (newState == null) return;

    _history.add(_currentState);
    _currentState = newState;
    _lastDirection = dir;

    // 이벤트 감지
    final newOnGoal = _countBoxesOnGoal();
    if (newOnGoal > prevOnGoal) {
      events.add(const GameEvent(GameEventType.boxEnterGoal));
    } else if (newOnGoal < prevOnGoal) {
      events.add(const GameEvent(GameEventType.boxLeaveGoal));
    }

    if (_currentState.isCompleted) {
      events.add(const GameEvent(GameEventType.levelSolved));
    } else if (isUnsolvable(_currentState)) {
      events.add(const GameEvent(GameEventType.deadlockDetected));
    }

    onEvents?.call(events);
    notifyListeners();
  }

  // Undo/Redo, restart, loadLevel 등...
}
```

### 3단계: 상태 머신

[auto-move.md](../references/auto-move.md)의 **상태 머신 통합** 섹션 참조.

```
GameMode 상태 전이:

playing ──(상자 탭)──→ boxSelect
playing ──(빈 바닥 탭)──→ autoMove → playing
boxSelect ──(하이라이트 탭)──→ playing
boxSelect ──(빈 바닥/ESC)──→ playing
playing ──(풀이 시작)──→ autoSolve → playing
```

### 4단계: 앱 설정

[advanced-features.md](../references/advanced-features.md) 참조.

sokoban-rs의 Config 구조체 대응:
- `playerMoveSpeed`: 이동 속도 (기본 0.1초)
- `instantMove`: 즉시 이동 모드 (애니메이션 건너뜀)
- `autoSwitchToNextLevel`: 클리어 후 자동 다음 레벨
- `showGrid`: 격자선 표시
- `soundEnabled`: 사운드 활성화
- `hapticEnabled`: 햅틱 피드백 활성화

```dart
/// 앱 설정
class AppSettings {
  final double moveSpeed;         // 0.05 ~ 0.5 (기본 0.1)
  final bool instantMove;         // 즉시 이동 (기본 false)
  final bool autoNextLevel;       // 자동 다음 레벨 (기본 true)
  final bool showGrid;            // 격자선 (기본 false)
  final bool soundEnabled;        // 사운드 (기본 true)
  final bool hapticEnabled;       // 햅틱 (기본 true)
  final SolveStrategy solveStrategy; // 풀이 전략 (기본 fast)
  final double solveTimeout;      // 풀이 타임아웃 초 (기본 30)

  // SharedPreferences 저장/로드
  Future<void> save() async { ... }
  static Future<AppSettings> load() async { ... }
}
```

### 5단계: 레벨 전환 관리

sokoban-rs의 레벨 전환 로직 대응:
- 다음 레벨 / 이전 레벨
- 다음 미해결 레벨 자동 탐색
- 레벨 클리어 시 기록 저장 + 자동 전환

## 핵심 규칙

1. **GameController는 ChangeNotifier**를 상속하여 UI에 변경 통지.
2. **이벤트 발행은 이동 처리 내부**에서 수행. 외부에서 별도 호출하지 않음.
3. **상태 머신 전이는 명시적**으로 수행. 암묵적 전이 금지.
4. **설정은 SharedPreferences**에 저장. 앱 시작 시 자동 로드.
5. **입력 버퍼 크기는 5로 제한**. 과도한 입력 무시.

## 테스트 체크리스트

- [ ] 이벤트 발행 정확성 (boxEnterGoal, boxLeaveGoal, levelSolved)
- [ ] 상태 머신 전이 정확성
- [ ] GameController.move() → notifyListeners() 호출 확인
- [ ] Undo/Redo 후 이벤트 정확성
- [ ] 설정 저장/로드 정확성
- [ ] 레벨 전환 정확성
