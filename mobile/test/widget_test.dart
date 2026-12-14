import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hr_project/live_interview.dart';
import 'package:hr_project/main.dart';

Future<void> pumpSignedInHome(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    MaterialApp(
      home: HomeShell(
        user: const LiveUser(
          id: 'test-user',
          email: 'test@example.com',
          displayName: 'Test User',
          uiLocale: 'RU',
          preferredLanguage: 'RUSSIAN',
        ),
        onProfileChanged: (_) {},
        onLogout: () async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('completed sessions persist their transcript for later review', () {
    final session = CompletedSession(
      technology: 'Backend-разработчик',
      answered: 1,
      skipped: 0,
      isCompany: false,
      completedAt: DateTime.utc(2026, 12, 2),
      transcript: const [
        LiveTranscriptEntry(
          userText: 'Я бы использовал транзакцию.',
          interviewerText: 'Как работает rollback?',
        ),
      ],
    );

    final restored = CompletedSession.fromJson(
      jsonDecode(jsonEncode(session.toJson())) as Map<String, dynamic>,
    );

    expect(restored.transcript.single.userText, 'Я бы использовал транзакцию.');
    expect(
      restored.transcript.single.interviewerText,
      'Как работает rollback?',
    );
  });

  testWidgets('live setup cascades professions and requires consent', (
    tester,
  ) async {
    await pumpSignedInHome(tester);

    await tester.ensureVisible(find.text('Начать живое интервью'));
    await tester.tap(find.text('Начать живое интервью'));
    await tester.pumpAndSettle();
    expect(find.text('Настройка интервью'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Здравоохранение').last);
    await tester.pumpAndSettle();
    expect(find.text('Врач общей практики'), findsOneWidget);

    await tester.ensureVisible(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Опыт работы с пациентами и медицинской документацией.',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    expect(find.text('Перейти в комнату интервью'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();

    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    expect(find.text('Перейти в комнату интервью'), findsOneWidget);
  });

  testWidgets('a reviewed profile enables optional private coaching', (
    tester,
  ) async {
    await pumpSignedInHome(tester);
    await tester.ensureVisible(find.text('Начать живое интервью'));
    await tester.tap(find.text('Начать живое интервью'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Добавить резюме'),
      find.byType(ListView).last,
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить резюме'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Java developer');
    await tester.dragUntilVisible(
      find.text('Использовать в интервью'),
      find.byType(ListView).last,
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Использовать в интервью'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('Тренировка с подсказками'), findsOneWidget);
  });

  testWidgets('company invitation requires consent before the interview', (
    tester,
  ) async {
    await pumpSignedInHome(tester);
    await tester.drag(find.byType(ListView).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Интервью по приглашению'));
    await tester.pumpAndSettle();

    expect(find.text('Перед началом'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    final acceptButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Принять приглашение'),
    );
    expect(acceptButton.onPressed, isNull);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Принять приглашение'));
    await tester.pumpAndSettle();
    expect(find.text('Интервью по приглашению'), findsOneWidget);
    expect(find.text('Вопрос от компании'), findsOneWidget);
  });
}
