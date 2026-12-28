import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:it_daily_tasks/features/auth/login_screen.dart';

void main() {
  testWidgets('login screen renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('IT Daily Tasks'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
