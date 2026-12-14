import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_models.dart';
import 'company.dart';
import 'evaluation_view.dart';
import 'link_interview.dart';
import 'live_interview.dart';

void main() {
  runApp(const InterviewDemoApp());
}

const _ink = Color(0xFF111111);
const _muted = Color(0xFF2F2F2F);
const _canvas = Color(0xFFF6F6F6);
const _accent = Color(0xFFFFCB74);

final appNavigatorKey = GlobalKey<NavigatorState>();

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
      navigatorKey: appNavigatorKey,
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

  /// Token from a company link (`interviewstudio://interview/<token>`) waiting to be opened.
  String? _pendingLinkToken;
  StreamSubscription<Uri>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreSession());
    unawaited(_listenForLinks());
  }

  @override
  void dispose() {
    unawaited(_linkSubscription?.cancel());
    super.dispose();
  }

  Future<void> _listenForLinks() async {
    final appLinks = AppLinks();
    try {
      final initial = await appLinks.getInitialLink();
      if (initial != null) _onLink(initial);
      _linkSubscription = appLinks.uriLinkStream.listen(_onLink);
    } on Exception {
      // Deep links are unavailable on this platform (e.g. in tests); the code can be pasted manually.
    }
  }

  void _onLink(Uri uri) {
    if (uri.scheme != interviewLinkScheme) return;
    final token = parseInterviewToken(uri.toString());
    if (token != null && mounted) setState(() => _pendingLinkToken = token);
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
        pendingInvitation: _pendingLinkToken != null,
      );
    }
    if (user.isCompany) {
      if (_pendingLinkToken != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _pendingLinkToken = null);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Интервью по ссылке проходят с аккаунта кандидата. Выйдите из аккаунта компании.',
              ),
            ),
          );
        });
      }
      return CompanyHomeScreen(user: user, onLogout: _logout);
    }
    return HomeShell(
      user: user,
      onProfileChanged: _onAuthenticated,
      onLogout: _logout,
      pendingLinkToken: _pendingLinkToken,
      onLinkTokenHandled: () => setState(() => _pendingLinkToken = null),
    );
  }
}

enum DemoTab { home, practice, history, profile }

class CompletedSession {
  const CompletedSession({
    required this.technology,
    required this.answered,
    required this.skipped,
    required this.isCompany,
    required this.completedAt,
    this.transcript = const [],
    this.evaluation,
    this.companyName,
  });

  final String technology;
  final int answered;
  final int skipped;
  final bool isCompany;
  final DateTime completedAt;
  final List<LiveTranscriptEntry> transcript;

  /// Practice score. Company interviews never store a score on the candidate's side.
  final InterviewEvaluation? evaluation;
  final String? companyName;

  Map<String, Object?> toJson() => {
    'technology': technology,
    'answered': answered,
    'skipped': skipped,
    'isCompany': isCompany,
    'completedAt': completedAt.toIso8601String(),
    'evaluation': evaluation?.toJson(),
    'companyName': companyName,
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
    final evaluation = json['evaluation'];
    return CompletedSession(
      evaluation: evaluation is Map<String, dynamic>
          ? InterviewEvaluation.fromJson(evaluation)
          : null,
      companyName: json['companyName'] as String?,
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

class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.user,
    required this.onProfileChanged,
    required this.onLogout,
    this.pendingLinkToken,
    this.onLinkTokenHandled,
    super.key,
  });

  final LiveUser user;
  final ValueChanged<LiveUser> onProfileChanged;
  final Future<void> Function() onLogout;

  /// Company link opened from outside the app; HomeShell opens the interview page for it.
  final String? pendingLinkToken;
  final VoidCallback? onLinkTokenHandled;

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
    _schedulePendingLink();
  }

  @override
  void didUpdateWidget(HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingLinkToken != oldWidget.pendingLinkToken) {
      _schedulePendingLink();
    }
  }

  void _schedulePendingLink() {
    final token = widget.pendingLinkToken;
    if (token == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onLinkTokenHandled?.call();
      unawaited(_openLinkInterview(token));
    });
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
          evaluation: result.evaluation,
        ),
      );
    }
  }

  /// Asks for a link/code a company sent, for when the link didn't open the app directly.
  Future<void> _enterInvitationLink() async {
    final controller = TextEditingController();
    final token = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ссылка от компании'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'interviewstudio://interview/...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Открыть'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (token == null || !mounted) return;
    final parsed = parseInterviewToken(token);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Это не похоже на ссылку на интервью.')),
      );
      return;
    }
    await _openLinkInterview(parsed);
  }

  Future<void> _openLinkInterview(String token) async {
    final outcome = await Navigator.of(context).push<LinkInterviewOutcome>(
      MaterialPageRoute(builder: (_) => LinkInterviewScreen(token: token)),
    );
    if (outcome == null || !mounted) return;
    await _addHistory(
      CompletedSession(
        technology: outcome.info.title,
        answered: outcome.result.transcript
            .where((entry) => entry.userText.isNotEmpty)
            .length,
        skipped: 0,
        isCompany: true,
        completedAt: DateTime.now(),
        transcript: outcome.result.transcript,
        companyName: outcome.info.companyName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        onStartPractice: _startPractice,
        onOpenInvitation: _enterInvitationLink,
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
                ? '${session.companyName ?? 'Компания'} · ${session.technology}'
                : 'Практика · ${session.technology}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text('$dateText · ${session.answered} ответов'),
          const SizedBox(height: 18),
          if (session.isCompany)
            const _Panel(
              child: Text(
                'Ответы переданы компании. Оценку этого интервью видит только компания.',
                style: TextStyle(color: _muted, height: 1.45),
              ),
            )
          else if (session.evaluation != null)
            EvaluationView(evaluation: session.evaluation!)
          else
            const _Panel(
              child: Text(
                'Оценка для этой сессии не сохранилась.',
                style: TextStyle(color: _muted, height: 1.45),
              ),
            ),
          const SizedBox(height: 18),
          Text('Транскрипт', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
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
                    'Есть ссылка от компании? Откройте её здесь',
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
              'В live-режиме голос и контекст вакансии передаются Gemini после согласия. '
              'Видео остаётся на устройстве. После тренировки AI оценивает ответы — оценку видите только вы.',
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
            'Завершённые интервью и их оценки появятся здесь.',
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
                        ? '${session.companyName ?? 'Компания'} · ${session.technology}'
                        : 'Практика · ${session.technology}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    session.isCompany
                        ? '$dateText · отправлено компании'
                        : '$dateText · ${session.answered} ответов',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (!session.isCompany && session.evaluation != null) ...[
              ScoreBadge(score: session.evaluation!.overallScore),
              const SizedBox(width: 4),
            ],
            const Icon(Icons.chevron_right_rounded, color: _muted),
          ],
        ),
      ),
    );
  }
}
