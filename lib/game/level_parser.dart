import '../models/tile_type.dart';
import '../models/position.dart';
import 'game_state.dart';

/// XSB 형식 레벨 파서
class LevelParser {
  /// XSB 형식 문자열을 GameState로 변환.
  /// 파싱 실패 시 예외를 던짐.
  static GameState parse(String levelString) {
    if (levelString.trim().isEmpty) {
      throw const FormatException('레벨 데이터가 비어 있습니다');
    }

    final lines = levelString.split('\n').where((l) => l.isNotEmpty).toList();

    if (lines.length < 3) {
      throw const FormatException('레벨 높이가 너무 작습니다 (최소 3행)');
    }

    final rows = lines.length;
    final cols = lines.map((l) => l.length).reduce((a, b) => a > b ? a : b);

    if (cols < 3) {
      throw const FormatException('레벨 너비가 너무 작습니다 (최소 3열)');
    }

    // 격자 파싱
    final floors = List.generate(
      rows,
      (r) => List.generate(cols, (c) => FloorType.empty),
    );
    final boxes = <Position>{};
    final goals = <Position>{};
    Position? playerPos;
    int playerCount = 0;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < lines[r].length; c++) {
        final char = lines[r][c];
        final pos = Position(r, c);

        switch (char) {
          case '#':
            floors[r][c] = FloorType.wall;
            break;
          case ' ':
          case '-':
            floors[r][c] = FloorType.floor;
            break;
          case '.':
            floors[r][c] = FloorType.goal;
            goals.add(pos);
            break;
          case '\$':
            floors[r][c] = FloorType.floor;
            boxes.add(pos);
            break;
          case '*':
            // 목표 위의 상자
            floors[r][c] = FloorType.goal;
            goals.add(pos);
            boxes.add(pos);
            break;
          case '@':
            floors[r][c] = FloorType.floor;
            playerPos = pos;
            playerCount++;
            break;
          case '+':
            // 목표 위의 플레이어
            floors[r][c] = FloorType.goal;
            goals.add(pos);
            playerPos = pos;
            playerCount++;
            break;
          default:
            floors[r][c] = FloorType.floor;
            break;
        }
      }
    }

    // 검증
    final errors = <String>[];
    if (playerCount == 0) {
      errors.add('플레이어(@, +)가 레벨에 없습니다');
    } else if (playerCount > 1) {
      errors.add('플레이어가 $playerCount개 존재합니다 (1개여야 함)');
    }
    if (boxes.isEmpty) {
      errors.add('상자(\$, *)가 레벨에 없습니다');
    }
    if (goals.isEmpty) {
      errors.add('목표(., *, +)가 레벨에 없습니다');
    }
    if (boxes.length != goals.length) {
      errors.add(
        '상자(${boxes.length}개)와 목표(${goals.length}개)의 개수가 다릅니다',
      );
    }

    if (errors.isNotEmpty) {
      throw FormatException('레벨 파싱 실패: ${errors.join(", ")}');
    }

    return GameState(
      floors: floors,
      playerPos: playerPos!,
      boxes: boxes,
      goals: goals,
      rows: rows,
      cols: cols,
    );
  }
}
