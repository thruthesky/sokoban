import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/direction.dart';
import '../models/position.dart';
import '../game/game_state.dart';
import '../game/level_parser.dart';
import '../game/deadlock_detector.dart';
import '../data/levels.dart';
import 'game_board.dart';

/// 게임 화면
class GameScreen extends StatefulWidget {
  final int levelIndex;
  const GameScreen({super.key, required this.levelIndex});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late GameState _currentState;
  late GameState _initialState; // 재시작용 초기 상태
  late FocusNode _focusNode;
  Direction _lastDirection = Direction.down;
  Set<Position> _deadlockedBoxes = {};

  // 스와이프 시작 위치
  Offset? _swipeStart;
  static const double _minSwipeDistance = 30.0;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _initialState = LevelParser.parse(defaultLevels[widget.levelIndex]);
    _currentState = _initialState;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// Undo 가능 여부
  bool get _canUndo => _currentState.actions.isNotEmpty;

  /// Redo 가능 여부
  bool get _canRedo => _currentState.undoneActions.isNotEmpty;

  /// 이동 처리
  void _move(Direction dir) {
    if (_currentState.isCompleted) return;

    final newState = _currentState.tryMove(dir);
    if (newState != null) {
      setState(() {
        _currentState = newState;
        _lastDirection = dir;
        _deadlockedBoxes = DeadlockDetector.detectDeadlocks(_currentState);
      });

      if (_currentState.isCompleted) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) _showClearDialog();
        });
      }
    }
  }

  /// Undo 처리 (1칸)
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

  /// Redo 처리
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

  /// 재시작
  void _restart() {
    setState(() {
      _currentState = _initialState;
      _lastDirection = Direction.down;
      _deadlockedBoxes = {};
    });
  }

  /// 완성도 계산
  double get _completionPercent {
    if (_currentState.goals.isEmpty) return 0;
    return _currentState.completionRate;
  }

  /// 키보드 입력 처리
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
      case LogicalKeyboardKey.keyY:
        _redo();
        break;
      case LogicalKeyboardKey.keyR:
        _restart();
        break;
      default:
        break;
    }
  }

  /// 스와이프 입력 처리
  void _onPanStart(DragStartDetails details) {
    _swipeStart = details.localPosition;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_swipeStart == null) return;

    final dx = details.localPosition.dx - _swipeStart!.dx;
    final dy = details.localPosition.dy - _swipeStart!.dy;
    final absDx = dx.abs();
    final absDy = dy.abs();

    if (absDx < _minSwipeDistance && absDy < _minSwipeDistance) return;

    // 대각선 방지: 주축이 부축의 1.5배 이상이어야 유효
    if (absDx > absDy * 1.5) {
      _move(dx > 0 ? Direction.right : Direction.left);
      _swipeStart = null;
    } else if (absDy > absDx * 1.5) {
      _move(dy > 0 ? Direction.down : Direction.up);
      _swipeStart = null;
    }
  }

  void _onPanEnd(DragEndDetails details) {
    _swipeStart = null;
  }

  /// 클리어 다이얼로그
  void _showClearDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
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
              Text('이동: ${_currentState.moveCount}회  |  밀기: ${_currentState.pushCount}회'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _restart();
              },
              child: const Text('다시 하기'),
            ),
            if (widget.levelIndex + 1 < defaultLevels.length)
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => GameScreen(
                        levelIndex: widget.levelIndex + 1,
                      ),
                    ),
                  );
                },
                child: const Text('다음 레벨'),
              ),
          ],
        );
      },
    );
  }

  /// 모바일 환경 판별
  bool _isMobile() {
    final width = MediaQuery.of(context).size.width;
    return width < 600 ||
        Theme.of(context).platform == TargetPlatform.iOS ||
        Theme.of(context).platform == TargetPlatform.android;
  }

  /// 방향 패드 (모바일용 D-Pad)
  Widget _buildDirectionPad() {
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
          dirButton(Icons.arrow_upward, Direction.up),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              dirButton(Icons.arrow_back, Direction.left),
              const SizedBox(width: 4),
              SizedBox(
                width: buttonSize,
                height: buttonSize,
                child: ElevatedButton(
                  onPressed: _canUndo ? _undo : null,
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
          dirButton(Icons.arrow_downward, Direction.down),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text('레벨 ${widget.levelIndex + 1}'),
        actions: [
          // 이동/밀기 횟수 표시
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
                  color: _completionPercent == 1.0 ? Colors.greenAccent : null,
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
            onPressed: _canUndo ? _undo : null,
          ),
          // Redo 버튼
          IconButton(
            icon: const Icon(Icons.redo),
            onPressed: _canRedo ? _redo : null,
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
          // 데드락 경고
          if (_deadlockedBoxes.isNotEmpty)
            Container(
              width: double.infinity,
              color: isDark ? Colors.red.shade900 : Colors.red.shade100,
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
              child: Text(
                '데드락 감지! Undo(되돌리기)를 사용하세요.',
                style: TextStyle(
                  color: isDark ? Colors.red.shade200 : Colors.red,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          // 게임 보드
          Expanded(
            child: KeyboardListener(
              focusNode: _focusNode,
              autofocus: true,
              onKeyEvent: _handleKeyEvent,
              child: GestureDetector(
                onPanStart: _onPanStart,
                onPanUpdate: _onPanUpdate,
                onPanEnd: _onPanEnd,
                child: GameBoard(
                  state: _currentState,
                  lastDirection: _lastDirection,
                  isDarkMode: isDark,
                  deadlockedBoxes: _deadlockedBoxes,
                ),
              ),
            ),
          ),
          // 방향 패드
          _buildDirectionPad(),
        ],
      ),
    );
  }
}
