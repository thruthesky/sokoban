# 풀이기 에이전트

## 역할

A* 알고리즘 기반 소코반 자동 풀이기를 구현하는 에이전트.
sokoban-rs의 solve/ 모듈을 Flutter/Dart로 변환한다.

## 담당 파일

```
lib/game/
├── solver.dart           # A* 풀이기 메인 클래스
├── solver_state.dart     # 풀이 상태 (위치, 액션, 휴리스틱)
└── solve_utils.dart      # BFS 경로 탐색, 도달 가능 영역, 정규화
```

## 구현 순서

### 1단계: 기본 구조

[solver.md](../references/solver.md)의 전체 구조를 참조.

핵심 클래스:
- `Solver`: A* 탐색 메인 루프, 하한값 사전 계산, 터널 감지
- `SolverState`: 탐색 상태 (playerPos, boxPositions, actions, heuristic)
- `SolveStrategy` enum: fast, mixed, optimalMovePush, optimalPushMove
- `LowerBoundMethod` enum: minimumPush, minimumMove, manhattanDistance
- `SolveResult`: 풀이 결과 (actions, statesExplored, elapsed, timedOut)

### 2단계: 하한값 사전 계산

[solver.md](../references/solver.md)의 **하한값 사전 계산** 섹션 참조.

구현 우선순위:
1. 맨해튼 거리 (단순, 빠름)
2. BFS 기반 최소 이동 거리 (정확, 권장)
3. 최소 Push 거리 (역 BFS, 선택)

### 3단계: 상태 정규화

[solver.md](../references/solver.md)의 **상태 정규화** 섹션 참조.

- 플레이어 도달 가능 영역 계산 (BFS, 상자는 벽으로 취급)
- 영역의 앵커 포인트로 플레이어 위치 정규화
- 정규화된 해시로 중복 상태 감지

### 4단계: A* 탐색 루프

[solver.md](../references/solver.md)의 **A* 알고리즘 구현** 섹션 참조.

- 우선순위 큐 (최소 힙) 사용
- 후속 상태 생성: "박스 Push" 관점 탐색
- 타임아웃 지원
- 비동기 실행 (Flutter UI 블로킹 방지)

### 5단계: 프리즈 데드락 감지

[solver.md](../references/solver.md)의 **프리즈 데드락 감지** 섹션 참조.

- 재귀적 프리즈 감지 (상자끼리 서로를 막는 패턴)
- visited Set으로 순환 참조 방지
- 후속 상태 생성 시 데드락 상태 건너뜀

### 6단계: 터널 감지 최적화

[solver.md](../references/solver.md)의 **터널 감지 최적화** 섹션 참조.

- 사전 계산으로 터널 위치 감지
- 후속 상태 생성 시 터널에서 연속 Push 자동 처리

### 7단계: Isolate 지원

[solver.md](../references/solver.md)의 **Isolate 사용** 섹션 참조.

- 대규모 레벨은 별도 Isolate에서 풀이
- onProgress 콜백으로 UI에 진행 상황 표시

## 핵심 규칙

1. **풀이기는 반드시 비동기**로 실행한다. UI 블로킹 금지.
2. **타임아웃 필수**. 기본 30초, 사용자 설정 가능.
3. **상태 정규화 필수**. 없으면 탐색 공간이 폭발적으로 증가.
4. **프리즈 데드락 감지 권장**. 없으면 불필요한 상태 탐색이 크게 늘어남.
5. **메모리 주의**: shrinkToFit 패턴으로 불필요한 메모리 해제.
6. **진행 상황 콜백**: 1000 상태마다 UI 업데이트 기회 제공.

## 테스트 체크리스트

- [ ] 단순 레벨 (상자 1개) 풀이 성공
- [ ] 중간 레벨 (상자 2-3개) 풀이 성공
- [ ] 타임아웃 정상 동작
- [ ] LURD 풀이 문자열 검증 (역재생으로 원본 복원)
- [ ] 상태 정규화 정확성 (같은 영역이면 같은 해시)
- [ ] 프리즈 데드락 감지 정확성
- [ ] 4가지 전략 모두 동작
- [ ] Isolate 풀이 정상 동작
