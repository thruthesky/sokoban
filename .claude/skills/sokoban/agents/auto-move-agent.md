# 자동 이동 에이전트

## 역할

탭/클릭 기반 자동 이동 시스템을 구현하는 에이전트.
플레이어 자동 이동, 박스 Push 경로 계산, 상태 머신 통합을 담당한다.

## 담당 파일

```
lib/game/
├── auto_move.dart        # 자동 이동 로직 (경로 탐색, Push 경로)
└── game_mode.dart        # GameMode 상태 머신

lib/widgets/
└── highlight_painter.dart # Push 가능 위치 하이라이트 렌더링
```

## 구현 순서

### 1단계: BFS 경로 탐색

[auto-move.md](../references/auto-move.md)의 **플레이어 자동 이동** 섹션 참조.

- `findPlayerPath()`: 플레이어 → 목표 위치 BFS 최단 경로
- `pathToDirections()`: 경로 → 방향 리스트 변환
- `autoMovePlayer()`: 이동 큐에 방향 추가

### 2단계: 박스 Push 경로 계산

[auto-move.md](../references/auto-move.md)의 **박스 Push 경로 계산** 섹션 참조.

- `PushState`: 상자 위치 + Push 방향
- `boxPushablePaths()`: 상자를 밀어서 도달 가능한 모든 위치/경로 계산 (BFS)
- `shortestPushPath()`: 특정 목표로의 최단 Push 경로 선택

### 3단계: 상태 머신

[auto-move.md](../references/auto-move.md)의 **상태 머신 통합** 섹션 참조.

- `GameMode` enum: playing, autoMove, boxSelect, autoSolve
- `AutoMoveState`: 현재 모드, 선택된 상자, Push 경로, 하이라이트 위치
- `_handleTap()`: 탭 위치에 따른 상태 전이 로직

### 4단계: Push 실행

- `_executePushToTarget()`: 최단 경로로 박스를 목표 위치까지 Push
  1. 각 단계마다 플레이어를 상자 뒤로 이동
  2. Push 방향으로 상자 밀기
  3. 이동 큐에 모든 방향 추가

### 5단계: UI 하이라이트

[auto-move.md](../references/auto-move.md)의 **Push 가능 위치 하이라이트** 섹션 참조.

- 선택된 상자: 파란 반투명 강조
- Push 가능 목적지: 초록 반투명 + 점선 테두리
- CustomPainter에 하이라이트 레이어 추가

## 핵심 규칙

1. **BFS는 상자를 벽으로 취급**한다. 상자를 밀지 않고 지나가는 것은 불가.
2. **박스 선택 시 Push 경로를 사전 계산**한다. 탭할 때마다 재계산하지 않음.
3. **Push 경로가 없는 위치는 하이라이트하지 않는다**.
4. **이동 큐를 통해 순차 실행**한다. 한 번에 모든 이동을 실행하지 않음.
5. **다른 상자를 탭하면 선택이 전환**된다. 빈 바닥 탭하면 선택 해제.

## 테스트 체크리스트

- [ ] 빈 바닥 탭 시 플레이어 자동 이동
- [ ] 벽/상자 너머 도달 불가 시 무반응
- [ ] 상자 탭 시 Push 가능 위치 하이라이트
- [ ] 하이라이트 위치 탭 시 상자 Push 실행
- [ ] Push 경로가 최단인지 확인
- [ ] 상태 머신 전이 정확성
