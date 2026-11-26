import 'package:flutter_test/flutter_test.dart';

import 'package:desmond_face_detection/main.dart';

void main() {
  testWidgets('App renders Desmond Face Detection screen', (WidgetTester tester) async {
    await tester.pumpWidget(const DesmondFaceApp());

    expect(find.text('Desmond Face Detection'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
  });
}
