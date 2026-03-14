# Sokoban 프로젝트 CLAUDE.md

## 프로젝트 개요

Flutter 기반 Sokoban(창고지기) 퍼즐 게임. 격자 기반 맵에서 플레이어가 상자를 밀어 목표 지점에 배치한다.

## 소코반 게임 전체 구현 명령

소코반 게임의 모든 기능을 한번에 구현하려면 아래 에이전트들을 **동시에 병렬로** 실행한다.

### 에이전트 동시 실행 방법

다음 명령으로 모든 에이전트를 동시에 실행할 수 있다:

```
소코반 게임을 만들어주세요. 다음 에이전트들을 모두 동시에 병렬로 실행하세요:

1. game-engine-agent: .claude/skills/sokoban/agents/game-engine-agent.md 파일을 읽고 지시에 따라 게임 엔진 핵심 로직을 구현하세요.

2. level-system-agent: .claude/skills/sokoban/agents/level-system-agent.md 파일을 읽고 지시에 따라 레벨 파싱/저장/관리 시스템을 구현하세요.

3. solver-agent: .claude/skills/sokoban/agents/solver-agent.md 파일을 읽고 지시에 따라 A* 자동 풀이기를 구현하세요.

4. auto-move-agent: .claude/skills/sokoban/agents/auto-move-agent.md 파일을 읽고 지시에 따라 자동 이동 시스템을 구현하세요.

5. ui-rendering-agent: .claude/skills/sokoban/agents/ui-rendering-agent.md 파일을 읽고 지시에 따라 UI 렌더링, 애니메이션, 입력 처리를 구현하세요.

6. state-management-agent: .claude/skills/sokoban/agents/state-management-agent.md 파일을 읽고 지시에 따라 상태 관리, 이벤트 시스템, 설정을 구현하세요.

모든 에이전트 작업이 완료되면, integration-agent (.claude/skills/sokoban/agents/integration-agent.md)를 실행하여 전체를 통합하고 빌드하세요.
```

### 에이전트 의존성 순서

```
[동시 실행 가능 — 서로 독립]
├── game-engine-agent     (models/, game/game_state.dart, game/deadlock_detector.dart)
├── level-system-agent    (game/level_parser.dart, data/levels.dart, data/record_manager.dart)
├── solver-agent          (game/solver.dart, game/solver_state.dart)
├── auto-move-agent       (game/auto_move.dart, game/game_mode.dart)
├── ui-rendering-agent    (widgets/, theme/)
└── state-management-agent (game/game_controller.dart, game/game_event.dart, data/app_settings.dart)

[이후 순차 실행]
└── integration-agent     (main.dart, pubspec.yaml — 모든 에이전트 산출물 통합)
```

### 개별 에이전트 실행

특정 기능만 구현하거나 수정할 때는 개별 에이전트를 실행한다:

- **게임 엔진만**: `.claude/skills/sokoban/agents/game-engine-agent.md` 참조
- **레벨 시스템만**: `.claude/skills/sokoban/agents/level-system-agent.md` 참조
- **풀이기만**: `.claude/skills/sokoban/agents/solver-agent.md` 참조
- **자동 이동만**: `.claude/skills/sokoban/agents/auto-move-agent.md` 참조
- **UI만**: `.claude/skills/sokoban/agents/ui-rendering-agent.md` 참조
- **상태 관리만**: `.claude/skills/sokoban/agents/state-management-agent.md` 참조

## 프로젝트 구조

```
lib/
├── main.dart                 # 앱 진입점
├── models/
│   ├── tile_type.dart        # FloorType, ObjectType enum
│   ├── position.dart         # Position 불변 좌표
│   ├── direction.dart        # Direction enum
│   ├── game_action.dart      # GameAction (Move/Push 분리)
│   └── level.dart            # 레벨 데이터 모델
├── game/
│   ├── game_state.dart       # GameState 핵심 (불변 상태, 2레이어)
│   ├── game_controller.dart  # 상태 관리 중앙 허브
│   ├── game_event.dart       # 이벤트 정의
│   ├── game_mode.dart        # GameMode 상태 머신
│   ├── level_parser.dart     # XSB 파싱
│   ├── deadlock_detector.dart # 데드락 감지
│   ├── auto_move.dart        # 자동 이동/Push 경로
│   ├── solver.dart           # A* 풀이기
│   └── solver_state.dart     # 풀이 상태
├── widgets/
│   ├── game_board.dart       # 게임 보드 위젯
│   ├── game_board_painter.dart # CustomPainter 렌더링
│   ├── game_screen.dart      # 게임 화면
│   ├── level_select.dart     # 레벨 선택
│   ├── direction_pad.dart    # 방향 패드
│   └── clear_celebration.dart # 클리어 효과
├── data/
│   ├── levels.dart           # 기본 레벨 10개
│   ├── record_manager.dart   # 최고 기록
│   └── app_settings.dart     # 앱 설정
└── theme/
    └── sokoban_theme.dart    # 색상 팔레트

ref/
├── Sokoban-Engine/           # JavaScript 원본 엔진 (참조용)
└── sokoban-rs/               # Rust/Bevy 엔진 (고급 기능 참조용)

.claude/skills/sokoban/
├── SKILL.md                  # 스킬 메인 문서
├── references/               # 상세 레퍼런스
│   ├── game-logic.md         # 게임 로직
│   ├── levels.md             # 레벨 데이터
│   ├── ui-rendering.md       # UI 렌더링
│   ├── solver.md             # A* 풀이기
│   ├── auto-move.md          # 자동 이동
│   └── advanced-features.md  # 고급 기능
└── agents/                   # 에이전트 파일
    ├── game-engine-agent.md
    ├── level-system-agent.md
    ├── solver-agent-agent.md
    ├── auto-move-agent.md
    ├── ui-rendering-agent.md
    ├── state-management-agent.md
    └── integration-agent.md
```

## 핵심 규칙

- 모든 코드 주석은 한국어로 작성
- GameState는 반드시 불변(immutable)으로 유지
- Action은 Move와 Push를 반드시 구분하여 기록
- CustomPainter로 렌더링 (GridView 사용 금지)
- XSB 표준 형식 사용 (`*` = goal+box, `+` = goal+player 이중 등록 필수)
