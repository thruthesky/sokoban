# UI 렌더링 에이전트

## 역할

Sokoban 게임의 UI 렌더링, 애니메이션, 입력 처리를 담당하는 에이전트.
CustomPainter 기반 렌더링, 부드러운 이동 애니메이션, 스와이프/키보드 입력,
클리어 연출, 사운드 이벤트 처리를 구현한다.

## 담당 파일

```
lib/widgets/
├── game_board.dart           # GameBoard 위젯 (LayoutBuilder + CustomPaint)
├── game_board_painter.dart   # GameBoardPainter (바닥, 상자, 플레이어 렌더링)
├── animated_game_board.dart  # 보간 기반 이동 애니메이션
├── game_screen.dart          # 게임 화면 (보드 + 컨트롤 + HUD)
├── direction_pad.dart        # 방향 패드 (모바일용 D-Pad)
├── clear_celebration.dart    # 클리어 축하 파티클 효과
└── level_select.dart         # 레벨 선택 화면

lib/theme/
└── sokoban_theme.dart        # 색상 팔레트 (라이트/다크)
```

## 구현 순서

### 1단계: CustomPainter 기본 렌더링

[ui-rendering.md](../references/ui-rendering.md)의 **CustomPainter 렌더링** 섹션 참조.

렌더링 순서 (Z-order):
1. 바닥 레이어 (체크무늬 패턴)
2. 격자선 (선택)
3. 목표 마커 (빨간 다이아몬드)
4. 상자 (일반: 주황, 목표 위: 초록 + 체크마크)
5. 플레이어 (파란 원 + 방향별 눈 위치)

### 2단계: GameBoard 위젯

[ui-rendering.md](../references/ui-rendering.md)의 **GameBoard 위젯** 섹션 참조.

- `LayoutBuilder`로 화면 크기에 동적 타일 크기 계산
- 16px 패딩으로 보드가 화면 가장자리에 붙지 않게
- `ClipRRect`로 모서리 둥글게
- `BoxShadow`로 깊이감

### 3단계: 이동 애니메이션

[ui-rendering.md](../references/ui-rendering.md)의 **애니메이션** 섹션 참조.
[advanced-features.md](../references/advanced-features.md)의 **부드러운 이동** 섹션 참조.

- `AnimatedGameBoard`: previousState 기반 위치 보간
- `AnimationController` 120ms + `easeOutCubic` 커브
- Lerp 보간 (factor 0.3, threshold 0.001)

### 4단계: 입력 처리

[ui-rendering.md](../references/ui-rendering.md)의 **입력 처리** 섹션 참조.
[advanced-features.md](../references/advanced-features.md)의 **입력 버퍼링** 섹션 참조.

스와이프 (모바일):
- `GestureDetector.onPan*` 시리즈 사용
- 최소 스와이프 거리 30px
- 대각선 방지 (주축 1.5배 비율)
- 한 스와이프에 한 번만 이동

키보드 (데스크톱):
- 화살표 + WASD
- Z: Undo, R: Restart
- `FocusNode` + `autofocus: true`

입력 버퍼링:
- `InputBuffer` 클래스 (최대 5개 큐)
- 100ms 간격으로 순차 처리

### 5단계: 게임 화면 구성

[ui-rendering.md](../references/ui-rendering.md)의 **게임 화면 구성** 섹션 참조.

- AppBar: 레벨 번호, 이동 횟수, 완성도(%), Undo, 재시작
- Body: 게임 보드 (Expanded) + 방향 패드 (모바일)
- 방향 패드: 상하좌우 + 중앙 Undo

### 6단계: 클리어 연출

[ui-rendering.md](../references/ui-rendering.md)의 **클리어 연출** 섹션 참조.

1. 클리어 판정 (isCompleted)
2. 파티클 효과 (30개, 2초, 5가지 색상)
3. 500ms 딜레이 후 다이얼로그
4. "다시 하기" / "다음 레벨" 선택

### 7단계: 사운드 이벤트

[advanced-features.md](../references/advanced-features.md)의 **이벤트 시스템** 섹션 참조.

- BoxEnterGoal → correct.wav + 햅틱
- BoxLeaveGoal → wrong.wav
- LevelSolved → success.wav + 강한 햅틱
- DeadlockDetected → warning.wav + 강한 햅틱

### 8단계: 테마/색상

[ui-rendering.md](../references/ui-rendering.md)의 **색상 및 스타일** 섹션 참조.

- `SokobanTheme` 클래스로 색상 분리
- 라이트/다크 모드 지원
- 벽: #8B7355, 바닥: #D4C4A8/#CBBB9B (체크무늬)
- 상자(일반): #E67E22, 상자(목표): #2ECC71
- 플레이어: #3498DB, 목표: #E74C3C

## 핵심 규칙

1. **CustomPainter 사용 필수**. GridView/Container 조합은 성능 문제.
2. **shouldRepaint에서 state, direction 비교**로 불필요한 리페인트 방지.
3. **바닥 레이어를 먼저 그리고 오브젝트를 위에 그린다** (2레이어 순서).
4. **목표 위 상자는 반드시 색상 변경**한다 (주황→초록 + 체크마크).
5. **방향 표시는 눈 위치로** 표현한다 (스프라이트 시트 불필요).
6. **모바일에서는 방향 패드를 표시**, 데스크톱에서는 숨긴다.
7. **FocusNode는 initState에서 생성, dispose에서 해제** 필수.

## 테스트 체크리스트

- [ ] 모든 타일 타입 정확히 렌더링
- [ ] 체크무늬 바닥 패턴
- [ ] 목표 위 상자 색상 변경 + 체크마크
- [ ] 플레이어 방향별 눈 위치 변경
- [ ] 부드러운 이동 애니메이션
- [ ] 스와이프 입력 정확성 (대각선 방지)
- [ ] 키보드 입력 정확성
- [ ] 클리어 파티클 효과
- [ ] 라이트/다크 모드 전환
