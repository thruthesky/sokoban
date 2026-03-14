import 'package:flutter_test/flutter_test.dart';
import 'package:sokoban/main.dart';

void main() {
  testWidgets('Sokoban 앱 기본 로드 테스트', (WidgetTester tester) async {
    await tester.pumpWidget(const SokobanApp());
    expect(find.text('Sokoban - 레벨 선택'), findsOneWidget);
  });
}
