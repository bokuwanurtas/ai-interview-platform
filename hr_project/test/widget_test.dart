import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hr_project/api_models.dart';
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

    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Опыт работы с пациентами и медицинской документацией.',
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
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

  test('practice evaluation survives history persistence', () {
    final session = CompletedSession(
      technology: 'QA-инженер',
      answered: 2,
      skipped: 0,
      isCompany: false,
      completedAt: DateTime.utc(2026, 12, 14),
      evaluation: const InterviewEvaluation(
        overallScore: 72,
        summary: 'Хорошая база.',
        criteria: [
          EvaluationCriterion(name: 'Коммуникация', score: 7, comment: 'Ясно'),
        ],
        strengths: ['Примеры из опыта'],
        improvements: ['Больше деталей'],
      ),
    );

    final restored = CompletedSession.fromJson(
      jsonDecode(jsonEncode(session.toJson())) as Map<String, dynamic>,
    );

    expect(restored.evaluation?.overallScore, 72);
    expect(restored.evaluation?.criteria.single.score, 7);
  });

  test('parses company interview links and bare codes', () {
    const token = 'AbCdEfGhIjKlMnOpQrStUvWxYz012345';
    expect(parseInterviewToken('interviewstudio://interview/$token'), token);
    expect(parseInterviewToken('  $token  '), token);
    expect(parseInterviewToken('https://example.com/'), isNull);
    expect(parseInterviewToken('short'), isNull);
  });

  testWidgets('registration offers a company account checkbox', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LiveLoginScreen(onAuthenticated: (_) {})),
    );
    await tester.tap(find.text('Нет аккаунта? Создать'));
    await tester.pumpAndSettle();

    expect(find.text('Я регистрируюсь как компания'), findsOneWidget);
    await tester.tap(find.text('Я регистрируюсь как компания'));
    await tester.pumpAndSettle();
    expect(find.text('Название компании'), findsOneWidget);
  });
}
