# 레벨 데이터 레퍼런스

## 목차

1. [XSB 레벨 형식](#xsb-레벨-형식)
2. [엔진 레벨 생성 분석](#엔진-레벨-생성-분석)
3. [Flutter용 랜덤 레벨 생성](#flutter용-랜덤-레벨-생성)
4. [레벨 파서 구현](#레벨-파서-구현)
5. [레벨 검증](#레벨-검증)
6. [기본 레벨 데이터](#기본-레벨-데이터)
7. [레벨 추가 방법](#레벨-추가-방법)

---

## XSB 레벨 형식

Sokoban 레벨의 국제 표준 텍스트 형식. 각 문자가 하나의 타일을 나타낸다.

### 표준 XSB 문자 매핑

| 문자 | 의미 | 바닥 레이어 | 오브젝트 레이어 | 설명 |
|------|------|------------|----------------|------|
| `#` | 벽 | Wall | - | 이동 불가 |
| ` ` (공백) | 바닥 | Floor | - | 이동 가능 |
| `-` | 바닥 (명시적) | Floor | - | 일부 형식에서 사용 |
| `.` | 목표 지점 | Goal | - | 상자를 놓아야 할 위치 |
| `$` | 상자 | Floor | Box | 밀어서 이동 가능 |
| `*` | 목표 위의 상자 | Goal | Box | 목표에 도달한 상자 |
| `@` | 플레이어 | Floor | Player | 조작 대상 |
| `+` | 목표 위의 플레이어 | Goal | Player | 목표 위에 서 있는 플레이어 |

### 엔진의 XSB 매핑 분석

오픈소스 엔진(Sokoban-Engine)의 `generate.js`에서는 XSB 문자를 이모지로 변환할 때 다음과 같이 처리한다:

| XSB 문자 | 엔진 변환 결과 | 비고 |
|----------|--------------|------|
| `#` | wall 이모지 | 정상 |
| `@` | player 이모지 | 정상 |
| `$` | box 이모지 | 정상 |
| `.` | goal 이모지 | 정상 |
| `+` | goal 이모지만 생성 | **주의**: 플레이어 정보 소실 가능 — 엔진은 goal로만 변환 |
| `*` | goal 이모지만 생성 | **주의**: 상자 정보 소실 — 엔진은 goal로만 변환 (버그 가능성) |
| ` ` | floor 이모지 | 정상 |

**엔진의 `+` 처리 문제점**:
- 표준 XSB에서 `+`는 "목표 위의 플레이어"를 의미
- 엔진은 이를 단순히 goal로만 변환하여 플레이어 위치 정보가 누락될 수 있음
- 다만 생성기가 만드는 레벨에서는 `+`가 거의 발생하지 않아 실질적 문제가 적음

**엔진의 `*` 처리 문제점**:
- 표준 XSB에서 `*`는 "목표 위의 상자"를 의미 (goal + box)
- 엔진은 goal로만 변환하여 상자 정보가 소실됨
- 생성 직후의 레벨에서는 상자가 목표 위에 있는 경우가 드물어 문제가 가려짐
- **우리 구현에서는 반드시 `*`를 goal + box 이중 등록으로 처리해야 함**

### XSB 형식 규칙

- 각 줄은 맵의 한 행을 나타냄
- 줄 끝의 공백은 생략 가능 (파서에서 최대 너비에 맞춰 패딩)
- 플레이어(`@` 또는 `+`)는 정확히 하나만 존재해야 함
- 상자(`$`, `*`)와 목표(`.`, `*`, `+`)의 개수는 같아야 함
- 빈 줄은 레벨 구분자로 사용됨 (멀티 레벨 파일)

---

## 엔진 레벨 생성 분석

오픈소스 엔진(Sokoban-Engine)의 `generate.js`는 `sokoban-generator` 라이브러리를 활용하여 랜덤 레벨을 생성한다.

### 생성 흐름

```
generate(width, height, options)
    ↓
sokoban-generator로 레벨 생성 시도
    ↓ (실패 시)
재귀 호출로 무한 재시도
    ↓ (성공 시)
XSB 문자 → 이모지 변환
    ↓
상자/플레이어 개수 검증
    ↓ (부적합 시)
재생성
    ↓ (적합 시)
레벨 반환
```

### 생성 옵션

```javascript
// 엔진의 생성 옵션 구조
let opts = {
    width: width,       // 격자 너비 (최소 5)
    height: height,     // 격자 높이 (최소 5)
    boxes: options.boxes, // 상자 개수 (최소 1, 최대 width*height)
    minWalls: 3,        // 최소 벽 개수 (기본값 3)
    attempts: 5000,     // 생성 시도 횟수 (기본값 5000)
    seed: Date.now(),   // 랜덤 시드
    initialPosition: {  // 플레이어 시작 위치 (랜덤)
        x: Math.floor(Math.random() * width),
        y: Math.floor(Math.random() * height),
    },
    type: "class",      // 반환 타입
};
```

### 옵션 상세 설명

| 옵션 | 타입 | 기본값 | 설명 |
|------|------|--------|------|
| `width` | int | 필수 | 격자 너비. 최소 5 권장 |
| `height` | int | 필수 | 격자 높이. 최소 5 권장 |
| `boxes` | int | 필수 | 상자 개수. 1 이상 |
| `minWalls` | int | 3 | 최소 벽 블록 수. 낮을수록 개방적 |
| `attempts` | int | 5000 | 생성 시도 횟수. 높을수록 성공률 증가 |
| `seed` | int | Date.now() | 재현 가능한 레벨을 위한 시드 |
| `initialPosition` | {x, y} | 랜덤 | 플레이어 초기 위치 |
| `type` | string | "class" | 반환 형식 ("class" 사용) |

### 재귀 재시도 패턴

```javascript
// 엔진의 재시도 로직
function generate(width, height, options, boxesLastTiles) {
    // ... 옵션 설정 ...
    let level = generateSokobanLevel(opts);

    // 생성 실패 시 재귀적으로 재시도 (무한 반복 가능)
    if (level === null) {
        return generate(width, height, options, boxesLastTiles);
    }

    level = level._data._data; // 2D 배열 추출

    // XSB → 이모지 변환 후 검증
    // 상자/플레이어 개수 부적합 시 재생성
}
```

**주의사항**:
- 재귀 재시도는 스택 오버플로 위험이 있음
- Flutter/Dart 구현에서는 반복문 + 최대 시도 횟수 제한으로 대체해야 함
- 크기가 너무 크거나 상자가 너무 많으면 생성이 매우 오래 걸림

### 엔진의 레벨 데이터 구조

```javascript
// 엔진 내부: 2D 문자열 배열 (이모지)
// level[row][col] = "🧱" | "🟫" | "📦" | "❌" | "😀" 등

// 우리(Flutter) 내부:
// floors: List<List<FloorType>>  (2D 배열, FloorType enum)
// boxes: Set<Position>           (상자 위치 집합)
// goals: Set<Position>           (목표 위치 집합)
// playerPos: Position            (플레이어 위치)
```

---

## Flutter용 랜덤 레벨 생성

엔진의 생성 로직을 참고하여 Dart로 구현한 간단한 랜덤 레벨 생성 알고리즘.

### 기본 구현

```dart
import 'dart:math';

/// 랜덤 레벨 생성 설정
class LevelGeneratorConfig {
  final int width;         // 격자 너비 (최소 5)
  final int height;        // 격자 높이 (최소 5)
  final int boxCount;      // 상자 개수 (최소 1)
  final int minWalls;      // 최소 벽 개수 (기본 3)
  final int maxAttempts;   // 최대 시도 횟수 (기본 500)
  final int? seed;         // 랜덤 시드 (null이면 자동)

  const LevelGeneratorConfig({
    required this.width,
    required this.height,
    required this.boxCount,
    this.minWalls = 3,
    this.maxAttempts = 500,
    this.seed,
  })  : assert(width >= 5, '너비는 5 이상이어야 합니다'),
        assert(height >= 5, '높이는 5 이상이어야 합니다'),
        assert(boxCount >= 1, '상자는 1개 이상이어야 합니다');
}

/// 간단한 랜덤 레벨 생성기
class SimpleLevelGenerator {
  final LevelGeneratorConfig config;
  late final Random _random;

  SimpleLevelGenerator(this.config) {
    _random = config.seed != null ? Random(config.seed) : Random();
  }

  /// 레벨 생성 시도. 실패 시 null 반환
  String? generate() {
    for (int attempt = 0; attempt < config.maxAttempts; attempt++) {
      final result = _tryGenerate();
      if (result != null) return result;
    }
    return null; // 최대 시도 횟수 초과
  }

  /// 단일 생성 시도
  String? _tryGenerate() {
    final w = config.width;
    final h = config.height;

    // 격자 초기화 (모두 벽)
    final grid = List.generate(h, (_) => List.filled(w, '#'));

    // 내부 영역을 바닥으로 설정
    for (int r = 1; r < h - 1; r++) {
      for (int c = 1; c < w - 1; c++) {
        grid[r][c] = ' ';
      }
    }

    // 내부에 랜덤 벽 추가
    final innerCells = <(int, int)>[];
    for (int r = 1; r < h - 1; r++) {
      for (int c = 1; c < w - 1; c++) {
        innerCells.add((r, c));
      }
    }
    innerCells.shuffle(_random);

    final wallCount = config.minWalls +
        _random.nextInt((innerCells.length * 0.2).toInt().clamp(1, 10));

    for (int i = 0; i < wallCount && i < innerCells.length; i++) {
      final (r, c) = innerCells[i];
      grid[r][c] = '#';
    }

    // 빈 셀 수집 (벽이 아닌 내부 셀)
    final emptyCells = <(int, int)>[];
    for (int r = 1; r < h - 1; r++) {
      for (int c = 1; c < w - 1; c++) {
        if (grid[r][c] == ' ') {
          emptyCells.add((r, c));
        }
      }
    }

    // 플레이어 + 상자 + 목표에 필요한 최소 셀 수 확인
    // 상자와 목표는 같은 위치일 수 없음 (시작 시), 플레이어도 별도 위치
    final needed = 1 + config.boxCount * 2;
    if (emptyCells.length < needed) return null;

    emptyCells.shuffle(_random);

    // 플레이어 배치
    final (pr, pc) = emptyCells[0];
    grid[pr][pc] = '@';

    // 상자 배치
    for (int i = 0; i < config.boxCount; i++) {
      final (br, bc) = emptyCells[1 + i];
      grid[br][bc] = '\$';
    }

    // 목표 배치
    for (int i = 0; i < config.boxCount; i++) {
      final (gr, gc) = emptyCells[1 + config.boxCount + i];
      grid[gr][gc] = '.';
    }

    // 연결성 검사 (플레이어가 모든 상자에 도달 가능한지)
    if (!_isConnected(grid, pr, pc)) return null;

    // XSB 문자열로 변환
    return grid.map((row) => row.join()).join('\n');
  }

  /// BFS로 플레이어 위치에서 모든 상자/목표에 도달 가능한지 검사
  bool _isConnected(List<List<String>> grid, int startR, int startC) {
    final h = grid.length;
    final w = grid[0].length;
    final visited = List.generate(h, (_) => List.filled(w, false));
    final queue = <(int, int)>[(startR, startC)];
    visited[startR][startC] = true;

    final dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)];

    while (queue.isNotEmpty) {
      final (cr, cc) = queue.removeAt(0);
      for (final (dr, dc) in dirs) {
        final nr = cr + dr;
        final nc = cc + dc;
        if (nr >= 0 && nr < h && nc >= 0 && nc < w &&
            !visited[nr][nc] && grid[nr][nc] != '#') {
          visited[nr][nc] = true;
          queue.add((nr, nc));
        }
      }
    }

    // 모든 상자와 목표가 도달 가능한지 확인
    for (int r = 0; r < h; r++) {
      for (int c = 0; c < w; c++) {
        if ((grid[r][c] == '\$' || grid[r][c] == '.' ||
             grid[r][c] == '*' || grid[r][c] == '+') &&
            !visited[r][c]) {
          return false;
        }
      }
    }
    return true;
  }
}
```

### 사용 예시

```dart
// 7x7 격자에 상자 2개인 레벨 생성
final generator = SimpleLevelGenerator(
  LevelGeneratorConfig(
    width: 7,
    height: 7,
    boxCount: 2,
    minWalls: 3,
    maxAttempts: 500,
  ),
);

final levelString = generator.generate();
if (levelString != null) {
  final gameState = LevelParser.parse(levelString);
  // 게임 시작
} else {
  // 생성 실패 — 설정 조정 필요
  print('레벨 생성에 실패했습니다.');
}
```

### 난이도별 권장 설정

| 난이도 | 격자 크기 | 상자 수 | minWalls | 비고 |
|--------|----------|---------|----------|------|
| 입문 | 5x5 ~ 6x6 | 1 | 2~3 | 초보자용, 단순 경로 |
| 쉬움 | 6x6 ~ 7x7 | 2 | 3~4 | 기본 퍼즐 감각 필요 |
| 보통 | 7x7 ~ 8x8 | 3 | 4~6 | 순서 고려 필요 |
| 어려움 | 8x8 ~ 10x10 | 4~5 | 5~8 | 복잡한 경로 탐색 |
| 매우 어려움 | 10x10+ | 6+ | 8+ | 숙련자 전용 |

### 생성 품질 한계

간단한 랜덤 생성기의 한계점:

1. **풀이 가능성 미보장**: 연결성만 검사하며, 실제로 상자를 밀어서 풀 수 있는지는 미검증
2. **난이도 제어 어려움**: 벽 배치가 랜덤이라 난이도 편차가 큼
3. **데드락 미검사**: 상자가 코너에 끼는 등의 불가능 상태 미확인

**개선 방향**:
- 역방향 생성 (완성 상태에서 역으로 이동하여 시작 상태 도출)
- 풀이 검증기(solver) 통합
- `sokoban-generator` 같은 전문 라이브러리의 Dart 포팅

---

## 레벨 파서 구현

XSB 문자열을 GameState로 변환하는 파서. 엔진의 문자 매핑과 일치하도록 보강하고, 에러 처리를 추가한 버전.

### 파서 코드

```dart
/// 레벨 파싱 결과
class ParseResult {
  final GameState? gameState;
  final List<String> errors;
  final List<String> warnings;

  ParseResult({this.gameState, this.errors = const [], this.warnings = const []});

  bool get isValid => gameState != null && errors.isEmpty;
}

/// XSB 형식 레벨 파서
class LevelParser {
  /// XSB 형식 문자열을 GameState로 변환
  /// 파싱 실패 시 예외를 던짐
  static GameState parse(String levelString) {
    final result = tryParse(levelString);
    if (!result.isValid) {
      throw FormatException(
        '레벨 파싱 실패: ${result.errors.join(", ")}',
      );
    }
    return result.gameState!;
  }

  /// XSB 형식 문자열을 파싱 시도. 에러 정보 포함 결과 반환
  static ParseResult tryParse(String levelString) {
    final errors = <String>[];
    final warnings = <String>[];

    // 빈 입력 검사
    if (levelString.trim().isEmpty) {
      return ParseResult(errors: ['레벨 데이터가 비어 있습니다']);
    }

    final lines = levelString.split('\n').where((l) => l.isNotEmpty).toList();

    // 최소 크기 검사
    if (lines.length < 3) {
      return ParseResult(errors: ['레벨 높이가 너무 작습니다 (최소 3행)']);
    }

    final rows = lines.length;
    final cols = lines.map((l) => l.length).reduce((a, b) => a > b ? a : b);

    if (cols < 3) {
      return ParseResult(errors: ['레벨 너비가 너무 작습니다 (최소 3열)']);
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
            // 벽
            floors[r][c] = FloorType.wall;
            break;

          case ' ':
          case '-':
            // 바닥 (공백 또는 명시적 '-')
            floors[r][c] = FloorType.floor;
            break;

          case '.':
            // 목표 지점
            floors[r][c] = FloorType.goal;
            goals.add(pos);
            break;

          case '\$':
            // 상자 (바닥 위)
            floors[r][c] = FloorType.floor;
            boxes.add(pos);
            break;

          case '*':
            // 목표 위의 상자 — 엔진과 달리 goal + box 이중 등록
            floors[r][c] = FloorType.goal;
            goals.add(pos);
            boxes.add(pos);
            break;

          case '@':
            // 플레이어 (바닥 위)
            floors[r][c] = FloorType.floor;
            playerPos = pos;
            playerCount++;
            break;

          case '+':
            // 목표 위의 플레이어 — 엔진과 달리 goal + player 이중 등록
            floors[r][c] = FloorType.goal;
            goals.add(pos);
            playerPos = pos;
            playerCount++;
            break;

          default:
            // 알 수 없는 문자 — 바닥으로 처리하고 경고
            floors[r][c] = FloorType.floor;
            warnings.add('알 수 없는 문자 \'$char\' (행:$r, 열:$c) → 바닥으로 처리');
            break;
        }
      }
    }

    // 검증
    if (playerCount == 0) {
      errors.add('플레이어(@, +)가 레벨에 없습니다');
    } else if (playerCount > 1) {
      errors.add('플레이어가 ${playerCount}개 존재합니다 (1개여야 함)');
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
      return ParseResult(errors: errors, warnings: warnings);
    }

    return ParseResult(
      gameState: GameState(
        floors: floors,
        playerPos: playerPos!,
        boxes: boxes,
        goals: goals,
        rows: rows,
        cols: cols,
      ),
      warnings: warnings,
    );
  }

  /// 여러 레벨이 포함된 파일을 파싱 (빈 줄로 구분)
  static List<ParseResult> parseMultiLevel(String fileContent) {
    final levels = <ParseResult>[];
    final buffer = StringBuffer();

    for (final line in fileContent.split('\n')) {
      if (line.trim().isEmpty && buffer.isNotEmpty) {
        // 빈 줄 → 레벨 구분
        levels.add(tryParse(buffer.toString()));
        buffer.clear();
      } else if (line.trim().isNotEmpty) {
        buffer.writeln(line);
      }
    }

    // 마지막 레벨
    if (buffer.isNotEmpty) {
      levels.add(tryParse(buffer.toString()));
    }

    return levels;
  }

  /// GameState를 XSB 문자열로 직렬화 (저장/내보내기용)
  static String toXsb(GameState state) {
    final buffer = StringBuffer();

    for (int r = 0; r < state.rows; r++) {
      for (int c = 0; c < state.cols; c++) {
        final pos = Position(r, c);
        final isWall = state.floors[r][c] == FloorType.wall;
        final isGoal = state.goals.contains(pos);
        final isBox = state.boxes.contains(pos);
        final isPlayer = state.playerPos == pos;

        if (isWall) {
          buffer.write('#');
        } else if (isPlayer && isGoal) {
          buffer.write('+');
        } else if (isPlayer) {
          buffer.write('@');
        } else if (isBox && isGoal) {
          buffer.write('*');
        } else if (isBox) {
          buffer.write('\$');
        } else if (isGoal) {
          buffer.write('.');
        } else {
          buffer.write(' ');
        }
      }
      if (r < state.rows - 1) buffer.write('\n');
    }

    return buffer.toString();
  }
}
```

### 핵심 로직

- 각 문자를 **바닥 레이어**(FloorType)와 **오브젝트 레이어**(boxes, goals, playerPos)로 분리하여 파싱
- `*` (목표 위 상자)는 goal + box 두 레이어에 모두 등록 — **엔진의 누락 버그 수정**
- `+` (목표 위 플레이어)는 goal + player 두 레이어에 모두 등록 — **엔진의 누락 버그 수정**
- 줄 길이가 다를 경우 최대 너비에 맞춰 empty로 패딩됨
- `tryParse()`는 에러와 경고를 분리하여 반환, `parse()`는 에러 시 예외 발생
- `parseMultiLevel()`로 여러 레벨이 포함된 .sok/.xsb 파일을 일괄 파싱 가능
- `toXsb()`로 게임 상태를 XSB 문자열로 역변환 가능 (저장/공유용)

---

## 레벨 검증

레벨이 유효한지 확인하는 검증 로직. 파서의 기본 검증 외에 추가적인 게임 논리 검증을 수행한다.

### 기본 검증 (파서 내장)

파서에서 자동으로 수행하는 검증:

| 검증 항목 | 조건 | 에러 유형 |
|----------|------|----------|
| 플레이어 존재 | `@` 또는 `+`가 정확히 1개 | 필수 |
| 상자 존재 | `$` 또는 `*`가 1개 이상 | 필수 |
| 목표 존재 | `.`, `*`, `+`가 1개 이상 | 필수 |
| 상자-목표 개수 일치 | `boxes.length == goals.length` | 필수 |
| 최소 크기 | 3행 x 3열 이상 | 필수 |

### 고급 검증

```dart
/// 레벨 고급 검증기
class LevelValidator {
  /// 레벨의 유효성을 종합적으로 검증
  static ValidationResult validate(GameState state) {
    final errors = <String>[];
    final warnings = <String>[];

    // 1. 플레이어가 모든 상자에 도달 가능한지 검사
    final reachable = _getReachableCells(state, state.playerPos);

    for (final box in state.boxes) {
      if (!reachable.contains(box)) {
        errors.add('상자(${box.row},${box.col})에 플레이어가 도달할 수 없습니다');
      }
    }

    for (final goal in state.goals) {
      if (!reachable.contains(goal)) {
        warnings.add('목표(${goal.row},${goal.col})에 플레이어가 도달할 수 없습니다');
      }
    }

    // 2. 데드락 상태의 상자 검사 (코너 데드락)
    for (final box in state.boxes) {
      if (!state.goals.contains(box) && _isCornerDeadlock(state, box)) {
        errors.add('상자(${box.row},${box.col})가 코너에 갇혀 있습니다 (데드락)');
      }
    }

    // 3. 벽으로 완전히 둘러싸여 있는지 검사
    if (!_isEnclosed(state)) {
      warnings.add('맵이 벽으로 완전히 둘러싸여 있지 않습니다');
    }

    // 4. 도달 불가능한 빈 공간 경고
    final totalFloors = _countFloors(state);
    if (reachable.length < totalFloors) {
      warnings.add(
        '도달 불가능한 빈 공간이 ${totalFloors - reachable.length}칸 있습니다',
      );
    }

    return ValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      warnings: warnings,
    );
  }

  /// BFS로 플레이어 위치에서 도달 가능한 모든 셀 계산
  static Set<Position> _getReachableCells(GameState state, Position start) {
    final visited = <Position>{start};
    final queue = <Position>[start];
    final dirs = [
      Position(-1, 0), Position(1, 0),
      Position(0, -1), Position(0, 1),
    ];

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final dir in dirs) {
        final next = Position(current.row + dir.row, current.col + dir.col);
        if (next.row >= 0 && next.row < state.rows &&
            next.col >= 0 && next.col < state.cols &&
            !visited.contains(next) &&
            state.floors[next.row][next.col] != FloorType.wall) {
          visited.add(next);
          queue.add(next);
        }
      }
    }
    return visited;
  }

  /// 코너 데드락 검사: 상자가 두 방향으로 벽에 막혀 있으면 데드락
  static bool _isCornerDeadlock(GameState state, Position box) {
    final r = box.row;
    final c = box.col;

    bool isWall(int row, int col) {
      if (row < 0 || row >= state.rows || col < 0 || col >= state.cols) {
        return true;
      }
      return state.floors[row][col] == FloorType.wall;
    }

    // 네 코너 방향 검사 (상좌, 상우, 하좌, 하우)
    if (isWall(r - 1, c) && isWall(r, c - 1)) return true; // 상좌 코너
    if (isWall(r - 1, c) && isWall(r, c + 1)) return true; // 상우 코너
    if (isWall(r + 1, c) && isWall(r, c - 1)) return true; // 하좌 코너
    if (isWall(r + 1, c) && isWall(r, c + 1)) return true; // 하우 코너

    return false;
  }

  /// 맵이 벽으로 둘러싸여 있는지 검사
  static bool _isEnclosed(GameState state) {
    // 가장자리 행/열이 모두 벽 또는 empty인지 확인
    for (int c = 0; c < state.cols; c++) {
      if (state.floors[0][c] != FloorType.wall &&
          state.floors[0][c] != FloorType.empty) return false;
      if (state.floors[state.rows - 1][c] != FloorType.wall &&
          state.floors[state.rows - 1][c] != FloorType.empty) return false;
    }
    for (int r = 0; r < state.rows; r++) {
      if (state.floors[r][0] != FloorType.wall &&
          state.floors[r][0] != FloorType.empty) return false;
      if (state.floors[r][state.cols - 1] != FloorType.wall &&
          state.floors[r][state.cols - 1] != FloorType.empty) return false;
    }
    return true;
  }

  /// 바닥 셀 개수 (벽과 empty 제외)
  static int _countFloors(GameState state) {
    int count = 0;
    for (int r = 0; r < state.rows; r++) {
      for (int c = 0; c < state.cols; c++) {
        if (state.floors[r][c] != FloorType.wall &&
            state.floors[r][c] != FloorType.empty) {
          count++;
        }
      }
    }
    return count;
  }
}

/// 검증 결과
class ValidationResult {
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;

  ValidationResult({
    required this.isValid,
    this.errors = const [],
    this.warnings = const [],
  });

  @override
  String toString() {
    final sb = StringBuffer();
    if (isValid) {
      sb.writeln('레벨 검증 통과');
    } else {
      sb.writeln('레벨 검증 실패:');
      for (final e in errors) sb.writeln('  [에러] $e');
    }
    for (final w in warnings) sb.writeln('  [경고] $w');
    return sb.toString();
  }
}
```

### 검증 항목 요약

| 검증 | 유형 | 설명 |
|------|------|------|
| 도달 가능성 | 에러 | 플레이어가 모든 상자에 도달 가능해야 함 |
| 코너 데드락 | 에러 | 목표 위가 아닌 상자가 코너에 갇혀 있으면 안 됨 |
| 벽변 데드락 | 에러 | 상자가 벽에 인접하고 해당 벽 라인에 Goal/opening이 없으면 안 됨 |
| 초기 데드락 | 에러 | `detectDeadlocks(initialState)`가 비어있어야 함 (비어있지 않으면 풀 수 없는 레벨) |
| 벽 둘러싸기 | 경고 | 맵 가장자리가 벽으로 둘러싸여 있어야 함 |
| 도달 불가 공간 | 경고 | 플레이어가 도달할 수 없는 빈 공간 존재 시 알림 |
| 목표 도달 가능 | 경고 | 모든 목표 지점에 플레이어가 도달 가능해야 함 |

### 풀이 가능성 기본 검사

완전한 풀이 검증(solver)은 NP-hard 문제이므로, 기본적인 필요 조건만 검사한다:

1. **연결성**: 플레이어가 모든 상자와 목표에 도달 가능
2. **데드락 없음**: 시작 시점에 이미 풀 수 없는 상태가 아님
3. **벽 경계**: 맵이 닫혀 있어 상자/플레이어가 맵 밖으로 나갈 수 없음

**완전한 풀이 검증이 필요한 경우**:
- BFS/DFS 기반 solver 구현 (모든 가능한 이동을 탐색)
- 상태 공간: `(플레이어위치, 상자위치들)` 조합
- 작은 레벨(상자 3~4개)에서만 실용적 (상태 폭발 문제)

---

## 기본 레벨 데이터

게임에 포함할 기본 레벨들. 난이도 순으로 정렬. 다양한 난이도의 10개 레벨.

```dart
/// 기본 레벨 데이터 (총 10개, 난이도 순)
const List<String> defaultLevels = [
  // ──────────────────────────────────────
  // 레벨 1 - 입문: 상자 1개, 직선 경로
  // ⚠️ 주의: 이전 레벨 1은 상자(3,1)가 초기 상태에서 벽변 데드락이었음
  //   col=0 전체가 벽이므로 플레이어가 상자 왼쪽에 갈 수 없어 풀 수 없었음
  //   아래 레벨로 교체: 직선 Push 2회로 클리어 가능
  // 풀이: up(Push), up(Push) → 2수, 2 push
  // ──────────────────────────────────────
  '#####\n'
  '# . #\n'
  '#   #\n'
  '# \$ #\n'
  '# @ #\n'
  '#####',

  // ──────────────────────────────────────
  // 레벨 2 - 입문: 상자 1개, 방향 전환
  // ──────────────────────────────────────
  '#####\n'
  '#   #\n'
  '# \$@#\n'
  '# . #\n'
  '#####',

  // ──────────────────────────────────────
  // 레벨 3 - 쉬움: 상자 2개, 단순 배치
  // ──────────────────────────────────────
  '######\n'
  '#    #\n'
  '# #@ #\n'
  '# \$\$ #\n'
  '# .. #\n'
  '######',

  // ──────────────────────────────────────
  // 레벨 4 - 쉬움: 상자 2개, L자 맵
  // ──────────────────────────────────────
  '  ####\n'
  '###  #\n'
  '#    #\n'
  '# # ##\n'
  '# @\$ .#\n'
  '#  \$.#\n'
  '#######',

  // ──────────────────────────────────────
  // 레벨 5 - 보통: 상자 4개, 대칭 맵
  // ──────────────────────────────────────
  '#######\n'
  '#     #\n'
  '# .\$. #\n'
  '# \$@\$ #\n'
  '# .\$. #\n'
  '#     #\n'
  '#######',

  // ──────────────────────────────────────
  // 레벨 6 - 보통: 상자 2개, 복잡한 경로
  // ──────────────────────────────────────
  '  #####\n'
  '###   #\n'
  '# \$ # #\n'
  '# # \$ #\n'
  '# @ . #\n'
  '##.. ##\n'
  ' #####',

  // ──────────────────────────────────────
  // 레벨 7 - 보통: 상자 3개, 좁은 통로
  // ──────────────────────────────────────
  '  ######\n'
  '  #    #\n'
  '###\$#  #\n'
  '#  \$ ..#\n'
  '# \$  #.#\n'
  '# @  ###\n'
  '######',

  // ──────────────────────────────────────
  // 레벨 8 - 어려움: 상자 4개, 순서 중요
  // ──────────────────────────────────────
  '########\n'
  '#      #\n'
  '# #### #\n'
  '# #..# #\n'
  '# #..# #\n'
  '#  \$\$  #\n'
  '## \$\$ ##\n'
  ' # @  #\n'
  ' ######',

  // ──────────────────────────────────────
  // 레벨 9 - 어려움: 상자 4개, 복합 퍼즐
  // ──────────────────────────────────────
  '  ######\n'
  '  #    #\n'
  '### ## ##\n'
  '# \$  \$  #\n'
  '# .  . @#\n'
  '# \$  \$  #\n'
  '# .  .  #\n'
  '#########',

  // ──────────────────────────────────────
  // 레벨 10 - 매우 어려움: 상자 5개, 고급 퍼즐
  // ──────────────────────────────────────
  '  ########\n'
  '  #  #   #\n'
  '###  # @ #\n'
  '# \$ \$\$#  #\n'
  '# ...  \$ #\n'
  '# .. #\$  #\n'
  '###  #   #\n'
  '  ########',
];
```

### 레벨별 난이도 정보

| 레벨 | 난이도 | 상자 수 | 격자 크기 | 특징 |
|------|--------|---------|----------|------|
| 1 | 입문 | 1 | 5x6 | 직선 Push 2회로 클리어 |
| 2 | 입문 | 1 | 5x5 | 방향 전환 1회 |
| 3 | 쉬움 | 2 | 6x6 | 독립적인 상자 배치 |
| 4 | 쉬움 | 2 | 7x7 | L자형 불규칙 맵 |
| 5 | 보통 | 4 | 7x7 | 대칭 맵, 중앙 플레이어 |
| 6 | 보통 | 2 | 7x7 | 우회 경로 필요 |
| 7 | 보통 | 3 | 8x6 | 좁은 통로 활용 |
| 8 | 어려움 | 4 | 9x9 | 밀기 순서 중요 |
| 9 | 어려움 | 4 | 9x8 | 넓은 맵, 복합 이동 |
| 10 | 매우 어려움 | 5 | 10x8 | 다중 경로, 고급 전략 |

---

## 레벨 추가 방법

### 1. 하드코딩 레벨 추가

`defaultLevels` 리스트에 XSB 형식 문자열을 추가한다.

```dart
// 새 레벨 추가 예시
const newLevel =
    '########\n'
    '#  .   #\n'
    '# \$@\$  #\n'
    '#  .   #\n'
    '########';

// defaultLevels 리스트에 추가
```

**추가 전 확인사항**:
1. 플레이어(`@`)가 정확히 하나 존재하는지 확인
2. 상자(`$`, `*`) 개수와 목표(`.`, `*`, `+`) 개수가 동일한지 확인
3. 모든 상자와 목표에 플레이어가 도달 가능한지 확인
4. ⚠️ **초기 상태에서 `DeadlockDetector.detectDeadlocks(state)`가 비어있는지 확인** — 초기 데드락이 있으면 해당 레벨은 절대 풀 수 없음
5. 벽변 데드락 주의: 상자가 벽에 인접하고 해당 벽 라인에 Goal이 없으면 데드락
6. 실제로 풀이 가능한지 테스트 (수동 또는 solver로)

### 2. 외부 레벨 파일 로드

`.sok` 또는 `.xsb` 파일에서 레벨을 불러오는 방법.

```dart
import 'dart:io';

/// .sok / .xsb 파일에서 레벨 로드
class LevelFileLoader {
  /// 파일에서 여러 레벨 로드
  static Future<List<GameState>> loadFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException('파일을 찾을 수 없습니다', filePath);
    }

    final content = await file.readAsString();

    // 주석 줄 제거 (';'로 시작하는 줄)
    final cleaned = content
        .split('\n')
        .where((line) => !line.trimLeft().startsWith(';'))
        .join('\n');

    final results = LevelParser.parseMultiLevel(cleaned);
    final levels = <GameState>[];

    for (int i = 0; i < results.length; i++) {
      if (results[i].isValid) {
        levels.add(results[i].gameState!);
      } else {
        print('레벨 ${i + 1} 파싱 실패: ${results[i].errors.join(", ")}');
      }
    }

    return levels;
  }

  /// assets에서 레벨 로드 (Flutter용)
  static Future<List<GameState>> loadFromAsset(String assetPath) async {
    // rootBundle을 사용하여 asset 파일 읽기
    // final content = await rootBundle.loadString(assetPath);
    // return LevelParser.parseMultiLevel(content)
    //     .where((r) => r.isValid)
    //     .map((r) => r.gameState!)
    //     .toList();
    throw UnimplementedError('Flutter rootBundle 통합 필요');
  }
}
```

### 3. 외부 레벨 파일 형식

일반적인 Sokoban 레벨 파일(.sok) 형식:

```text
; 제목: My Level Pack
; 작성자: Author Name

; 레벨 1
####
# .#
#  ###
#$@  #
#  ###
#  #
####

; 레벨 2
######
#    #
# #@ #
# $$ #
# .. #
######
```

- `;`로 시작하는 줄은 주석 (무시)
- 빈 줄로 레벨을 구분
- 각 레벨은 XSB 형식

### 4. 커스텀 레벨 에디터 고려사항

사용자가 직접 레벨을 만들 수 있는 에디터를 구현할 때 고려할 사항:

#### UI 요소

| 도구 | 기능 | 단축키 예시 |
|------|------|------------|
| 벽 브러시 | 벽 배치/제거 | W |
| 바닥 브러시 | 바닥 배치 | F |
| 상자 배치 | 상자 추가/제거 | B |
| 목표 배치 | 목표 추가/제거 | G |
| 플레이어 배치 | 플레이어 위치 설정 | P |
| 지우개 | 타일 제거 | E |

#### 에디터 기능 목록

1. **격자 크기 조절**: 너비/높이 동적 변경
2. **실시간 검증**: 편집 중 에러/경고 표시
3. **테스트 플레이**: 편집 중 즉시 플레이 가능
4. **저장/불러오기**: XSB 형식으로 내보내기/가져오기
5. **실행 취소/다시 실행**: 편집 이력 관리

#### 에디터 상태 관리

```dart
/// 레벨 에디터 상태
class LevelEditorState {
  int width;
  int height;
  List<List<String>> grid; // XSB 문자 격자
  EditorTool currentTool;
  List<List<List<String>>> history; // 실행 취소용 이력
  int historyIndex;

  /// 현재 격자를 XSB 문자열로 변환
  String toXsb() {
    return grid.map((row) => row.join()).join('\n');
  }

  /// 실시간 검증 수행
  ParseResult validate() {
    return LevelParser.tryParse(toXsb());
  }

  /// 타일 배치
  void placeTile(int row, int col) {
    _saveHistory();
    switch (currentTool) {
      case EditorTool.wall:
        grid[row][col] = '#';
        break;
      case EditorTool.floor:
        grid[row][col] = ' ';
        break;
      case EditorTool.box:
        grid[row][col] = '\$';
        break;
      case EditorTool.goal:
        grid[row][col] = '.';
        break;
      case EditorTool.player:
        // 기존 플레이어 제거 후 새 위치에 배치
        _removeExistingPlayer();
        grid[row][col] = '@';
        break;
      case EditorTool.eraser:
        grid[row][col] = ' ';
        break;
    }
  }

  /// 기존 플레이어 제거
  void _removeExistingPlayer() {
    for (int r = 0; r < height; r++) {
      for (int c = 0; c < width; c++) {
        if (grid[r][c] == '@') grid[r][c] = ' ';
        if (grid[r][c] == '+') grid[r][c] = '.';
      }
    }
  }

  /// 이력 저장
  void _saveHistory() {
    // 현재 상태를 이력에 추가
    if (historyIndex < history.length - 1) {
      history.removeRange(historyIndex + 1, history.length);
    }
    history.add(grid.map((row) => List<String>.from(row)).toList());
    historyIndex = history.length - 1;
  }

  /// 실행 취소
  void undo() {
    if (historyIndex > 0) {
      historyIndex--;
      grid = history[historyIndex]
          .map((row) => List<String>.from(row))
          .toList();
    }
  }

  /// 다시 실행
  void redo() {
    if (historyIndex < history.length - 1) {
      historyIndex++;
      grid = history[historyIndex]
          .map((row) => List<String>.from(row))
          .toList();
    }
  }
}

/// 에디터 도구 열거형
enum EditorTool {
  wall,
  floor,
  box,
  goal,
  player,
  eraser,
}
```

#### 에디터 구현 시 주의사항

1. **플레이어 유일성**: 플레이어 배치 시 기존 플레이어 자동 제거
2. **목표 위 배치**: 목표 위에 상자 배치 시 `*`, 플레이어 배치 시 `+` 사용
3. **벽 자동 완성**: 바닥 영역 주변에 자동으로 벽 생성 옵션
4. **검증 피드백**: 상자-목표 개수 불일치 등을 실시간으로 표시
5. **격자 확장**: 가장자리에 타일 배치 시 자동으로 격자 확장
