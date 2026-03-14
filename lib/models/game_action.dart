import 'direction.dart';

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
