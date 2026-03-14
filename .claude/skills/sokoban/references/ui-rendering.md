# UI 렌더링 레퍼런스

## 목차

1. [엔진 UI 분석](#엔진-ui-분석)
2. [CustomPainter 렌더링](#custompainter-렌더링)
3. [GameBoard 위젯](#gameboard-위젯)
4. [입력 처리](#입력-처리)
5. [게임 화면 구성](#게임-화면-구성)
6. [애니메이션](#애니메이션)
7. [방향 표시](#방향-표시)
8. [클리어 연출](#클리어-연출)
9. [색상 및 스타일](#색상-및-스타일)

---

## 엔진 UI 분석

Sokoban-Engine (JavaScript 오픈소스)의 UI/표현 시스템 분석 결과.

### entityAppearance 시스템

엔진은 각 엔티티의 외형을 커스터마이징할 수 있는 옵션 객체를 제공한다.

```javascript
// 엔진의 기본 엔티티 외형 설정
const gameOptions = {
    boxes: 1,
    entityAppearance: {
        player: "😄",      // 플레이어
        box: "📦",         // 상자
        boxOnGoal: "✅",   // 상자가 목표 위에 있을 때 (핵심 UX 피드백)
        goal: "📥",        // 목표 지점
        wall: "🚧",        // 벽
        floor: "⬛"        // 바닥
    }
};
```

**핵심 설계 원칙**:
- 각 엔티티 외형은 고유해야 함 (중복 불가 — 엔진에서 검증)
- `boxOnGoal`이 별도 외형을 가짐 — 상자가 목표에 도착했는지 즉시 시각적으로 알 수 있음
- 외형은 문자열(이모지) 기반이지만, Flutter에서는 CustomPainter로 그래픽 렌더링

### boxOnGoal 피드백

엔진의 이동 로직에서 상자가 목표 위로 이동할 때 자동으로 외형을 변경한다.

```javascript
// 엔진의 이동 로직 핵심 (moveUp 등에서 공통)
// 상자가 목표 위로 이동하면 boxOnGoal 외형으로 변경
this.level[newY][newX] =
    this.level[newY][newX] === this.options.entityAppearance.goal
        ? this.options.entityAppearance.boxOnGoal  // 목표 위 → ✅
        : this.options.entityAppearance.box;       // 일반 바닥 → 📦
```

**Flutter 적용**: 상자가 목표 위에 있을 때 색상 변경 + 체크마크 오버레이 또는 글로우 효과

### 게임 루프

엔진의 콘솔 기반 게임 루프 구조.

```javascript
// 엔진의 게임 루프 패턴
while (!sokoban.hasWon) {
    console.clear();
    // 이동 횟수 표시
    console.log(`Moves: ${sokoban.moves}`);
    // 2D 배열을 행 단위로 출력
    sokoban.level.forEach(row => console.log(row.join("")));
    // 입력 → move 호출 (moveUp, moveDown, moveLeft, moveRight)
}
console.log("You win!");
```

**Flutter 적용 포인트**:
- `moves` 카운터 → AppBar 또는 상단 HUD에 이동 횟수 표시
- `hasWon` 플래그 → 클리어 다이얼로그 트리거
- `reset()` 메서드 → 재시작 버튼에 연결
- `level` 2D 배열 → CustomPainter에서 셀 단위 렌더링

### 엔진의 레벨 리셋

```javascript
// 엔진의 reset 구현
reset() {
    this.level = JSON.parse(JSON.stringify(this.originalLevel));
    this.playerLastTile = this.options.entityAppearance.floor;
    this.boxesLastTiles = {};
    this.boxes = {};
    this.boxGoals = [];
    this.hasWon = false;
    this.moves = 0;
    // 상자와 목표 좌표 재초기화 ...
}
```

**Flutter 적용**: GameState의 copyWith 또는 초기 상태 저장 후 복원 패턴 사용

---

## CustomPainter 렌더링

GameState를 Canvas에 그리는 CustomPainter 구현.
플레이어 방향 표시, 목표 위 상자 강조, 격자선, 바닥 패턴을 포함한 확장 버전.

```dart
class GameBoardPainter extends CustomPainter {
  final GameState state;
  final double tileSize;
  final Direction lastDirection; // 플레이어 마지막 이동 방향
  final bool showGrid;          // 격자선 표시 여부
  final bool isDarkMode;        // 다크 모드 여부

  GameBoardPainter({
    required this.state,
    required this.tileSize,
    this.lastDirection = Direction.down,
    this.showGrid = false,
    this.isDarkMode = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (var r = 0; r < state.rows; r++) {
      for (var c = 0; c < state.cols; c++) {
        final rect = Rect.fromLTWH(
          c * tileSize,
          r * tileSize,
          tileSize,
          tileSize,
        );
        final pos = Position(r, c);

        // 1. 바닥 레이어 그리기 (체크무늬 패턴 포함)
        _drawFloor(canvas, rect, state.floors[r][c], r, c);

        // 2. 격자선 표시 (옵션)
        if (showGrid && state.floors[r][c] != FloorType.empty) {
          _drawGridLine(canvas, rect);
        }

        // 3. 목표 지점 표시
        if (state.isGoal(pos)) {
          _drawGoalMarker(canvas, rect);
        }

        // 4. 상자 그리기 (목표 위 여부에 따라 강조)
        if (state.hasBox(pos)) {
          final onGoal = state.isGoal(pos);
          _drawBox(canvas, rect, onGoal);
        }

        // 5. 플레이어 그리기 (방향 표시 포함)
        if (pos == state.playerPos) {
          _drawPlayer(canvas, rect, lastDirection);
        }
      }
    }
  }

  /// 바닥 타일 그리기 — 체크무늬 패턴 지원
  void _drawFloor(Canvas canvas, Rect rect, FloorType floor, int row, int col) {
    final paint = Paint();

    switch (floor) {
      case FloorType.empty:
        paint.color = isDarkMode
            ? const Color(0xFF1A1A1A)
            : const Color(0xFF2C2C2C);
        break;
      case FloorType.wall:
        paint.color = isDarkMode
            ? const Color(0xFF6B5B3E)
            : const Color(0xFF8B7355);
        break;
      case FloorType.floor:
      case FloorType.goal:
        // 체크무늬 패턴: 행+열의 홀짝에 따라 미세한 색상 차이
        final isEven = (row + col) % 2 == 0;
        if (isDarkMode) {
          paint.color = isEven
              ? const Color(0xFFB8A88A)
              : const Color(0xFFAE9E80);
        } else {
          paint.color = isEven
              ? const Color(0xFFD4C4A8)
              : const Color(0xFFCBBB9B);
        }
        break;
    }
    canvas.drawRect(rect, paint);

    // 벽 입체감 테두리
    if (floor == FloorType.wall) {
      // 상단/좌측 하이라이트 (밝은 선)
      final highlightPaint = Paint()
        ..color = isDarkMode
            ? const Color(0xFF8B7B5E)
            : const Color(0xFFA89370)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawLine(rect.topLeft, rect.topRight, highlightPaint);
      canvas.drawLine(rect.topLeft, rect.bottomLeft, highlightPaint);

      // 하단/우측 그림자 (어두운 선)
      final shadowPaint = Paint()
        ..color = isDarkMode
            ? const Color(0xFF4A3D28)
            : const Color(0xFF5A4D35)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawLine(rect.bottomLeft, rect.bottomRight, shadowPaint);
      canvas.drawLine(rect.topRight, rect.bottomRight, shadowPaint);
    }
  }

  /// 격자선 그리기
  void _drawGridLine(Canvas canvas, Rect rect) {
    final gridPaint = Paint()
      ..color = (isDarkMode
              ? Colors.white
              : Colors.black)
          .withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    canvas.drawRect(rect, gridPaint);
  }

  /// 목표 지점 마커 — 빨간 다이아몬드 + 펄스 효과용 외곽선
  void _drawGoalMarker(Canvas canvas, Rect rect) {
    final center = rect.center;
    final size = tileSize * 0.2;

    // 외곽 글로우
    final glowPaint = Paint()
      ..color = const Color(0xFFE74C3C).withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;
    final glowPath = Path()
      ..moveTo(center.dx, center.dy - size * 1.4)
      ..lineTo(center.dx + size * 1.4, center.dy)
      ..lineTo(center.dx, center.dy + size * 1.4)
      ..lineTo(center.dx - size * 1.4, center.dy)
      ..close();
    canvas.drawPath(glowPath, glowPaint);

    // 내부 다이아몬드
    final paint = Paint()
      ..color = const Color(0xFFE74C3C)
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(center.dx, center.dy - size)
      ..lineTo(center.dx + size, center.dy)
      ..lineTo(center.dx, center.dy + size)
      ..lineTo(center.dx - size, center.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  /// 상자 그리기 — 목표 위일 때 강조 효과 (엔진의 boxOnGoal 개념 반영)
  void _drawBox(Canvas canvas, Rect rect, bool onGoal) {
    final margin = tileSize * 0.1;
    final boxRect = rect.deflate(margin);

    // 목표 위 상자: 글로우 효과
    if (onGoal) {
      final glowPaint = Paint()
        ..color = const Color(0xFF2ECC71).withValues(alpha: 0.3)
        ..style = PaintingStyle.fill;
      final glowRect = rect.deflate(margin * 0.3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(glowRect, Radius.circular(tileSize * 0.15)),
        glowPaint,
      );
    }

    // 상자 배경
    final paint = Paint()
      ..color = onGoal
          ? const Color(0xFF2ECC71) // 목표 위: 초록 (엔진의 boxOnGoal ✅ 대응)
          : const Color(0xFFE67E22); // 일반: 주황 (엔진의 box 📦 대응)
    canvas.drawRRect(
      RRect.fromRectAndRadius(boxRect, Radius.circular(tileSize * 0.1)),
      paint,
    );

    // 상자 X 무늬
    final linePaint = Paint()
      ..color = onGoal
          ? const Color(0xFF27AE60)
          : const Color(0xFFD35400)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(boxRect.topLeft, boxRect.bottomRight, linePaint);
    canvas.drawLine(boxRect.topRight, boxRect.bottomLeft, linePaint);

    // 목표 위 상자: 체크마크 오버레이
    if (onGoal) {
      final checkPaint = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final center = boxRect.center;
      final checkSize = tileSize * 0.12;
      // 체크마크 경로 (✓)
      final checkPath = Path()
        ..moveTo(center.dx - checkSize, center.dy)
        ..lineTo(center.dx - checkSize * 0.3, center.dy + checkSize * 0.7)
        ..lineTo(center.dx + checkSize, center.dy - checkSize * 0.5);
      canvas.drawPath(checkPath, checkPaint);
    }
  }

  /// 플레이어 그리기 — 방향에 따라 눈 위치 변경
  void _drawPlayer(Canvas canvas, Rect rect, Direction direction) {
    final center = rect.center;
    final radius = tileSize * 0.35;

    // 몸체
    final bodyPaint = Paint()..color = const Color(0xFF3498DB);
    canvas.drawCircle(center, radius, bodyPaint);

    // 눈 위치를 방향에 따라 조절
    final eyePaint = Paint()..color = Colors.white;
    final pupilPaint = Paint()..color = const Color(0xFF2C3E50);

    // 기본 눈 위치 (정면)
    double leftEyeDx = center.dx - radius * 0.3;
    double leftEyeDy = center.dy - radius * 0.1;
    double rightEyeDx = center.dx + radius * 0.3;
    double rightEyeDy = center.dy - radius * 0.1;

    // 눈동자 오프셋 (방향에 따라 이동)
    double pupilOffsetX = 0;
    double pupilOffsetY = 0;

    switch (direction) {
      case Direction.up:
        leftEyeDy = center.dy - radius * 0.25;
        rightEyeDy = center.dy - radius * 0.25;
        pupilOffsetY = -radius * 0.06;
        break;
      case Direction.down:
        leftEyeDy = center.dy + radius * 0.05;
        rightEyeDy = center.dy + radius * 0.05;
        pupilOffsetY = radius * 0.06;
        break;
      case Direction.left:
        leftEyeDx = center.dx - radius * 0.45;
        rightEyeDx = center.dx + radius * 0.1;
        pupilOffsetX = -radius * 0.06;
        break;
      case Direction.right:
        leftEyeDx = center.dx - radius * 0.1;
        rightEyeDx = center.dx + radius * 0.45;
        pupilOffsetX = radius * 0.06;
        break;
    }

    // 흰자
    final eyeRadius = radius * 0.15;
    canvas.drawCircle(Offset(leftEyeDx, leftEyeDy), eyeRadius, eyePaint);
    canvas.drawCircle(Offset(rightEyeDx, rightEyeDy), eyeRadius, eyePaint);

    // 눈동자
    final pupilRadius = radius * 0.08;
    canvas.drawCircle(
      Offset(leftEyeDx + pupilOffsetX, leftEyeDy + pupilOffsetY),
      pupilRadius,
      pupilPaint,
    );
    canvas.drawCircle(
      Offset(rightEyeDx + pupilOffsetX, rightEyeDy + pupilOffsetY),
      pupilRadius,
      pupilPaint,
    );
  }

  @override
  bool shouldRepaint(covariant GameBoardPainter oldDelegate) {
    return oldDelegate.state != state ||
        oldDelegate.lastDirection != lastDirection ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.isDarkMode != isDarkMode;
  }
}
```

---

## GameBoard 위젯

화면 크기에 맞춰 보드를 중앙에 배치하는 위젯. 패딩/마진을 적용하여 보드가 화면 가장자리에 붙지 않도록 한다.

```dart
class GameBoard extends StatelessWidget {
  final GameState state;
  final Direction lastDirection;
  final bool showGrid;
  final bool isDarkMode;

  const GameBoard({
    super.key,
    required this.state,
    this.lastDirection = Direction.down,
    this.showGrid = false,
    this.isDarkMode = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 보드 주변 여백 확보
        final availableWidth = constraints.maxWidth - 32; // 좌우 16px 패딩
        final availableHeight = constraints.maxHeight - 32; // 상하 16px 패딩

        // 화면에 맞는 타일 크기 계산
        final tileW = availableWidth / state.cols;
        final tileH = availableHeight / state.rows;
        final tileSize = tileW < tileH ? tileW : tileH;

        final boardWidth = tileSize * state.cols;
        final boardHeight = tileSize * state.rows;

        return Center(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Container(
              width: boardWidth,
              height: boardHeight,
              decoration: BoxDecoration(
                // 보드 외곽 그림자
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(2, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CustomPaint(
                  painter: GameBoardPainter(
                    state: state,
                    tileSize: tileSize,
                    lastDirection: lastDirection,
                    showGrid: showGrid,
                    isDarkMode: isDarkMode,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
```

**핵심 원칙**:
- `LayoutBuilder`로 화면 크기에 맞게 타일 크기를 동적 계산
- 가로/세로 중 작은 비율에 맞춰 정사각형 타일 유지
- 좌우상하 16px 패딩으로 보드가 화면 가장자리에 붙지 않도록 함
- `shouldRepaint`에서 state, direction, showGrid, isDarkMode 비교로 불필요한 리페인트 방지
- `ClipRRect`로 보드 모서리를 약간 둥글게 처리
- `BoxShadow`로 보드에 깊이감 부여

---

## 입력 처리

### 스와이프 (모바일) — 감도 조절 + 대각선 방지

```dart
class _GameScreenState extends State<GameScreen> {
  // 스와이프 시작 위치 저장
  Offset? _swipeStart;

  // 최소 스와이프 거리 (감도 조절)
  static const double _minSwipeDistance = 30.0;

  void _onPanStart(DragStartDetails details) {
    _swipeStart = details.localPosition;
  }

  void _onPanEnd(DragEndDetails details) {
    if (_swipeStart == null) return;
    // 스와이프 처리는 onPanUpdate에서 수행
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_swipeStart == null) return;

    final dx = details.localPosition.dx - _swipeStart!.dx;
    final dy = details.localPosition.dy - _swipeStart!.dy;
    final absDx = dx.abs();
    final absDy = dy.abs();

    // 최소 거리 미달 시 무시
    if (absDx < _minSwipeDistance && absDy < _minSwipeDistance) return;

    // 대각선 스와이프 방지: 주축 이동량이 부축의 1.5배 이상이어야 유효
    if (absDx > absDy * 1.5) {
      // 수평 스와이프
      _move(dx > 0 ? Direction.right : Direction.left);
      _swipeStart = null; // 한 번의 스와이프에 한 번만 이동
    } else if (absDy > absDx * 1.5) {
      // 수직 스와이프
      _move(dy > 0 ? Direction.down : Direction.up);
      _swipeStart = null;
    }
    // 대각선(비율 미달)이면 무시 → 손가락을 더 움직이면 재판정
  }

  // GestureDetector 적용
  Widget _buildSwipeArea(Widget child) {
    return GestureDetector(
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      child: child,
    );
  }
}
```

**개선 포인트**:
- `onVerticalDragEnd`/`onHorizontalDragEnd` 대신 `onPan*` 시리즈 사용 → 대각선 판정 가능
- `_minSwipeDistance`로 실수 터치 방지 (감도 조절 가능)
- 주축 대 부축 비율(1.5배)로 대각선 스와이프 차단
- `_swipeStart = null` 처리로 한 스와이프에 한 번만 이동

### 키보드 (데스크톱/웹)

```dart
@override
Widget build(BuildContext context) {
  return KeyboardListener(
    focusNode: _focusNode,
    autofocus: true,
    onKeyEvent: (event) {
      if (event is! KeyDownEvent) return;
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
        case LogicalKeyboardKey.keyW:
          _move(Direction.up);
          break;
        case LogicalKeyboardKey.arrowDown:
        case LogicalKeyboardKey.keyS:
          _move(Direction.down);
          break;
        case LogicalKeyboardKey.arrowLeft:
        case LogicalKeyboardKey.keyA:
          _move(Direction.left);
          break;
        case LogicalKeyboardKey.arrowRight:
        case LogicalKeyboardKey.keyD:
          _move(Direction.right);
          break;
        case LogicalKeyboardKey.keyZ:
          // Ctrl+Z 또는 Z키로 Undo
          _undo();
          break;
        case LogicalKeyboardKey.keyR:
          _restart();
          break;
      }
    },
    child: // ... 게임 보드
  );
}
```

**주의사항**:
- `FocusNode`를 반드시 `initState`에서 초기화하고 `dispose`에서 해제
- `autofocus: true`로 화면 진입 시 즉시 키보드 입력 받기
- WASD 키 추가 지원으로 양손 플레이 가능
- 모바일(스와이프)과 데스크톱(키보드) 입력을 동시에 지원

---

## 게임 화면 구성

전체 게임 화면의 레이아웃 구조. 클리어 다이얼로그, 이동 횟수 + 완성도(%) 표시, 방향 패드를 포함.

```dart
class GameScreen extends StatefulWidget {
  final int levelIndex;
  const GameScreen({super.key, required this.levelIndex});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with TickerProviderStateMixin {
  late GameState _currentState;
  final List<GameState> _history = [];
  late FocusNode _focusNode;
  Direction _lastDirection = Direction.down;

  // 애니메이션 컨트롤러 (이동 + 클리어)
  late AnimationController _moveController;
  late AnimationController _clearController;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _currentState = LevelParser.parse(defaultLevels[widget.levelIndex]);

    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );

    _clearController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _moveController.dispose();
    _clearController.dispose();
    super.dispose();
  }

  /// 이동 처리
  void _move(Direction dir) {
    if (_currentState.isCompleted) return; // 이미 클리어된 경우 무시

    setState(() {
      _history.add(_currentState);
      _currentState = _currentState.move(dir);
      _lastDirection = dir;
    });

    // 이동 애니메이션 재생
    _moveController.forward(from: 0);

    // 클리어 체크
    if (_currentState.isCompleted) {
      _showClearDialog();
    }
  }

  /// Undo 처리
  void _undo() {
    if (_history.isEmpty) return;
    setState(() {
      _currentState = _history.removeLast();
    });
  }

  /// 재시작
  void _restart() {
    setState(() {
      _history.clear();
      _currentState = LevelParser.parse(defaultLevels[widget.levelIndex]);
      _lastDirection = Direction.down;
    });
  }

  /// 완성도 계산 (목표 위에 있는 상자 / 전체 목표 수)
  double get _completionPercent {
    if (_currentState.goals.isEmpty) return 0;
    final onGoal = _currentState.goals
        .where((g) => _currentState.hasBox(g))
        .length;
    return onGoal / _currentState.goals.length;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text('레벨 ${widget.levelIndex + 1}'),
        actions: [
          // 이동 횟수 표시
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('이동: ${_currentState.moveCount}'),
            ),
          ),
          // 완성도 표시
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '${(_completionPercent * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  color: _completionPercent == 1.0
                      ? Colors.greenAccent
                      : null,
                  fontWeight: _completionPercent == 1.0
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
            ),
          ),
          // Undo 버튼
          IconButton(
            icon: const Icon(Icons.undo),
            onPressed: _history.isNotEmpty ? _undo : null,
          ),
          // 재시작 버튼
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _restart,
          ),
        ],
      ),
      body: Column(
        children: [
          // 게임 보드 (확장하여 최대 공간 차지)
          Expanded(
            child: KeyboardListener(
              focusNode: _focusNode,
              autofocus: true,
              onKeyEvent: _handleKeyEvent,
              child: _buildSwipeArea(
                GameBoard(
                  state: _currentState,
                  lastDirection: _lastDirection,
                  isDarkMode: isDark,
                ),
              ),
            ),
          ),
          // 방향 패드 (모바일용 하단 D-Pad)
          _buildDirectionPad(),
        ],
      ),
    );
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.keyW:
        _move(Direction.up);
        break;
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.keyS:
        _move(Direction.down);
        break;
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.keyA:
        _move(Direction.left);
        break;
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.keyD:
        _move(Direction.right);
        break;
      case LogicalKeyboardKey.keyZ:
        _undo();
        break;
      case LogicalKeyboardKey.keyR:
        _restart();
        break;
    }
  }
}
```

### 클리어 다이얼로그

```dart
/// 클리어 시 축하 다이얼로그 표시
void _showClearDialog() {
  // 클리어 애니메이션 재생
  _clearController.forward(from: 0);

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        title: const Text('축하합니다!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.emoji_events,
              size: 64,
              color: Color(0xFFFFD700),
            ),
            const SizedBox(height: 16),
            Text('레벨 ${widget.levelIndex + 1} 클리어!'),
            const SizedBox(height: 8),
            Text('이동 횟수: ${_currentState.moveCount}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _restart();
            },
            child: const Text('다시 하기'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              // 다음 레벨로 이동
              if (widget.levelIndex + 1 < defaultLevels.length) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => GameScreen(
                      levelIndex: widget.levelIndex + 1,
                    ),
                  ),
                );
              } else {
                Navigator.of(context).pop(); // 마지막 레벨이면 뒤로
              }
            },
            child: const Text('다음 레벨'),
          ),
        ],
      );
    },
  );
}
```

### 방향 패드 컨트롤 (모바일용 D-Pad)

모바일에서 스와이프 외에 버튼으로도 조작할 수 있도록 하단에 방향 패드를 배치.

```dart
/// 모바일용 하단 방향 패드 (D-Pad)
Widget _buildDirectionPad() {
  // 데스크톱에서는 숨김 (키보드 사용)
  if (!_isMobile()) return const SizedBox.shrink();

  const buttonSize = 56.0;
  const iconSize = 28.0;

  Widget dirButton(IconData icon, Direction dir) {
    return SizedBox(
      width: buttonSize,
      height: buttonSize,
      child: ElevatedButton(
        onPressed: () => _move(dir),
        style: ElevatedButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Icon(icon, size: iconSize),
      ),
    );
  }

  return Padding(
    padding: const EdgeInsets.only(bottom: 24, top: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 상단: 위 버튼
        dirButton(Icons.arrow_upward, Direction.up),
        const SizedBox(height: 4),
        // 중간: 좌 + 중앙 + 우 버튼
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dirButton(Icons.arrow_back, Direction.left),
            const SizedBox(width: 4),
            // 중앙: Undo 버튼 (편의 기능)
            SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: ElevatedButton(
                onPressed: _history.isNotEmpty ? _undo : null,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Icon(Icons.undo, size: iconSize),
              ),
            ),
            const SizedBox(width: 4),
            dirButton(Icons.arrow_forward, Direction.right),
          ],
        ),
        const SizedBox(height: 4),
        // 하단: 아래 버튼
        dirButton(Icons.arrow_downward, Direction.down),
      ],
    ),
  );
}

/// 모바일 환경 판별 (간단한 플랫폼 체크)
bool _isMobile() {
  // kIsWeb이면 화면 너비 기준, 아니면 플랫폼 확인
  final width = MediaQuery.of(context).size.width;
  return width < 600 ||
      Theme.of(context).platform == TargetPlatform.iOS ||
      Theme.of(context).platform == TargetPlatform.android;
}
```

---

## 애니메이션

### 이동 애니메이션

플레이어와 상자의 이동을 부드럽게 표현하기 위한 애니메이션 시스템.

```dart
class AnimatedGameBoard extends StatefulWidget {
  final GameState state;
  final GameState? previousState;
  final Direction lastDirection;
  final bool isDarkMode;

  const AnimatedGameBoard({
    super.key,
    required this.state,
    this.previousState,
    this.lastDirection = Direction.down,
    this.isDarkMode = false,
  });

  @override
  State<AnimatedGameBoard> createState() => _AnimatedGameBoardState();
}

class _AnimatedGameBoardState extends State<AnimatedGameBoard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedGameBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      // 상태가 변경되면 애니메이션 재생
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.maxWidth - 32;
            final availableHeight = constraints.maxHeight - 32;
            final tileW = availableWidth / widget.state.cols;
            final tileH = availableHeight / widget.state.rows;
            final tileSize = tileW < tileH ? tileW : tileH;
            final boardWidth = tileSize * widget.state.cols;
            final boardHeight = tileSize * widget.state.rows;

            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: SizedBox(
                  width: boardWidth,
                  height: boardHeight,
                  child: CustomPaint(
                    painter: AnimatedGameBoardPainter(
                      state: widget.state,
                      previousState: widget.previousState,
                      tileSize: tileSize,
                      lastDirection: widget.lastDirection,
                      animationProgress: _animation.value,
                      isDarkMode: widget.isDarkMode,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
```

### AnimatedGameBoardPainter — 보간 기반 이동 렌더링

```dart
class AnimatedGameBoardPainter extends CustomPainter {
  final GameState state;
  final GameState? previousState;
  final double tileSize;
  final Direction lastDirection;
  final double animationProgress; // 0.0 ~ 1.0
  final bool isDarkMode;

  AnimatedGameBoardPainter({
    required this.state,
    this.previousState,
    required this.tileSize,
    this.lastDirection = Direction.down,
    this.animationProgress = 1.0,
    this.isDarkMode = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. 배경 (바닥 + 벽 + 목표) — 항상 최종 상태 기준
    _drawStaticLayers(canvas);

    // 2. 상자 — 이동 보간 적용
    _drawBoxes(canvas);

    // 3. 플레이어 — 이동 보간 적용
    _drawAnimatedPlayer(canvas);
  }

  void _drawStaticLayers(Canvas canvas) {
    for (var r = 0; r < state.rows; r++) {
      for (var c = 0; c < state.cols; c++) {
        final rect = Rect.fromLTWH(
          c * tileSize, r * tileSize, tileSize, tileSize,
        );
        // 바닥 그리기 (체크무늬)
        _drawFloor(canvas, rect, state.floors[r][c], r, c);
        // 목표 마커
        if (state.isGoal(Position(r, c))) {
          _drawGoalMarker(canvas, rect);
        }
      }
    }
  }

  void _drawAnimatedPlayer(Canvas canvas) {
    Offset playerOffset;

    if (previousState != null && animationProgress < 1.0) {
      // 이전 위치에서 현재 위치로 보간
      final prevPos = previousState!.playerPos;
      final currPos = state.playerPos;
      final fromX = prevPos.col * tileSize + tileSize / 2;
      final fromY = prevPos.row * tileSize + tileSize / 2;
      final toX = currPos.col * tileSize + tileSize / 2;
      final toY = currPos.row * tileSize + tileSize / 2;

      playerOffset = Offset(
        fromX + (toX - fromX) * animationProgress,
        fromY + (toY - fromY) * animationProgress,
      );
    } else {
      // 애니메이션 완료 또는 이전 상태 없음
      playerOffset = Offset(
        state.playerPos.col * tileSize + tileSize / 2,
        state.playerPos.row * tileSize + tileSize / 2,
      );
    }

    final radius = tileSize * 0.35;
    final bodyPaint = Paint()..color = const Color(0xFF3498DB);
    canvas.drawCircle(playerOffset, radius, bodyPaint);

    // 눈 (방향 기반) — 간소화 버전
    final eyePaint = Paint()..color = Colors.white;
    canvas.drawCircle(
      Offset(playerOffset.dx - radius * 0.3, playerOffset.dy - radius * 0.1),
      radius * 0.15,
      eyePaint,
    );
    canvas.drawCircle(
      Offset(playerOffset.dx + radius * 0.3, playerOffset.dy - radius * 0.1),
      radius * 0.15,
      eyePaint,
    );
  }

  // _drawFloor, _drawGoalMarker, _drawBoxes 등은
  // GameBoardPainter와 동일 구조 (생략)

  @override
  bool shouldRepaint(covariant AnimatedGameBoardPainter oldDelegate) {
    return oldDelegate.animationProgress != animationProgress ||
        oldDelegate.state != state;
  }
}
```

### 클리어 축하 효과

레벨 클리어 시 화면 전체에 축하 파티클 효과를 표시.

```dart
class ClearCelebrationOverlay extends StatefulWidget {
  const ClearCelebrationOverlay({super.key});

  @override
  State<ClearCelebrationOverlay> createState() =>
      _ClearCelebrationOverlayState();
}

class _ClearCelebrationOverlayState extends State<ClearCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..forward();

    // 랜덤 파티클 생성
    final random = Random();
    _particles = List.generate(30, (i) {
      return _Particle(
        x: random.nextDouble(),
        y: random.nextDouble() * 0.3, // 상단에서 시작
        vx: (random.nextDouble() - 0.5) * 0.3,
        vy: random.nextDouble() * 0.5 + 0.3,
        color: [
          const Color(0xFFFFD700), // 금색
          const Color(0xFF2ECC71), // 초록
          const Color(0xFF3498DB), // 파랑
          const Color(0xFFE74C3C), // 빨강
          const Color(0xFFFFFFFF), // 흰색
        ][random.nextInt(5)],
        size: random.nextDouble() * 6 + 3,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return IgnorePointer(
          child: CustomPaint(
            size: MediaQuery.of(context).size,
            painter: _ParticlePainter(
              particles: _particles,
              progress: _controller.value,
            ),
          ),
        );
      },
    );
  }
}

class _Particle {
  double x, y, vx, vy;
  final Color color;
  final double size;
  _Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
  });
}

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;

  _ParticlePainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final x = (p.x + p.vx * progress) * size.width;
      final y = (p.y + p.vy * progress) * size.height;
      final opacity = (1.0 - progress).clamp(0.0, 1.0);

      final paint = Paint()
        ..color = p.color.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), p.size, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
```

---

## 방향 표시

플레이어의 마지막 이동 방향에 따라 캐릭터의 시각적 방향을 표시하는 시스템.

### 방향 상태 관리

```dart
/// 이동 방향 열거형
enum Direction { up, down, left, right }

/// GameScreen에서 방향 상태 관리
class _GameScreenState extends State<GameScreen> {
  Direction _lastDirection = Direction.down; // 기본: 정면(아래쪽)

  void _move(Direction dir) {
    setState(() {
      _lastDirection = dir; // 이동 시 방향 업데이트
      _history.add(_currentState);
      _currentState = _currentState.move(dir);
    });
  }
}
```

### 방향에 따른 플레이어 외형 변화

눈의 위치와 눈동자 방향으로 플레이어가 바라보는 방향을 표현.

| 방향 | 눈 위치 | 눈동자 오프셋 | 시각적 효과 |
|------|---------|---------------|-------------|
| 위 (up) | 약간 위로 이동 | Y축 위쪽 | 위를 올려다보는 느낌 |
| 아래 (down) | 약간 아래로 이동 | Y축 아래쪽 | 정면/아래를 보는 느낌 |
| 왼쪽 (left) | 좌측으로 치우침 | X축 왼쪽 | 왼쪽을 바라봄 |
| 오른쪽 (right) | 우측으로 치우침 | X축 오른쪽 | 오른쪽을 바라봄 |

구현 상세는 [CustomPainter 렌더링](#custompainter-렌더링)의 `_drawPlayer` 메서드 참조.

---

## 클리어 연출

레벨 클리어 시의 전체 흐름.

### 클리어 판정

```dart
/// 모든 목표 지점에 상자가 있는지 확인
bool get isCompleted {
  return goals.every((goal) => hasBox(goal));
}
```

엔진에서는 `checkWin` 함수가 모든 상자의 좌표와 목표 좌표를 비교:

```javascript
// 엔진의 승리 판정 (참고)
function checkWin(boxes, boxGoals) {
    for (let i = 0; i < boxGoals.length; i++) {
        let goal = boxGoals[i];
        if (!boxes[`${goal.x},${goal.y}`]) return false;
    }
    return true;
}
```

### 클리어 연출 순서

1. **클리어 판정** — `_move()` 후 `isCompleted` 확인
2. **축하 파티클** — `ClearCelebrationOverlay` 오버레이 표시
3. **다이얼로그** — 약간의 딜레이 후 클리어 다이얼로그 표시
4. **선택** — "다시 하기" 또는 "다음 레벨"

```dart
void _move(Direction dir) {
  if (_currentState.isCompleted) return;

  setState(() {
    _history.add(_currentState);
    _currentState = _currentState.move(dir);
    _lastDirection = dir;
  });

  if (_currentState.isCompleted) {
    // 클리어 연출 시작
    setState(() {
      _showCelebration = true;
    });

    // 파티클 효과 후 다이얼로그 표시
    Future.delayed(const Duration(milliseconds: 500), () {
      _showClearDialog();
    });
  }
}

@override
Widget build(BuildContext context) {
  return Stack(
    children: [
      // 게임 보드
      Scaffold(/* ... */),

      // 클리어 축하 효과 (오버레이)
      if (_showCelebration) const ClearCelebrationOverlay(),
    ],
  );
}
```

---

## 색상 및 스타일

### 기본 색상 팔레트 (라이트 모드)

| 요소 | 색상 코드 | 설명 |
|------|-----------|------|
| 맵 외부 배경 | `#2C2C2C` | 어두운 회색 |
| 벽 | `#8B7355` | 갈색 |
| 벽 하이라이트 | `#A89370` | 벽 상단/좌측 밝은 선 |
| 벽 그림자 | `#5A4D35` | 벽 하단/우측 어두운 선 |
| 바닥 (밝은) | `#D4C4A8` | 밝은 베이지 (체크무늬 짝수) |
| 바닥 (어두운) | `#CBBB9B` | 약간 어두운 베이지 (체크무늬 홀수) |
| 목표 마커 | `#E74C3C` | 빨간 다이아몬드 |
| 목표 글로우 | `#E74C3C` (30%) | 다이아몬드 외곽 글로우 |
| 상자 (일반) | `#E67E22` | 주황 |
| 상자 X무늬 (일반) | `#D35400` | 진한 주황 |
| 상자 (목표 위) | `#2ECC71` | 초록 (엔진의 boxOnGoal ✅ 대응) |
| 상자 X무늬 (목표 위) | `#27AE60` | 진한 초록 |
| 상자 글로우 (목표 위) | `#2ECC71` (30%) | 초록 글로우 |
| 플레이어 몸체 | `#3498DB` | 파란 원 |
| 플레이어 눈 흰자 | `#FFFFFF` | 흰색 |
| 플레이어 눈동자 | `#2C3E50` | 진한 남색 |
| 격자선 | 검정 8% 투명도 | 미세한 격자 |

### 다크 모드 색상

| 요소 | 색상 코드 | 설명 |
|------|-----------|------|
| 맵 외부 배경 | `#1A1A1A` | 더 어두운 배경 |
| 벽 | `#6B5B3E` | 어두운 갈색 |
| 벽 하이라이트 | `#8B7B5E` | 벽 밝은 선 |
| 벽 그림자 | `#4A3D28` | 벽 어두운 선 |
| 바닥 (밝은) | `#B8A88A` | 다크 체크무늬 짝수 |
| 바닥 (어두운) | `#AE9E80` | 다크 체크무늬 홀수 |
| 격자선 | 흰색 8% 투명도 | 미세한 격자 |

나머지 요소(상자, 플레이어, 목표 등)는 라이트/다크 모드에서 동일한 색상을 사용한다.
이들은 배경 위에 충분한 대비를 가지므로 별도 변경이 필요 없다.

### 테마 클래스 추출 (커스터마이징)

색상을 별도 클래스로 분리하여 테마 교체를 용이하게 하는 패턴.

```dart
class SokobanTheme {
  final Color emptyBackground;
  final Color wallColor;
  final Color wallHighlight;
  final Color wallShadow;
  final Color floorLight;
  final Color floorDark;
  final Color goalMarker;
  final Color boxNormal;
  final Color boxOnGoal;
  final Color playerBody;
  final Color playerEye;
  final Color playerPupil;

  const SokobanTheme({
    required this.emptyBackground,
    required this.wallColor,
    required this.wallHighlight,
    required this.wallShadow,
    required this.floorLight,
    required this.floorDark,
    required this.goalMarker,
    required this.boxNormal,
    required this.boxOnGoal,
    required this.playerBody,
    required this.playerEye,
    required this.playerPupil,
  });

  /// 라이트 모드 기본 테마
  static const light = SokobanTheme(
    emptyBackground: Color(0xFF2C2C2C),
    wallColor: Color(0xFF8B7355),
    wallHighlight: Color(0xFFA89370),
    wallShadow: Color(0xFF5A4D35),
    floorLight: Color(0xFFD4C4A8),
    floorDark: Color(0xFFCBBB9B),
    goalMarker: Color(0xFFE74C3C),
    boxNormal: Color(0xFFE67E22),
    boxOnGoal: Color(0xFF2ECC71),
    playerBody: Color(0xFF3498DB),
    playerEye: Color(0xFFFFFFFF),
    playerPupil: Color(0xFF2C3E50),
  );

  /// 다크 모드 기본 테마
  static const dark = SokobanTheme(
    emptyBackground: Color(0xFF1A1A1A),
    wallColor: Color(0xFF6B5B3E),
    wallHighlight: Color(0xFF8B7B5E),
    wallShadow: Color(0xFF4A3D28),
    floorLight: Color(0xFFB8A88A),
    floorDark: Color(0xFFAE9E80),
    goalMarker: Color(0xFFE74C3C),
    boxNormal: Color(0xFFE67E22),
    boxOnGoal: Color(0xFF2ECC71),
    playerBody: Color(0xFF3498DB),
    playerEye: Color(0xFFFFFFFF),
    playerPupil: Color(0xFF2C3E50),
  );
}
```

사용 시 `GameBoardPainter` 생성자에 `SokobanTheme`을 주입하여 색상 참조:

```dart
GameBoardPainter(
  state: state,
  tileSize: tileSize,
  theme: isDarkMode ? SokobanTheme.dark : SokobanTheme.light,
  // ...
)
```
