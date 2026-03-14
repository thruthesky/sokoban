/// 바닥 타일 타입 (고정 레이어)
enum FloorType {
  empty, // 빈 공간 (맵 외부)
  wall, // 벽 - 이동 불가
  floor, // 바닥 - 이동 가능
  goal, // 목표 지점 - 상자를 놓아야 하는 위치
}
