import 'direction.dart';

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

  @override
  String toString() => 'Position($row, $col)';
}
