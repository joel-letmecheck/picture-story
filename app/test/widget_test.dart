import 'package:flutter_test/flutter_test.dart';
import 'package:picture_story/main.dart';

void main() {
  testWidgets('App boots to catalog screen', (WidgetTester tester) async {
    await tester.pumpWidget(const PictureStoryApp());
    expect(find.text('Picture Story'), findsWidgets);
  });
}
