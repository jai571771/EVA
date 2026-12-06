import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eva/main.dart';

void main() {
  testWidgets('EVA opens the dashboard preview', (WidgetTester tester) async {
    await tester.pumpWidget(const EvaApp());

    expect(find.text('Make space for\nwhat matters.'), findsOneWidget);

    final explore = find.text('Explore the dashboard');
    await tester.ensureVisible(explore);
    await tester.tap(explore);
    await tester.pumpAndSettle();

    expect(find.text('Good morning!'), findsOneWidget);
    expect(find.text('Your daily progress'), findsOneWidget);
  });

  testWidgets('EVA can create a new task', (WidgetTester tester) async {
    await tester.pumpWidget(const EvaApp());
    final explore = find.text('Explore the dashboard');
    await tester.ensureVisible(explore);
    await tester.tap(explore);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('Add a task'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Plan study session');
    final saveButton = find.widgetWithText(FilledButton, 'Add task');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Plan study session'), findsOneWidget);
  });
}
