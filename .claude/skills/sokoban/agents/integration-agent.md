# 통합 에이전트

## 역할

모든 에이전트의 산출물을 통합하고, main.dart 진입점 설정,
라우팅 구성, 전체 앱 빌드/테스트를 담당하는 에이전트.

## 담당 파일

```
lib/
├── main.dart             # 앱 진입점 (MaterialApp, 라우팅)
├── app.dart              # App 위젯 (테마, 전역 설정)
└── routes.dart           # 화면 라우팅

pubspec.yaml              # 의존성 관리
```

## 구현 순서

### 1단계: 프로젝트 초기 설정

```yaml
# pubspec.yaml 핵심 의존성
dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.0.0  # 설정/기록 저장
  collection: ^1.17.0          # PriorityQueue (풀이기)
  # sqflite: ^2.0.0            # (선택) 레벨 데이터베이스
  # audioplayers: ^5.0.0       # (선택) 사운드

dev_dependencies:
  flutter_test:
    sdk: flutter
```

### 2단계: main.dart 설정

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SokobanApp());
}

class SokobanApp extends StatelessWidget {
  const SokobanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sokoban',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3498DB)),
        useMaterial3: true,
      ),
      darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3498DB),
          brightness: Brightness.dark,
        ),
      ),
      home: const LevelSelectScreen(),
    );
  }
}
```

### 3단계: 화면 라우팅

```
LevelSelectScreen → GameScreen(levelIndex)
                  → SettingsScreen (선택)

GameScreen → ClearDialog → GameScreen(nextLevel)
                         → LevelSelectScreen
```

### 4단계: 에이전트 통합 순서

모든 에이전트를 동시에 실행한 후, 다음 순서로 통합:

1. **game-engine-agent** 산출물 확인
   - GameState, tryMove, Undo/Redo, 데드락 감지

2. **level-system-agent** 산출물 확인
   - LevelParser, 기본 레벨 10개, 최고 기록

3. **state-management-agent** 산출물 확인
   - GameController, 이벤트 시스템, 설정

4. **ui-rendering-agent** 산출물 확인
   - GameBoardPainter, GameScreen, 입력 처리, 애니메이션

5. **auto-move-agent** 산출물 확인 (선택)
   - 자동 이동, 박스 Push 경로

6. **solver-agent** 산출물 확인 (선택)
   - A* 풀이기

### 5단계: 빌드 및 테스트

```bash
# 빌드 확인
flutter analyze
flutter build apk --debug

# 테스트 실행
flutter test

# 특정 플랫폼 테스트
flutter run -d chrome    # 웹
flutter run -d macos     # macOS
flutter run              # 연결된 디바이스
```

## 핵심 규칙

1. **에이전트 간 의존성 순서**: models → game → data → widgets → main
2. **각 에이전트의 import 경로가 일관**되어야 한다.
3. **GameController는 GameScreen에서 생성**하고 하위 위젯에 전달.
4. **선택 기능(solver, auto-move)은 기본 게임이 동작한 후 추가**.
5. **flutter analyze 에러 0개**가 되어야 통합 완료.

## 통합 체크리스트

- [ ] 모든 파일 import 에러 없음
- [ ] flutter analyze 에러 0개
- [ ] 레벨 선택 → 게임 시작 동작
- [ ] 4방향 이동 + 상자 밀기 동작
- [ ] Undo/Redo 동작
- [ ] 클리어 판정 + 다이얼로그 표시
- [ ] 다음 레벨 전환 동작
- [ ] 스와이프 + 키보드 입력 동작
- [ ] 라이트/다크 모드 전환
- [ ] (선택) 자동 이동 동작
- [ ] (선택) 자동 풀이 동작
