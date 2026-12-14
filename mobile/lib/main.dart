import 'dart:async';
import 'dart:convert';

import 'live_interview.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const InterviewDemoApp()); 
}

const _ink = Color(0xFF111111);
const _muted = Color(0xFF2F2F2F);
const _canvas = Color(0xFFF6F6F6);
const _accent = Color(0xFFFFCB74);

class InterviewDemoApp extends StatelessWidget {
  const InterviewDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Interview Studio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: _accent, surface: _canvas),
        scaffoldBackgroundColor: _canvas,
        appBarTheme: const AppBarTheme(
          backgroundColor: _canvas,
          foregroundColor: _ink,
          elevation: 0,
          centerTitle: false,
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            color: _ink,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
          titleLarge: TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            color: _ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          bodyLarge: TextStyle(color: _ink, fontSize: 15, height: 1.5),
          bodyMedium: TextStyle(color: _muted, fontSize: 13, height: 1.45),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  LiveUser? _user;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreSession());
  }

  Future<void> _restoreSession() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await LiveApi.restoreSession();
      if (mounted) setState(() => _user = user);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onAuthenticated(LiveUser user) {
    setState(() {
      _user = user;
      _error = null;
    });
  }

  Future<void> _logout() async {
    try {
      await LiveApi.logout();
    } finally {
      if (mounted) setState(() => _user = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final user = _user;
    if (user == null) {
      return LiveLoginScreen(
        onAuthenticated: _onAuthenticated,
        initialError: _error,
      );
    }
    return HomeShell(
      user: user,
      onProfileChanged: _onAuthenticated,
      onLogout: _logout,
    );
  }
}

enum DemoTab { home, practice, history, profile }

class PracticeConfig {
  const PracticeConfig({
    required this.technology,
    required this.language,
    required this.questionCount,
  });

  final String technology;
  final String language;
  final int questionCount;
}

class CompletedSession {
  const CompletedSession({
    required this.technology,
    required this.answered,
    required this.skipped,
    required this.isCompany,
    required this.completedAt,
    this.transcript = const [],
  });

  final String technology;
  final int answered;
  final int skipped;
  final bool isCompany;
  final DateTime completedAt;
  final List<LiveTranscriptEntry> transcript;

  Map<String, Object?> toJson() => {
    'technology': technology,
    'answered': answered,
    'skipped': skipped,
    'isCompany': isCompany,
    'completedAt': completedAt.toIso8601String(),
    'transcript': transcript
        .map(
          (entry) => {
            'userText': entry.userText,
            'interviewerText': entry.interviewerText,
          },
        )
        .toList(),
  };

  factory CompletedSession.fromJson(Map<String, dynamic> json) {
    final entries = json['transcript'];
    return CompletedSession(
      technology: json['technology'] as String,
      answered: json['answered'] as int,
      skipped: json['skipped'] as int,
      isCompany: json['isCompany'] as bool,
      completedAt: DateTime.parse(json['completedAt'] as String),
      transcript: (entries as List<dynamic>? ?? const [])
          .map((entry) {
            final item = entry as Map<String, dynamic>;
            return LiveTranscriptEntry(
              userText: item['userText'] as String,
              interviewerText: item['interviewerText'] as String,
            );
          })
          .toList(growable: false),
    );
  }
}

class DemoQuestion {
  const DemoQuestion({required this.topic, required this.localizedText});

  final String topic;
  final Map<String, String> localizedText;

  String textFor(String language) =>
      localizedText[language] ?? localizedText['Русский']!;
}

final Map<String, List<DemoQuestion>> _questionBank = {
  'Go': [
    DemoQuestion(
      topic: 'Каналы',
      localizedText: {
        'Қазақша + Русский': 'Go-дағы buffered channel мен unbuffered channel-дың айырмашылығы қандай? Қай жағдайда әрқайсысын қолданасыз?',
        'Русский': 'Чем буферизированный канал в Go отличается от небуферизированного? Когда уместен каждый вариант?',
        'Қазақша': 'Go тіліндегі буфері бар арна буферсіз арнадан несімен ерекшеленеді? Қай жағдайда қолданасыз?',
        'English': 'How does a buffered channel in Go differ from an unbuffered one? When would you use each?',
      },
    ),
    DemoQuestion(
      topic: 'Параллелизм',
      localizedText: {
        'Қазақша + Русский': 'Екі goroutine бір дерекке қатар қол жеткізсе, race condition қалай пайда болады және оны қалай болдырмайсыз?',
        'Русский': 'Как возникает race condition, если две goroutine обращаются к одним данным, и как её предотвратить?',
        'Қазақша': 'Екі goroutine бір дерекке қатар қатынағанда race condition қалай пайда болады және оны қалай болдырмауға болады?',
        'English': 'How can a race condition occur when two goroutines access shared data, and how would you prevent it?',
      },
    ),
    DemoQuestion(
      topic: 'Обработка ошибок',
      localizedText: {
        'Қазақша + Русский': 'Go-да error-ларды қалай өңдейсіз? Қай кезде error-ды жоғарыға қайтарған дұрыс?',
        'Русский': 'Как в Go принято обрабатывать ошибки? Когда ошибку лучше вернуть вызывающему коду?',
        'Қазақша': 'Go тілінде қателерді қалай өңдейсіз? Қатені қай кезде шақырған кодқа қайтарған дұрыс?',
        'English': 'How do you handle errors in Go, and when should an error be returned to the caller?',
      },
    ),
    DemoQuestion(
      topic: 'Интерфейсы',
      localizedText: {
        'Қазақша + Русский': 'Go интерфейсі қалай орындалады және оны кішкентай ұстау не үшін пайдалы?',
        'Русский': 'Как реализуются интерфейсы в Go и почему их обычно стараются делать небольшими?',
        'Қазақша': 'Go интерфейстері қалай іске асады және оларды шағын етіп ұстау неге пайдалы?',
        'English': 'How are interfaces implemented in Go, and why is it useful to keep them small?',
      },
    ),
    DemoQuestion(
      topic: 'Тестирование',
      localizedText: {
        'Қазақша + Русский': 'Go сервисіне unit test жазғанда сыртқы dependency-лерді қалай изоляциялайсыз?',
        'Русский': 'Как изолировать внешние зависимости при написании unit-тестов для Go-сервиса?',
        'Қазақша': 'Go сервисіне unit test жазғанда сыртқы тәуелділіктерді қалай оқшаулайсыз?',
        'English': 'How would you isolate external dependencies when writing unit tests for a Go service?',
      },
    ),
  ],
  'SQL': [
    DemoQuestion(
      topic: 'JOIN',
      localizedText: {
        'Қазақша + Русский': 'INNER JOIN мен LEFT JOIN айырмашылығы неде? Қай кезде LEFT JOIN таңдайсыз?',
        'Русский': 'Чем INNER JOIN отличается от LEFT JOIN? В каком случае вы выберете LEFT JOIN?',
        'Қазақша': 'INNER JOIN мен LEFT JOIN несімен ерекшеленеді? LEFT JOIN-ді қай кезде таңдайсыз?',
        'English': 'What is the difference between INNER JOIN and LEFT JOIN? When would you choose LEFT JOIN?',
      },
    ),
    DemoQuestion(
      topic: 'Индексы',
      localizedText: {
        'Қазақша + Русский': 'Индекс запросы жылдамдата алады, бірақ оның қандай trade-off-тары бар?',
        'Русский': 'Индекс может ускорить запрос. Какие у него есть компромиссы и издержки?',
        'Қазақша': 'Индекс сұранысты жылдамдата алады. Оның қандай кемшіліктері мен шығындары бар?',
        'English': 'An index can speed up a query. What trade-offs and costs does it introduce?',
      },
    ),
    DemoQuestion(
      topic: 'Транзакции',
      localizedText: {
        'Қазақша + Русский': 'Database transaction қандай мәселені шешеді және rollback не үшін қажет?',
        'Русский': 'Какую задачу решает транзакция базы данных и зачем нужен rollback?',
        'Қазақша': 'Дерекқор транзакциясы қандай мәселені шешеді және rollback не үшін керек?',
        'English': 'What problem does a database transaction solve, and why is rollback useful?',
      },
    ),
    DemoQuestion(
      topic: 'Запросы',
      localizedText: {
        'Қазақша + Русский':
            'Үлкен кестедегі slow query-ді зерттеуді неден бастайсыз?',
        'Русский':
            'С чего вы начнёте разбор медленного запроса к большой таблице?',
        'Қазақша': 'Үлкен кестедегі баяу сұранысты талдауды неден бастайсыз?',
        'English':
            'How would you start investigating a slow query on a large table?',
      },
    ),
    DemoQuestion(
      topic: 'Нормализация',
      localizedText: {
        'Қазақша + Русский': 'Database normalization қандай мәселені азайтады және оның trade-off-тары бар ма?',
        'Русский': 'Какие проблемы помогает уменьшить нормализация базы данных и какие у неё компромиссы?',
        'Қазақша': 'Дерекқорды нормализациялау қандай мәселені азайтады және оның қандай кемшіліктері болуы мүмкін?',
        'English': 'What problems does database normalization reduce, and what trade-offs can it have?',
      },
    ),
  ],
  'React': [
    DemoQuestion(
      topic: 'Хуки',
      localizedText: {
        'Қазақша + Русский': 'React-та useState пен useEffect не үшін қолданылады? Оларды шатастырмау неге маңызды?',
        'Русский': 'Для чего в React используют useState и useEffect? Почему важно не путать их роли?',
        'Қазақша': 'React-та useState және useEffect не үшін қолданылады? Олардың қызметін неге ажырату керек?',
        'English': 'What are useState and useEffect used for in React, and why should their roles be kept distinct?',
      },
    ),
    DemoQuestion(
      topic: 'Рендеринг',
      localizedText: {
        'Қазақша + Русский': 'React-та component қайта render болғанда не болады? Қажетсіз render-ді қалай анықтайсыз?',
        'Русский': 'Что происходит при повторном рендере компонента React? Как найти лишние рендеры?',
        'Қазақша': 'React компоненті қайта render болғанда не болады? Артық render-ді қалай анықтайсыз?',
        'English': 'What happens when a React component re-renders, and how would you find unnecessary renders?',
      },
    ),
    DemoQuestion(
      topic: 'Состояние',
      localizedText: {
        'Қазақша + Русский': 'Көп компонентке ортақ state керек болса, оны басқарудың қандай жолдарын қарастырасыз?',
        'Русский': 'Если состояние нужно нескольким компонентам, какие способы управления им вы рассмотрите?',
        'Қазақша': 'Бірнеше компонентке ортақ күй керек болса, оны басқарудың қандай жолдарын қарастырасыз?',
        'English': 'If several components need the same state, what state-management approaches would you consider?',
      },
    ),
    DemoQuestion(
      topic: 'Props',
      localizedText: {
        'Қазақша + Русский':
            'React-та props арқылы компоненттерге қандай мәлімет бересіз?',
        'Русский': 'Какие данные обычно передают компоненту React через props?',
        'Қазақша':
            'React-та компонентке props арқылы қандай мәлімет беруге болады?',
        'English': 'What kind of data would you pass to a React component through props?',
      },
    ),
    DemoQuestion(
      topic: 'Ключи списков',
      localizedText: {
        'Қазақша + Русский': 'React-та list элементтеріне key не үшін керек және оны қалай таңдайсыз?',
        'Русский': 'Зачем элементам списка в React нужен key и как выбрать его значение?',
        'Қазақша': 'React тізіміндегі элементтерге key не үшін қажет және оны қалай таңдайсыз?',
        'English': 'Why do list items in React need a key, and how would you choose its value?',
      },
    ),
  ],
};

class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.user,
    required this.onProfileChanged,
    required this.onLogout,
    super.key,
  });

  final LiveUser user;
  final ValueChanged<LiveUser> onProfileChanged;
  final Future<void> Function() onLogout;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  DemoTab _tab = DemoTab.home;
  final List<CompletedSession> _history = [];

  String get _historyKey => 'interview.history.${widget.user.id}';

  @override
  void initState() {
    super.initState();
    unawaited(_loadHistory());
  }

  Future<void> _loadHistory() async {
    final preferences = await SharedPreferences.getInstance();
    final json = preferences.getString(_historyKey);
    if (json == null) return;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List<dynamic>) {
        throw const FormatException('History must be a list.');
      }
      final sessions = decoded
          .map(
            (item) => CompletedSession.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false);
      if (mounted) {
        setState(() {
          _history
            ..clear()
            ..addAll(sessions);
        });
      }
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось прочитать историю сессий.')),
        );
      }
    } on TypeError {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось прочитать историю сессий.')),
        );
      }
    }
  }

  Future<void> _addHistory(CompletedSession session) async {
    setState(() {
      _history.insert(0, session);
      _tab = DemoTab.history;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setString(
        _historyKey,
        jsonEncode(_history.map((item) => item.toJson()).toList()),
      );
      if (!saved && mounted) {
        throw const LiveApiException('Не удалось сохранить историю сессий.');
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('История не сохранена: $error')));
      }
    }
  }

  Future<void> _startPractice() async {
    final config = await Navigator.of(context).push<LiveInterviewConfig>(
      MaterialPageRoute(
        builder: (_) => LiveInterviewSetupScreen(
          initialLanguage: switch (widget.user.preferredLanguage) {
            'ENGLISH' => 'English',
            'KAZAKH' => 'Қазақша',
            'KAZAKH_RUSSIAN_MIXED' => 'Қазақша + Русский',
            _ => 'Русский',
          },
        ),
      ),
    );
    if (config == null || !mounted) return;
    final result = await Navigator.of(context).push<LiveInterviewResult>(
      MaterialPageRoute(builder: (_) => LiveInterviewRoom(config: config)),
    );
    if (result != null && mounted) {
      await _addHistory(
        CompletedSession(
          technology: config.profession,
          answered: result.transcript
              .where((entry) => entry.userText.isNotEmpty)
              .length,
          skipped: 0,
          isCompany: false,
          completedAt: DateTime.now(),
          transcript: result.transcript,
        ),
      );
    }
  }

  Future<void> _openInvitation() async {
    final accepted = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const InvitationScreen()));
    if (accepted != true || !mounted) return;
    await _runFlow(
      config: const PracticeConfig(
        technology: 'Go',
        language: 'Қазақша + Русский',
        questionCount: 3,
      ),
      isCompany: true,
    );
  }

  Future<void> _runFlow({
    required PracticeConfig config,
    bool isCompany = false,
  }) async {
    final result = await Navigator.of(context).push<CompletedSession>(
      MaterialPageRoute(
        builder: (_) =>
            PracticeFlowScreen(config: config, isCompany: isCompany),
      ),
    );
    if (result != null && mounted) {
      await _addHistory(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        onStartPractice: _startPractice,
        onOpenInvitation: _openInvitation,
        historyCount: _history.length,
        displayName: widget.user.displayName ?? widget.user.email,
      ),
      PracticeLandingScreen(onStartPractice: _startPractice),
      HistoryScreen(
        sessions: _history,
        onSessionSelected: (session) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SessionDetailScreen(session: session),
            ),
          );
        },
      ),
      ProfileScreen(
        user: widget.user,
        onProfileChanged: widget.onProfileChanged,
        onLogout: widget.onLogout,
      ),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _tab.index, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) {
          setState(() => _tab = DemoTab.values[index]);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Главная',
          ),
          NavigationDestination(
            icon: Icon(Icons.bolt_rounded),
            label: 'Практика',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            label: 'История',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Профиль',
          ),
        ],
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.onStartPractice,
    required this.onOpenInvitation,
    required this.historyCount,
    required this.displayName,
    super.key,
  });

  final VoidCallback onStartPractice;
  final VoidCallback onOpenInvitation;
  final int historyCount;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          children: [
            const _BrandMark(),
            const Spacer(),
            IconButton.filledTonal(
              onPressed: () {},
              tooltip: 'Уведомления в демо отключены',
              icon: const Icon(Icons.notifications_none_rounded),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Привет, $displayName 👋',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 5),
        Text(
          'Готова к новому\nсобеседованию?',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 20),
        _HeroCard(onTap: onStartPractice),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                icon: Icons.auto_awesome_rounded,
                value: '$historyCount',
                label: 'сессий в демо',
                color: const Color(0xFFFFE9B8),
                iconColor: _accent,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: _MetricCard(
                icon: Icons.translate_rounded,
                value: '4',
                label: 'языка интервью',
                color: Color(0xFFFFF0D2),
                iconColor: Color(0xFF2F2F2F),
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        const _SectionHeading(
          title: 'Популярные индустрии',
          subtitle: 'Можно выбрать профессию или вставить текст вакансии',
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            _QuickTopic(label: 'Технологии', icon: Icons.devices_rounded),
            _QuickTopic(
              label: 'Здоровье',
              icon: Icons.health_and_safety_outlined,
            ),
            _QuickTopic(label: 'Продажи', icon: Icons.storefront_outlined),
          ],
        ),
        const SizedBox(height: 28),
        _InvitationCard(onTap: onOpenInvitation),
        const SizedBox(height: 18),
        const _DemoNotice(),
      ],
    );
  }
}

class PracticeLandingScreen extends StatelessWidget {
  const PracticeLandingScreen({required this.onStartPractice, super.key});

  final VoidCallback onStartPractice;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
      children: [
        Text('Тренировка', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Подключись к AI-интервьюеру: он задаёт вопросы вслух и уточняет ответы в живом диалоге. '
          'Выбери профессию или вставь требования вакансии.',
        ),
        const SizedBox(height: 24),
        const _InfoTile(
          icon: Icons.forum_outlined,
          title: 'Живой голосовой диалог',
          subtitle: 'Интервьюер слушает и задаёт уточняющие вопросы',
        ),
        const _InfoTile(
          icon: Icons.public_rounded,
          title: 'Несколько индустрий',
          subtitle: 'IT, медицина, финансы, продажи и другие',
        ),
        const _InfoTile(
          icon: Icons.verified_outlined,
          title: 'Понятные ограничения',
          subtitle: 'Камера локально; голос — только после согласия',
        ),
        const SizedBox(height: 18),
        _PrimaryButton(
          label: 'Настроить интервью',
          icon: Icons.arrow_forward_rounded,
          onPressed: onStartPractice,
        ),
      ],
    );
  }
}

class PracticeSetupScreen extends StatefulWidget {
  const PracticeSetupScreen({super.key});

  @override
  State<PracticeSetupScreen> createState() => _PracticeSetupScreenState();
}

class _PracticeSetupScreenState extends State<PracticeSetupScreen> {
  String _technology = 'Go';
  String _language = 'Қазақша + Русский';
  int _questionCount = 3;

  static const _languages = [
    'Қазақша + Русский',
    'Русский',
    'Қазақша',
    'English',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Новая тренировка')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(
            'Настрой интервью\nпод себя',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text('Можно начать с короткой демо-сессии.'),
          const SizedBox(height: 26),
          const _FieldLabel('Технология'),
          const SizedBox(height: 11),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: ['Go', 'SQL', 'React']
                .map(
                  (technology) => _ChoicePill(
                    label: technology,
                    selected: _technology == technology,
                    onTap: () => setState(() => _technology = technology),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 25),
          const _FieldLabel('Язык интервью'),
          const SizedBox(height: 11),
          ..._languages.map(
            (language) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _LanguageOption(
                language: language,
                selected: _language == language,
                onTap: () => setState(() => _language = language),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FieldLabel('Количество вопросов'),
          const SizedBox(height: 10),
          Row(
            children: [3, 5]
                .map(
                  (count) => Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _ChoicePill(
                      label: '$count вопроса',
                      selected: _questionCount == count,
                      onTap: () => setState(() => _questionCount = count),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 26),
          const _DemoNotice(),
          const SizedBox(height: 20),
          _PrimaryButton(
            label: 'Начать интервью',
            icon: Icons.arrow_forward_rounded,
            onPressed: () {
              Navigator.of(context).pop(
                PracticeConfig(
                  technology: _technology,
                  language: _language,
                  questionCount: _questionCount,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class PracticeFlowScreen extends StatefulWidget {
  const PracticeFlowScreen({
    required this.config,
    this.isCompany = false,
    super.key,
  });

  final PracticeConfig config;
  final bool isCompany;

  @override
  State<PracticeFlowScreen> createState() => _PracticeFlowScreenState();
}

class _PracticeFlowScreenState extends State<PracticeFlowScreen> {
  late final List<DemoQuestion> _questions;
  final _answerController = TextEditingController();
  final List<String> _answers = [];
  int _index = 0;
  int _skipped = 0;
  int _secondsRemaining = 15 * 60;
  bool _answerSent = false;
  bool _showReport = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final bank =
        _questionBank[widget.config.technology] ?? _questionBank['Go']!;
    _questions = List.generate(
      widget.config.questionCount,
      (index) => bank[index % bank.length],
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _showReport) return;
      if (_secondsRemaining <= 1) {
        setState(() {
          _secondsRemaining = 0;
          _showReport = true;
        });
        _timer?.cancel();
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _answerController.dispose();
    super.dispose();
  }

  void _submitAnswer() {
    if (_answerController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Напиши короткий ответ или пропусти вопрос.'),
        ),
      );
      return;
    }
    setState(() {
      _answers.add(_answerController.text.trim());
      _answerSent = true;
    });
  }

  void _skipQuestion() {
    setState(() {
      _skipped++;
      _moveForward();
    });
  }

  void _moveForward() {
    if (_index + 1 >= _questions.length) {
      _showReport = true;
      _timer?.cancel();
    } else {
      _index++;
      _answerSent = false;
      _answerController.clear();
    }
  }

  void _finishEarly() {
    setState(() {
      _showReport = true;
      _timer?.cancel();
    });
  }

  void _returnWithResult() {
    Navigator.of(context).pop(
      CompletedSession(
        technology: widget.config.technology,
        answered: _answers.length,
        skipped: _skipped,
        isCompany: widget.isCompany,
        completedAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showReport) {
      return _PracticeReportScreen(
        technology: widget.config.technology,
        answered: _answers.length,
        skipped: _skipped,
        isCompany: widget.isCompany,
        onDone: _returnWithResult,
      );
    }

    final question = _questions[_index];
    final progress = (_index + 1) / _questions.length;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _finishEarly,
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Завершить интервью',
        ),
        title: Text(
          widget.isCompany ? 'Интервью по приглашению' : 'Тренировка',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: _TimerPill(secondsRemaining: _secondsRemaining),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: const Color(0xFFE2E2E2),
                      color: _accent,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${_index + 1}/${_questions.length}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 19),
            Wrap(
              spacing: 8,
              children: [
                _Tag(label: widget.config.technology),
                _Tag(label: question.topic),
                const _Tag(label: 'MOCK'),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              widget.isCompany ? 'Вопрос от компании' : 'Технический вопрос',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Text(
              question.textFor(widget.config.language),
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontSize: 23, height: 1.3),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _answerController,
              enabled: !_answerSent,
              minLines: 6,
              maxLines: 9,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Расскажи ход своих мыслей...',
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(17),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: _accent, width: 1.5),
                ),
              ),
            ),
            if (_answerSent) ...[
              const SizedBox(height: 14),
              const _InlineNotice(
                icon: Icons.check_circle_outline_rounded,
                title: 'Ответ сохранён в демо',
                text: 'AI-оценка отключена; текст остаётся только в памяти приложения.',
                color: Color(0xFFFFF0D2),
              ),
            ],
            const SizedBox(height: 18),
            _PrimaryButton(
              label: _answerSent
                  ? (_index + 1 == _questions.length
                        ? 'Посмотреть итог'
                        : 'Следующий вопрос')
                  : 'Отправить ответ',
              icon: _answerSent
                  ? Icons.arrow_forward_rounded
                  : Icons.send_rounded,
              onPressed: _answerSent
                  ? () => setState(_moveForward)
                  : _submitAnswer,
            ),
            if (!_answerSent) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _skipQuestion,
                child: const Text('Пропустить вопрос'),
              ),
            ],
            const SizedBox(height: 8),
            const Center(child: _MockBadge()),
          ],
        ),
      ),
    );
  }
}

class _PracticeReportScreen extends StatelessWidget {
  const _PracticeReportScreen({
    required this.technology,
    required this.answered,
    required this.skipped,
    required this.isCompany,
    required this.onDone,
  });

  final String technology;
  final int answered;
  final int skipped;
  final bool isCompany;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(isCompany ? 'Интервью завершено' : 'Итоги тренировки'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF111111), Color(0xFF2F2F2F)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isCompany
                      ? Icons.mark_email_read_outlined
                      : Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                const SizedBox(height: 22),
                Text(
                  isCompany ? 'Демо-ответ отправлен' : 'Хорошая работа!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isCompany
                      ? 'В реальном сценарии компания увидит только ответы на это интервью.'
                      : 'Ты прошла вопросы по $technology. Продолжай практиковаться в своём темпе.',
                  style: const TextStyle(
                    color: Color(0xFFFFF0D2),
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _ResultMetric(
                  value: '$answered',
                  label: 'ответов',
                  icon: Icons.edit_note_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ResultMetric(
                  value: '$skipped',
                  label: 'пропущено',
                  icon: Icons.skip_next_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: _accent),
                    SizedBox(width: 9),
                    Text(
                      'Оценка не выставлена',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  isCompany
                      ? 'Это локальный прототип: ответы не отправлялись компании и никуда не загружались.'
                      : 'В демо нет AI-проверки. Мы не придумываем балл и не оцениваем готовность к найму.',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _Panel(
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: Color(0xFFFFF0D2),
                  child: Icon(
                    Icons.lightbulb_outline,
                    color: Color(0xFF2F2F2F),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Подумай, какие примеры из своего опыта помогут раскрыть ответ подробнее.',
                    style: TextStyle(color: _ink, fontSize: 13, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _PrimaryButton(
            label: 'Вернуться в приложение',
            icon: Icons.home_rounded,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}

class InvitationScreen extends StatefulWidget {
  const InvitationScreen({super.key});

  @override
  State<InvitationScreen> createState() => _InvitationScreenState();
}

class _InvitationScreenState extends State<InvitationScreen> {
  bool _consentGiven = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Приглашение')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          const _Tag(label: 'СИНТЕТИЧЕСКИЙ ПРИМЕР'),
          const SizedBox(height: 16),
          Text(
            'Тебя пригласили\nна интервью',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 20),
          const _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CompanyAvatar(),
                SizedBox(height: 15),
                Text(
                  'Northstar Tech',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Junior Backend Developer',
                  style: TextStyle(color: _muted),
                ),
                SizedBox(height: 18),
                Divider(height: 1),
                SizedBox(height: 14),
                _DetailLine(
                  icon: Icons.code_rounded,
                  text: 'Go · техническое интервью',
                ),
                SizedBox(height: 10),
                _DetailLine(icon: Icons.timer_outlined, text: 'До 15 минут'),
                SizedBox(height: 10),
                _DetailLine(
                  icon: Icons.quiz_outlined,
                  text: '3 фиксированных вопроса',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Перед началом',
            style: TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          const Text(
            'В настоящем сервисе компания получает только ответы, отправленные в рамках этого приглашения. '
            'Личные тренировки и их история остаются приватными.',
            style: TextStyle(color: _muted, height: 1.5),
          ),
          const SizedBox(height: 14),
          CheckboxListTile(
            value: _consentGiven,
            onChanged: (value) =>
                setState(() => _consentGiven = value ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Я согласна пройти интервью и поделиться ответами с компанией.',
              style: TextStyle(color: _ink, fontSize: 13, height: 1.4),
            ),
          ),
          const SizedBox(height: 14),
          _PrimaryButton(
            label: 'Принять приглашение',
            icon: Icons.arrow_forward_rounded,
            onPressed: _consentGiven
                ? () => Navigator.of(context).pop(true)
                : null,
          ),
          const SizedBox(height: 10),
          const Center(child: _MockBadge()),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
    required this.sessions,
    required this.onSessionSelected,
    super.key,
  });

  final List<CompletedSession> sessions;
  final ValueChanged<CompletedSession> onSessionSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
      children: [
        Text('История', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Нажмите на интервью, чтобы открыть его транскрипт.'),
        const SizedBox(height: 20),
        if (sessions.isEmpty)
          const _EmptyHistory()
        else
          ...sessions.map(
            (session) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SessionHistoryCard(
                session: session,
                onTap: () => onSessionSelected(session),
              ),
            ),
          ),
      ],
    );
  }
}

class SessionDetailScreen extends StatelessWidget {
  const SessionDetailScreen({required this.session, super.key});

  final CompletedSession session;

  @override
  Widget build(BuildContext context) {
    final time = session.completedAt;
    final dateText =
        '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}.${time.year} '
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: const Text('Разбор интервью')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            session.isCompany
                ? 'Интервью по приглашению'
                : 'Практика · ${session.technology}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text('$dateText · ${session.answered} ответов'),
          const SizedBox(height: 18),
          const _Panel(
            child: Text(
              'Транскрипт помогает самостоятельно разобрать ответы. '
              'Автоматическая оценка и рекомендации пока не формируются.',
              style: TextStyle(color: _muted, height: 1.45),
            ),
          ),
          const SizedBox(height: 18),
          if (session.transcript.isEmpty)
            const _Panel(child: Text('Для этой сессии транскрипт не сохранён.'))
          else
            ...session.transcript.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (entry.interviewerText.isNotEmpty) ...[
                        const Text(
                          'AI-интервьюер',
                          style: TextStyle(
                            color: _accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(entry.interviewerText),
                      ],
                      if (entry.userText.isNotEmpty) ...[
                        if (entry.interviewerText.isNotEmpty)
                          const SizedBox(height: 14),
                        const Text(
                          'Ваш ответ',
                          style: TextStyle(
                            color: _accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(entry.userText),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.user,
    required this.onProfileChanged,
    required this.onLogout,
    super.key,
  });

  final LiveUser user;
  final ValueChanged<LiveUser> onProfileChanged;
  final Future<void> Function() onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _busy = false;

  Future<void> _editProfile() async {
    final changes = await showDialog<_ProfileChanges>(
      context: context,
      builder: (_) => _ProfileEditor(user: widget.user),
    );
    if (changes == null) return;
    setState(() => _busy = true);
    try {
      final updated = await LiveApi.updateProfile(
        displayName: changes.displayName,
        preferredLanguage: changes.preferredLanguage,
      );
      if (mounted) widget.onProfileChanged(updated);
    } on LiveApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    setState(() => _busy = true);
    try {
      await widget.onLogout();
    } on LiveApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
      children: [
        Text('Профиль', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 20),
        _Panel(
          child: Row(
            children: [
              CircleAvatar(
                radius: 27,
                backgroundColor: Color(0xFFFFE9B8),
                child: Text(
                  (user.displayName?.trim().isNotEmpty ?? false)
                      ? user.displayName!.trim()[0].toUpperCase()
                      : user.email[0].toUpperCase(),
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName?.trim().isNotEmpty ?? false
                          ? user.displayName!.trim()
                          : user.email,
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      user.email,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _busy ? null : _editProfile,
                tooltip: 'Редактировать профиль',
                icon: const Icon(Icons.edit_outlined, color: _muted, size: 20),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const _FieldLabel('Предпочтения'),
        const SizedBox(height: 10),
        _InfoTile(
          icon: Icons.translate_rounded,
          title: 'Язык интерфейса',
          subtitle: switch (user.uiLocale) {
            'KZ' => 'Қазақша',
            'EN' => 'English',
            _ => 'Русский (интерфейс приложения)',
          },
        ),
        _InfoTile(
          icon: Icons.record_voice_over_outlined,
          title: 'Язык интервью',
          subtitle: switch (user.preferredLanguage) {
            'ENGLISH' => 'English',
            'KAZAKH' => 'Қазақша',
            'KAZAKH_RUSSIAN_MIXED' => 'Қазақша + Русский',
            _ => 'Русский',
          },
        ),
        const SizedBox(height: 14),
        const Text(
          'История интервью хранится локально на этом устройстве.',
          style: TextStyle(color: _muted, fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _busy ? null : _logout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Выйти из аккаунта'),
        ),
      ],
    );
  }
}

class _ProfileChanges {
  const _ProfileChanges({
    required this.displayName,
    required this.preferredLanguage,
  });

  final String displayName;
  final String preferredLanguage;
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({required this.user});

  final LiveUser user;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  late final _name = TextEditingController(text: widget.user.displayName ?? '');
  late String _language = widget.user.preferredLanguage ?? 'RUSSIAN';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Редактировать профиль'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Имя'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _language,
              decoration: const InputDecoration(labelText: 'Язык интервью'),
              items: const [
                DropdownMenuItem(value: 'RUSSIAN', child: Text('Русский')),
                DropdownMenuItem(value: 'KAZAKH', child: Text('Қазақша')),
                DropdownMenuItem(value: 'ENGLISH', child: Text('English')),
                DropdownMenuItem(
                  value: 'KAZAKH_RUSSIAN_MIXED',
                  child: Text('Қазақша + Русский'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _language = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _ProfileChanges(
              displayName: _name.text.trim(),
              preferredLanguage: _language,
            ),
          ),
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: 38,
          width: 38,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(Icons.record_voice_over_rounded, color: _ink),
        ),
        const SizedBox(width: 10),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Interview Studio',
              style: TextStyle(
                color: _ink,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 21, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF111111), Color(0xFF2F2F2F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _Tag(label: 'ТВОЙ ПЛАН РОСТА', light: true),
              const Spacer(),
              Icon(Icons.auto_awesome, color: _accent),
            ],
          ),
          const SizedBox(height: 21),
          const Text(
            'Живое интервью\nс AI-собеседником',
            style: TextStyle(
              color: Colors.white,
              fontSize: 23,
              height: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 9),
          const Text(
            'Говори свободно: интервьюер слушает,\nотвечает и задаёт уточнения.',
            style: TextStyle(color: Color(0xFFF6F6F6), height: 1.45),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: _ink,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Начать живое интервью'),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    required this.iconColor,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFE2E2E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: color,
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(height: 13),
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE2E2E2)),
        ),
        child: Row(
          children: [
            const _CompanyAvatar(),
            const SizedBox(width: 13),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Интервью по приглашению',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Посмотреть пример от компании',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: _muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5DF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, color: _ink, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Текст интервью обрабатывает локальная модель Ollama. История хранится на устройстве. '
              'Видео остаётся на устройстве; оценка пригодности к найму не создаётся.',
              style: TextStyle(color: _ink, fontSize: 12, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 5),
        Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

class _QuickTopic extends StatelessWidget {
  const _QuickTopic({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E2E2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: _accent),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: _ink,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _ink,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      labelStyle: TextStyle(color: _ink, fontWeight: FontWeight.w600),
      backgroundColor: Colors.white,
      selectedColor: _accent,
      side: BorderSide(color: selected ? _accent : const Color(0xFFE2E2E2)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final String language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFFFF0D2) : Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected ? _accent : const Color(0xFFE2E2E2),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? _ink : _muted,
                size: 20,
              ),
              const SizedBox(width: 11),
              Text(
                language,
                style: TextStyle(
                  color: _ink,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: _ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Icon(icon, size: 19),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.light = false});

  final String label;
  final bool light;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: light
            ? Colors.white.withValues(alpha: 0.15)
            : const Color(0xFFFFE9B8),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: light ? Colors.white : _ink,
          fontSize: 10,
          letterSpacing: 0.3,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _TimerPill extends StatelessWidget {
  const _TimerPill({required this.secondsRemaining});

  final int secondsRemaining;

  @override
  Widget build(BuildContext context) {
    final minutes = (secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (secondsRemaining % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9B8),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          const Icon(Icons.timer_outlined, size: 15, color: _accent),
          const SizedBox(width: 5),
          Text(
            '$minutes:$seconds',
            style: const TextStyle(
              color: _ink,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _MockBadge extends StatelessWidget {
  const _MockBadge();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.science_outlined, size: 15, color: _muted),
        SizedBox(width: 5),
        Text(
          'Демо-вопросы · источник MOCK',
          style: TextStyle(color: _muted, fontSize: 11),
        ),
      ],
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({
    required this.icon,
    required this.title,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF2F2F2F), size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(text, style: const TextStyle(color: _muted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E2E2)),
      ),
      child: child,
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Panel(
        child: Row(
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: const Color(0xFFFFE9B8),
              child: Icon(icon, size: 20, color: _ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({
    required this.value,
    required this.label,
    required this.icon,
  });

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _accent),
          const SizedBox(height: 11),
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 3),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _CompanyAvatar extends StatelessWidget {
  const _CompanyAvatar();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 45,
      width: 45,
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0D2),
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Icon(Icons.apartment_rounded, color: Color(0xFF2F2F2F)),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: _accent),
        const SizedBox(width: 9),
        Text(text, style: const TextStyle(color: _muted, fontSize: 13)),
      ],
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        children: [
          Container(
            height: 64,
            width: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFFFE9B8),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.history_rounded, color: _ink, size: 29),
          ),
          const SizedBox(height: 15),
          const Text(
            'Пока нет сессий',
            style: TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Завершённые демо-интервью появятся здесь до закрытия приложения.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _SessionHistoryCard extends StatelessWidget {
  const _SessionHistoryCard({required this.session, required this.onTap});

  final CompletedSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final time = session.completedAt;
    final dateText =
        '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')} '
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: _Panel(
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFFFE9B8),
              child: Icon(
                session.isCompany
                    ? Icons.apartment_rounded
                    : Icons.code_rounded,
                color: _ink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.isCompany
                        ? 'Интервью по приглашению'
                        : 'Практика · ${session.technology}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$dateText · ${session.answered} ответов · ${session.skipped} пропущено',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _muted),
          ],
        ),
      ),
    );
  }
}
