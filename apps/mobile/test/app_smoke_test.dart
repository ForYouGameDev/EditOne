import 'package:clippercut/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home screen shows the app name and the New project button', (tester) async {
    await tester.pumpWidget(const ClipperCutApp());

    expect(find.text('ClipperCut'), findsOneWidget);
    expect(find.text('New project'), findsOneWidget);
  });
}
