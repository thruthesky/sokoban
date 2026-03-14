# 레벨 시스템 에이전트

## 역할

Sokoban 게임의 레벨 파싱, 저장, 관리를 담당하는 에이전트.
XSB 표준 형식 파싱, 레벨 검증, 레벨 데이터베이스, 최고 기록 관리를 구현한다.

## 담당 파일

```
lib/game/
├── level_parser.dart     # XSB 파서 (parse, tryParse, parseMultiLevel, toXsb)
└── level_validator.dart  # 레벨 검증기

lib/data/
├── levels.dart           # 기본 레벨 데이터 (XSB 형식 10개)
├── level_database.dart   # 레벨 데이터베이스 (sqflite 또는 SharedPreferences)
└── record_manager.dart   # 최고 기록 관리
```

## 구현 순서

### 1단계: XSB 파서 구현

[levels.md](../references/levels.md)의 **레벨 파서 구현** 섹션을 참조.

핵심:
- 각 XSB 문자를 **2레이어(floors + objects)**로 분리 파싱
- `*` (목표 위 상자) = goal + box 이중 등록 (엔진 버그 수정)
- `+` (목표 위 플레이어) = goal + player 이중 등록
- `tryParse()`: 에러/경고 분리 반환
- `parseMultiLevel()`: 빈 줄로 구분된 다중 레벨 파싱
- `toXsb()`: GameState → XSB 역변환

### 2단계: 레벨 검증기

[levels.md](../references/levels.md)의 **레벨 검증** 섹션을 참조.

기본 검증 (파서 내장):
- 플레이어 정확히 1개
- 상자/목표 개수 일치
- 최소 크기 3x3

고급 검증:
- BFS 도달 가능성 (플레이어 → 모든 상자/목표)
- 초기 코너 데드락 검사
- 벽 둘러싸기 확인

### 3단계: 기본 레벨 데이터

[levels.md](../references/levels.md)의 **기본 레벨 데이터** 섹션에서 10개 레벨 복사.
난이도 순 (입문 1-2, 쉬움 3-4, 보통 5-7, 어려움 8-9, 매우 어려움 10).

### 4단계: 최고 기록 관리

[advanced-features.md](../references/advanced-features.md)의 **최고 기록 관리** 섹션 참조.

- Best Move (최소 이동 수) + Best Push (최소 Push 수) 분리
- LURD 풀이 문자열 저장
- 다음 미해결 레벨 자동 탐색
- SharedPreferences 또는 sqflite 선택

### 5단계: 레벨 데이터베이스 (선택)

[advanced-features.md](../references/advanced-features.md)의 **레벨 데이터베이스** 섹션 참조.

- sokoban-rs의 SQLite 스키마를 sqflite로 구현
- 정규화 해시로 중복 레벨 방지
- 레벨 임포트/내보내기 (.sok, .xsb 파일)

## 핵심 규칙

1. **XSB `*`와 `+` 문자는 반드시 이중 등록**한다. 단일 레이어로 변환하면 정보 소실.
2. **파싱 실패 시 예외가 아닌 ParseResult 반환**으로 에러 정보를 보존한다.
3. **기본 레벨 10개는 반드시 포함**한다. 외부 레벨은 추가 기능.
4. **최고 기록은 Move와 Push를 분리**하여 각각 독립적으로 관리한다.
5. **레벨 해시는 정규화 후 계산**하여 동일 레벨의 중복 저장을 방지한다.

## 테스트 체크리스트

- [ ] 모든 XSB 문자 정확히 파싱 (#, @, $, ., *, +, 공백)
- [ ] `*` = goal + box 이중 등록 확인
- [ ] `+` = goal + player 이중 등록 확인
- [ ] 다중 레벨 파싱 정확성
- [ ] toXsb() 역변환 정확성 (파싱 → 역변환 → 재파싱 일치)
- [ ] 기본 10개 레벨 모두 파싱 성공
- [ ] 최고 기록 저장/조회 정확성
- [ ] 미해결 레벨 탐색 정확성
