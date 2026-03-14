import 'lib/game/level_parser.dart';
import 'lib/game/deadlock_detector.dart';
import 'lib/data/levels.dart';
import 'lib/models/direction.dart';

int p = 0, f = 0;
void c(bool ok, String m) {
  if (ok) {
    p++;
  } else {
    f++;
    // ignore: avoid_print
    print('FAIL: $m');
  }
}

void main() {
  // 모든 레벨: 파싱 + 초기 데드락 없음 + 이동 가능
  for (int i = 0; i < defaultLevels.length; i++) {
    try {
      final s = LevelParser.parse(defaultLevels[i]);
      c(s.boxes.length == s.goals.length, 'L${i + 1} 상자=목표');
      c(!s.isCompleted, 'L${i + 1} 미완성');
      c(Direction.values.any((d) => s.tryMove(d) != null), 'L${i + 1} 이동가능');
      final dl = DeadlockDetector.detectDeadlocks(s);
      c(dl.isEmpty, 'L${i + 1} 초기데드락없음 ($dl)');
    } catch (e) {
      c(false, 'L${i + 1} 파싱실패: $e');
    }
  }

  // 레벨 5: 첫 이동 후 데드락 없음 확인
  final s5 = LevelParser.parse(defaultLevels[4]);
  for (final dir in Direction.values) {
    final ns = s5.tryMove(dir);
    if (ns != null) {
      final dl = DeadlockDetector.detectDeadlocks(ns);
      c(dl.isEmpty, 'L5 ${dir.name}이동후 데드락없음 ($dl)');
    }
  }

  // 레벨 1 클리어
  var s1 = LevelParser.parse(defaultLevels[0]);
  s1 = s1.tryMove(Direction.up)!;
  s1 = s1.tryMove(Direction.up)!;
  c(s1.isCompleted, 'L1 클리어');

  // 레벨 2 클리어
  var s2 = LevelParser.parse(defaultLevels[1]);
  s2 = s2.tryMove(Direction.up)!;
  s2 = s2.tryMove(Direction.left)!;
  s2 = s2.tryMove(Direction.down)!;
  c(s2.isCompleted, 'L2 클리어');

  // Undo/Redo
  var u = LevelParser.parse(defaultLevels[0]);
  final orig = u.playerPos;
  u = u.tryMove(Direction.up)!;
  u = u.undoMove()!;
  c(u.playerPos == orig, 'Undo');
  u = u.redoMove()!;
  c(u.moveCount == 1, 'Redo');

  // ignore: avoid_print
  print('\n=== $p 통과, $f 실패 ===');
  if (f > 0) throw Exception('$f개 실패!');
}
