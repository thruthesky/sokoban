/// 이동 방향 (상하좌우)
enum Direction {
  up(-1, 0),
  down(1, 0),
  left(0, -1),
  right(0, 1);

  final int dRow;
  final int dCol;

  const Direction(this.dRow, this.dCol);

  /// 반대 방향
  Direction get opposite => switch (this) {
        Direction.up => Direction.down,
        Direction.down => Direction.up,
        Direction.left => Direction.right,
        Direction.right => Direction.left,
      };
}
