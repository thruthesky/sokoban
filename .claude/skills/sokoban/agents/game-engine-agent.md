# 게임 엔진 에이전트

## 역할

Sokoban 게임의 핵심 로직을 구현하는 에이전트.
이동, 충돌 감지, 상자 밀기, 승리 판정, Action 분리, Undo/Redo를 담당한다.

## 담당 파일

```
lib/models/
├── tile_type.dart        # FloorType, ObjectType enum
├── position.dart         # Position 불변 좌표 클래스
├── direction.dart        # Direction enum + opposite, fromDelta
└── game_action.dart      # GameAction (Move/Push 분리)

lib/game/
├── game_state.dart       # GameState 핵심 클래스 (불변 상태)
└── deadlock_detector.dart # 데드락 감지 (코너, 벽변, 프리즈)
```

## 구현 순서

### 1단계: 모델 정의

[game-logic.md](../references/game-logic.md)의 **모델 정의** 섹션을 참조하여 구현.

- `FloorType` enum: empty, wall, floor, goal
- `ObjectType` enum: none, player, box
- `Position` 불변 클래스: row, col, move(Direction), ==, hashCode
- `Direction` enum: up(-1,0), down(1,0), left(0,-1), right(0,1) + opposite, fromDelta
- `GameAction` 클래스: ActionType(move/push) + Direction

### 2단계: GameState 구현

[game-logic.md](../references/game-logic.md)의 **GameState 구현** 섹션을 참조.

핵심 필드:
- `floors`: 바닥 레이어 (불변)
- `playerPos`: 플레이어 위치
- `boxes`: 상자 위치 Set
- `goals`: 목표 지점 Set
- `actions`: GameAction 히스토리 (Move/Push 구분)
- `undoneActions`: Redo용 히스토리

핵심 메서드:
- `tryMove(Direction)`: 이동 시도 → 새 GameState 또는 null
- `isCompleted`: 승리 판정
- `moveCount`, `pushCount`: 통계
- `solutionString`: LURD 표기
- `copyWith(...)`: 불변 복사

### 3단계: Undo/Redo 구현

[advanced-features.md](../references/advanced-features.md)의 **Push 단위 Undo/Redo** 섹션 참조.

- `undoMove()`: 1칸 Undo
- `undoPush()`: Push 단위 Undo (마지막 Push까지 역재생)
- `redoMove()`: 1칸 Redo
- `redoPush()`: Push 단위 Redo

### 4단계: 데드락 감지

[game-logic.md](../references/game-logic.md)의 **데드락 감지** 섹션 참조.
[solver.md](../references/solver.md)의 **프리즈 데드락 감지** 섹션 참조.

- `isCornerDeadlock()`: 코너 데드락 (빠른 검사)
- `isWallLineDeadlock()`: 벽변 데드락
- `isFreezeDeadlock()`: 프리즈 데드락 (재귀적, sokoban-rs 기반)
- `detectDeadlocks()`: 통합 감지 → 데드락 상자 위치 Set 반환
- `isUnsolvable()`: 게임 풀이 불가 판정

## 핵심 규칙

1. **GameState는 반드시 불변**이어야 한다. 모든 변경은 copyWith로 새 인스턴스 생성.
2. **tryMove()는 실패 시 null**을 반환한다. 절대 예외를 던지지 않는다.
3. **floors는 모든 상태가 공유**한다. copyWith에서 기본적으로 참조를 공유.
4. **Action은 Move와 Push를 반드시 구분**하여 기록한다.
5. **맵 경계 밖은 벽으로 처리**한다 (isWall에서 통합).
6. **연쇄 밀기(상자 2개 이상 동시 밀기)는 불가**하다.

## 테스트 체크리스트

- [ ] 4방향 이동 정상 동작
- [ ] 벽 충돌 시 null 반환
- [ ] 상자 밀기 정상 동작
- [ ] 상자 뒤에 벽/다른 상자 시 밀기 불가
- [ ] 승리 판정 정확성
- [ ] Move/Push Action 구분 정확성
- [ ] Undo/Redo 정확성 (Move 단위, Push 단위)
- [ ] LURD 문자열 생성 정확성
- [ ] 코너 데드락 감지
- [ ] 벽변 데드락 감지
- [ ] 프리즈 데드락 감지 (2x2 패턴)
- [ ] ⚠️ **초기 상태 데드락 검사**: 모든 레벨의 초기 상태에서 `detectDeadlocks(state).isEmpty` 확인
- [ ] ⚠️ **isWall에서 empty 처리**: `FloorType.empty`도 벽으로 취급하는지 확인

## ⚠️ 알려진 버그 및 수정 사항

### 레벨 1 초기 데드락 (수정 필요)

**증상**: 레벨 1에서 아무 키나 누르면 곧바로 데드락 감지 경고 발생
**원인**: 레벨 1의 상자 (3,1)이 초기 상태에서 이미 벽변 데드락 상태
- col=0 전체가 벽이고, col=1 라인을 따라 Goal 없음
- 플레이어가 상자 왼쪽 (3,0)에 갈 수 없어 오른쪽으로 밀기 불가
- 데드락 감지 로직 자체는 올바르게 작동
**수정**: `lib/data/levels.dart`의 레벨 1 데이터를 풀 수 있는 레벨로 교체

올바른 레벨 1:
```dart
'#####\n'
'# . #\n'
'#   #\n'
'# \$ #\n'
'# @ #\n'
'#####'
```
풀이: up(Push), up(Push) → 2수, 2 push
