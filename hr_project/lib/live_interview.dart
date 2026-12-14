import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart' as pcm;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_models.dart';
import 'evaluation_view.dart';

const _liveAccent = Color(0xFFFFCB74);
const _liveInk = Color(0xFF111111);
const _liveMuted = Color(0xFF2F2F2F);

class LiveInterviewConfig {
  const LiveInterviewConfig({
    required this.industry,
    required this.profession,
    required this.jobDescription,
    required this.language,
    required this.level,
    required this.durationMinutes,
  });

  final String industry;
  final String profession;
  final String jobDescription;
  final String language;
  final String level;
  final int durationMinutes;
}

class LiveApiException implements Exception {
  const LiveApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class LiveUser {
  const LiveUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.uiLocale,
    required this.preferredLanguage,
    this.accountType = 'CANDIDATE',
  });

  final String id;
  final String email;
  final String? displayName;
  final String? uiLocale;
  final String? preferredLanguage;
  final String accountType; // CANDIDATE | COMPANY

  bool get isCompany => accountType == 'COMPANY';

  factory LiveUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final email = json['email'];
    if (id is! String || email is! String) {
      throw const LiveApiException('Backend вернул некорректный профиль.');
    }
    return LiveUser(
      id: id,
      email: email,
      displayName: json['displayName'] as String?,
      uiLocale: json['uiLocale'] as String?,
      preferredLanguage: json['preferredLanguage'] as String?,
      accountType: json['accountType'] as String? ?? 'CANDIDATE',
    );
  }
}

class LiveTranscriptEntry {
  const LiveTranscriptEntry({
    required this.userText,
    required this.interviewerText,
  });

  final String userText;
  final String interviewerText;

  Map<String, Object?> toJson() => {
    'interviewerText': interviewerText,
    'userText': userText,
  };

  factory LiveTranscriptEntry.fromJson(Map<String, dynamic> json) =>
      LiveTranscriptEntry(
        userText: json['userText'] as String? ?? '',
        interviewerText: json['interviewerText'] as String? ?? '',
      );
}

class LiveInterviewResult {
  const LiveInterviewResult({
    required this.transcript,
    this.evaluation,
    this.submittedToCompany = false,
  });

  final List<LiveTranscriptEntry> transcript;

  /// Score of a practice interview. Always null for company link interviews.
  final InterviewEvaluation? evaluation;
  final bool submittedToCompany;
}

/// Data returned when a company link interview is started or resumed.
class LinkInterviewStart {
  const LinkInterviewStart({
    required this.attemptId,
    required this.durationMinutes,
    required this.elapsedSeconds,
    required this.transcript,
    required this.credential,
  });

  final String attemptId;
  final int durationMinutes;
  final int elapsedSeconds;
  final List<LiveTranscriptEntry> transcript;
  final LiveCredential credential;
}

class LiveApi {
  static String? _accessToken;
  static DateTime? _accessTokenExpiresAt;
  static String? _refreshToken;
  static final _client = http.Client();
  static const _secureStorage = FlutterSecureStorage();
  static const _refreshTokenKey = 'interview.refreshToken';
  static const _baseUrlOverride = String.fromEnvironment('API_BASE_URL');

  static String get _baseUrl {
    if (_baseUrlOverride.isNotEmpty) {
      return _baseUrlOverride.replaceFirst(RegExp(r'/$'), '');
    }
    return Platform.isAndroid
        ? 'http://10.0.2.2:8080/api/v1'
        : 'http://127.0.0.1:8080/api/v1';
  }

  static bool get signedIn => _accessToken != null && _refreshToken != null;

  static Future<LiveUser?> restoreSession() async {
    _refreshToken = await _secureStorage.read(key: _refreshTokenKey);
    if (_refreshToken == null) return null;
    try {
      await _refreshSession();
      return await profile();
    } on LiveApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearSession();
        return null;
      }
      rethrow;
    }
  }

  static Future<void> register({
    required String email,
    required String password,
    required String displayName,
    bool company = false,
  }) async {
    await _post('/auth/register', {
      'email': email.trim(),
      'password': password,
      'displayName': displayName.trim(),
      'accountType': company ? 'COMPANY' : 'CANDIDATE',
    }, mobileClient: true);
  }

  static Future<void> login({
    required String email,
    required String password,
  }) async {
    final response = await _post('/auth/login', {
      'email': email.trim(),
      'password': password,
    }, mobileClient: true);
    await _setSession(response);
  }

  static Future<LiveUser> profile() async {
    await _ensureFreshToken();
    final response = await _send('GET', '/me', bearer: _accessToken);
    return LiveUser.fromJson(response);
  }

  static Future<LiveUser> updateProfile({
    String? displayName,
    String? uiLocale,
    String? preferredLanguage,
  }) async {
    await _ensureFreshToken();
    final body = <String, Object?>{};
    if (displayName != null) body['displayName'] = displayName;
    if (uiLocale != null) body['uiLocale'] = uiLocale;
    if (preferredLanguage != null) {
      body['preferredLanguage'] = preferredLanguage;
    }
    final response = await _send(
      'PATCH',
      '/me',
      body: body,
      bearer: _accessToken,
    );
    return LiveUser.fromJson(response);
  }

  static Future<void> logout() async {
    try {
      final refreshToken = _refreshToken;
      if (refreshToken != null) {
        final csrf = await _csrfSession();
        await _send(
          'POST',
          '/auth/logout',
          refreshCookie: refreshToken,
          csrfCookie: csrf.cookie,
          csrfToken: csrf.token,
          mobileClient: true,
        );
      }
    } finally {
      await _clearSession();
    }
  }

  static Future<void> _refreshSession() async {
    final refreshToken = _refreshToken;
    if (refreshToken == null) {
      throw const LiveApiException('Сессия завершена. Войдите снова.');
    }
    final csrf = await _csrfSession();
    final response = await _send(
      'POST',
      '/auth/refresh',
      refreshCookie: refreshToken,
      csrfCookie: csrf.cookie,
      csrfToken: csrf.token,
      mobileClient: true,
    );
    await _setSession(response);
  }

  static Future<({String token, String cookie})> _csrfSession() async {
    final response = await _send('GET', '/auth/csrf', mobileClient: true);
    final token = response['token'];
    final cookie = response['__csrfCookie'];
    if (token is! String ||
        token.isEmpty ||
        cookie is! String ||
        cookie.isEmpty) {
      throw const LiveApiException(
        'Backend не выдал CSRF-токен для обновления сессии.',
      );
    }
    return (token: token, cookie: cookie);
  }

  static Future<void> _ensureFreshToken() async {
    final expiresAt = _accessTokenExpiresAt;
    if (_accessToken == null ||
        expiresAt == null ||
        DateTime.now().isAfter(
          expiresAt.subtract(const Duration(seconds: 30)),
        )) {
      await _refreshSession();
    }
  }

  static Future<void> _setSession(Map<String, dynamic> response) async {
    final token = response['accessToken'];
    final expiresIn = response['expiresIn'];
    if (token is! String ||
        token.isEmpty ||
        expiresIn is! int ||
        expiresIn <= 0) {
      throw const LiveApiException('Backend не вернул токен входа.');
    }
    final refreshToken = _refreshTokenFromResponse(response);
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const LiveApiException('Backend не вернул токен сессии.');
    }
    await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
    _refreshToken = refreshToken;
    _accessToken = token;
    _accessTokenExpiresAt = DateTime.now().add(Duration(seconds: expiresIn));
  }

  static String? _refreshTokenFromResponse(Map<String, dynamic> response) {
    return response['__refreshToken'] as String?;
  }

  static Future<void> _clearSession() async {
    _accessToken = null;
    _accessTokenExpiresAt = null;
    _refreshToken = null;
    await _secureStorage.delete(key: _refreshTokenKey);
  }

  static Future<LiveCredential> createLiveCredential(
    LiveInterviewConfig config,
  ) async {
    await _ensureFreshToken();
    final accessToken = _accessToken;
    if (accessToken == null) {
      throw const LiveApiException('Сначала войдите в демо-аккаунт.');
    }
    final response = await _post('/live/token', {
      'industry': config.industry,
      'profession': config.profession,
      'jobDescription': config.jobDescription.trim(),
      'language': languageCode(config.language),
      'level': levelCode(config.level),
      'durationMinutes': config.durationMinutes,
    }, bearer: accessToken);
    return _credential(response);
  }

  static LiveCredential _credential(Map<String, dynamic> response) {
    final token = response['token'];
    final model = response['model'];
    final setup = response['setup'];
    if (token is! String ||
        token.isEmpty ||
        model is! String ||
        setup is! Map<String, dynamic>) {
      throw const LiveApiException('Backend вернул некорректный Live-токен.');
    }
    return LiveCredential(token: token, model: model, setup: setup);
  }

  // ---------- evaluation ----------

  /// Scores a private practice interview. Takes a while: the AI reads the whole transcript.
  static Future<InterviewEvaluation> evaluatePractice(
    LiveInterviewConfig config,
    List<LiveTranscriptEntry> transcript,
  ) async {
    await _ensureFreshToken();
    final response = await _send(
      'POST',
      '/evaluations/practice',
      body: {
        'industry': config.industry,
        'profession': config.profession,
        'jobDescription': config.jobDescription.trim(),
        'language': languageCode(config.language),
        'level': levelCode(config.level),
        'transcript': _transcriptJson(transcript),
      },
      bearer: _accessToken,
      timeout: const Duration(seconds: 75),
    );
    return InterviewEvaluation.fromJson(response);
  }

  // ---------- company: links ----------

  static Future<List<CompanyLink>> companyLinks() async {
    await _ensureFreshToken();
    final response = await _send('GET', '/links', bearer: _accessToken);
    return _items(response).map(CompanyLink.fromJson).toList(growable: false);
  }

  static Future<CompanyLink> createCompanyLink({
    required String title,
    required String industry,
    required String profession,
    required String jobDescription,
    required String language,
    required String level,
    required int durationMinutes,
  }) async {
    await _ensureFreshToken();
    final response = await _post('/links', {
      'title': title.trim(),
      'industry': industry,
      'profession': profession,
      'jobDescription': jobDescription.trim(),
      'language': languageCode(language),
      'level': levelCode(level),
      'durationMinutes': durationMinutes,
    }, bearer: _accessToken);
    return CompanyLink.fromJson(response);
  }

  static Future<CompanyLink> setCompanyLinkActive(
    String linkId,
    bool active,
  ) async {
    await _ensureFreshToken();
    final response = await _post('/links/$linkId/active', {
      'active': active,
    }, bearer: _accessToken);
    return CompanyLink.fromJson(response);
  }

  /// Candidates of a link, strongest first (sorted by the backend).
  static Future<List<LinkAttempt>> linkAttempts(String linkId) async {
    await _ensureFreshToken();
    final response = await _send(
      'GET',
      '/links/$linkId/attempts',
      bearer: _accessToken,
    );
    return _items(response).map(LinkAttempt.fromJson).toList(growable: false);
  }

  static Future<
    ({
      LinkAttempt attempt,
      InterviewEvaluation? evaluation,
      List<LiveTranscriptEntry> transcript,
    })
  >
  linkAttempt(String linkId, String attemptId) async {
    await _ensureFreshToken();
    final response = await _send(
      'GET',
      '/links/$linkId/attempts/$attemptId',
      bearer: _accessToken,
    );
    final evaluation = response['evaluation'];
    return (
      attempt: LinkAttempt.fromJson(response),
      evaluation: evaluation is Map<String, dynamic>
          ? InterviewEvaluation.fromJson(evaluation)
          : null,
      transcript: _transcriptFromJson(response['transcript']),
    );
  }

  // ---------- candidate: link interviews ----------

  static Future<LinkInterviewInfo> openLinkInterview(String token) async {
    await _ensureFreshToken();
    final response = await _post('/link-interviews/open', {
      'token': token,
    }, bearer: _accessToken);
    return LinkInterviewInfo.fromJson(response);
  }

  /// Starts the single attempt, or resumes the unfinished one.
  static Future<LinkInterviewStart> startLinkInterview(String token) async {
    await _ensureFreshToken();
    final response = await _post('/link-interviews/start', {
      'token': token,
    }, bearer: _accessToken);
    final attemptId = response['attemptId'];
    if (attemptId is! String) {
      throw const LiveApiException('Backend вернул некорректный ответ.');
    }
    return LinkInterviewStart(
      attemptId: attemptId,
      durationMinutes: (response['durationMinutes'] as num?)?.toInt() ?? 15,
      elapsedSeconds: (response['elapsedSeconds'] as num?)?.toInt() ?? 0,
      transcript: _transcriptFromJson(response['transcript']),
      credential: _credential(response),
    );
  }

  static Future<void> checkpointLinkInterview(
    String attemptId,
    List<LiveTranscriptEntry> transcript,
    int elapsedSeconds,
  ) async {
    await _ensureFreshToken();
    await _post('/link-interviews/$attemptId/checkpoint', {
      'transcript': _transcriptJson(transcript),
      'elapsedSeconds': elapsedSeconds,
    }, bearer: _accessToken);
  }

  static Future<void> finishLinkInterview(
    String attemptId,
    List<LiveTranscriptEntry> transcript,
    int elapsedSeconds,
  ) async {
    await _ensureFreshToken();
    await _post('/link-interviews/$attemptId/finish', {
      'transcript': _transcriptJson(transcript),
      'elapsedSeconds': elapsedSeconds,
    }, bearer: _accessToken);
  }

  static List<Map<String, Object?>> _transcriptJson(
    List<LiveTranscriptEntry> transcript,
  ) => transcript
      .where(
        (entry) =>
            entry.userText.isNotEmpty || entry.interviewerText.isNotEmpty,
      )
      .take(200)
      .map((entry) => entry.toJson())
      .toList();

  static List<LiveTranscriptEntry> _transcriptFromJson(Object? value) =>
      (value as List<dynamic>? ?? const [])
          .map(
            (item) =>
                LiveTranscriptEntry.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false);

  static List<Map<String, dynamic>> _items(Map<String, dynamic> response) =>
      (response['items'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();

  static Future<Map<String, dynamic>> _post(
    String route,
    Map<String, Object?> body, {
    String? bearer,
    bool mobileClient = false,
  }) => _send(
    'POST',
    route,
    body: body,
    bearer: bearer,
    mobileClient: mobileClient,
  );

  static Future<Map<String, dynamic>> _send(
    String method,
    String route, {
    Map<String, Object?>? body,
    String? bearer,
    String? refreshCookie,
    String? csrfCookie,
    String? csrfToken,
    bool mobileClient = false,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (mobileClient) headers['X-Client-Type'] = 'flutter-mobile';
    if (bearer != null) headers['Authorization'] = 'Bearer $bearer';
    if (csrfToken != null) headers['X-CSRF-TOKEN'] = csrfToken;
    final cookies = [
      if (refreshCookie != null) 'refresh_token=$refreshCookie',
      if (csrfCookie != null) 'XSRF-TOKEN=$csrfCookie',
    ];
    if (cookies.isNotEmpty) headers['Cookie'] = cookies.join('; ');
    try {
      final request = http.Request(method, Uri.parse('$_baseUrl$route'))
        ..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final code = _problemCode(response.body);
        throw LiveApiException(
          _errorMessage(response.statusCode, code, route),
          statusCode: response.statusCode,
          code: code,
        );
      }
      if (response.body.isEmpty) return {};
      var decoded = jsonDecode(response.body);
      if (decoded is List<dynamic>) {
        decoded = <String, dynamic>{'items': decoded};
      }
      if (decoded is! Map<String, dynamic>) {
        throw const LiveApiException('Ответ backend имеет неверный формат.');
      }
      decoded['__refreshToken'] = _setCookieValue(
        response.headers['set-cookie'],
        'refresh_token',
      );
      decoded['__csrfCookie'] = _setCookieValue(
        response.headers['set-cookie'],
        'XSRF-TOKEN',
      );
      return decoded;
    } on TimeoutException {
      throw const LiveApiException(
        'Backend не ответил вовремя. Попробуйте ещё раз.',
      );
    } on SocketException {
      throw const LiveApiException(
        'Не удаётся подключиться к backend. Запустите локальный сервер.',
      );
    } on http.ClientException {
      throw const LiveApiException(
        'Не удаётся подключиться к backend. Проверьте адрес сервера.',
      );
    } on FormatException {
      throw const LiveApiException('Backend вернул некорректный ответ.');
    }
  }

  static String? _setCookieValue(String? header, String name) {
    if (header == null) return null;
    for (final part in header.split(',')) {
      final cookie = part.trim().split(';').first.trim();
      final prefix = '$name=';
      if (cookie.startsWith(prefix)) return cookie.substring(prefix.length);
    }
    return null;
  }

  static String? _problemCode(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic>
          ? decoded['code'] as String?
          : null;
    } on FormatException {
      return null;
    }
  }

  static String _errorMessage(int status, String? code, String route) {
    if (status == 401 && route == '/auth/login') {
      return 'Неверный email или пароль. Проверьте данные.';
    }
    if (status == 401) return 'Сессия завершена. Войдите снова.';
    switch (code) {
      case 'LINK_NOT_FOUND':
        return 'Ссылка на интервью недействительна.';
      case 'LINK_CLOSED':
        return 'Компания закрыла это интервью.';
      case 'ALREADY_COMPLETED':
        return 'Вы уже прошли это интервью. Повторно пройти нельзя.';
      case 'CANDIDATE_ONLY':
        return 'Интервью по ссылке проходят с аккаунта кандидата, не компании.';
      case 'COMPANY_ONLY':
        return 'Этот раздел доступен только аккаунту компании.';
      case 'EVALUATION_NOT_CONFIGURED':
        return 'Оценка недоступна: на backend не задан GEMINI_API_KEY.';
      case 'EVALUATION_PROVIDER_UNAVAILABLE':
        return 'Не удалось получить оценку от AI. Попробуйте ещё раз.';
    }
    if (code == 'ORIGIN_FORBIDDEN') {
      return 'Backend отклонил Origin мобильного приложения. Проверьте AUTH_ALLOWED_ORIGINS и адрес API.';
    }
    if (status == 403) {
      return 'Backend запретил запрос (403). Проверьте CSRF-токен и права доступа.';
    }
    if (status == 409 && route == '/auth/register') {
      return 'Этот email уже зарегистрирован.';
    }
    if (status == 429) return 'Слишком много попыток. Подождите минуту.';
    if (code == 'LIVE_AI_NOT_CONFIGURED') {
      return 'На backend не задан GEMINI_API_KEY.';
    }
    if (code == 'LIVE_AI_PROVIDER_UNAVAILABLE') {
      return 'Gemini Live временно недоступен. Повторите попытку позже.';
    }
    if (status == 503) return 'Live-интервью пока не настроено на backend.';
    if (status >= 500) return 'Ошибка backend. Попробуйте ещё раз.';
    return 'Запрос отклонён backend (HTTP $status).';
  }
}

class LiveCredential {
  const LiveCredential({
    required this.token,
    required this.model,
    required this.setup,
  });

  final String token;
  final String model;
  final Map<String, dynamic> setup;
}

Map<String, dynamic> decodeLiveServerMessage(Object? rawMessage) {
  final payload = switch (rawMessage) {
    String text => text,
    List<int> bytes => utf8.decode(bytes),
    _ => throw const FormatException('Unsupported Gemini Live message frame.'),
  };
  final decoded = jsonDecode(payload);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Gemini Live message must be a JSON object.');
  }
  return decoded;
}

const Map<String, List<String>> professionOptions = {
  'IT и технологии': [
    'Backend-разработчик',
    'Frontend-разработчик',
    'QA-инженер',
    'Data Analyst',
    'DevOps-инженер',
    'Мобильный разработчик',
  ],
  'Здравоохранение': [
    'Врач общей практики',
    'Медсестра / медбрат',
    'Фармацевт',
    'Медицинский регистратор',
  ],
  'Финансы и бухгалтерия': [
    'Бухгалтер',
    'Финансовый аналитик',
    'Банковский специалист',
    'Аудитор',
  ],
  'Продажи и маркетинг': [
    'Менеджер по продажам',
    'Маркетолог',
    'Менеджер по работе с клиентами',
    'Специалист по рекламе',
  ],
  'Образование': ['Преподаватель', 'Методист', 'Куратор обучения', 'Репетитор'],
  'Инженерия и производство': [
    'Инженер-проектировщик',
    'Инженер по качеству',
    'Мастер производства',
    'Инженер по эксплуатации',
  ],
  'HR и рекрутинг': [
    'Рекрутер',
    'HR-специалист',
    'Специалист по обучению персонала',
  ],
  'Клиентский сервис': [
    'Специалист поддержки',
    'Руководитель контакт-центра',
    'Менеджер клиентского опыта',
  ],
  'Логистика': ['Логист', 'Специалист по закупкам', 'Менеджер склада'],
};

class LiveInterviewSetupScreen extends StatefulWidget {
  const LiveInterviewSetupScreen({this.initialLanguage = 'Русский', super.key});

  final String initialLanguage;

  @override
  State<LiveInterviewSetupScreen> createState() =>
      _LiveInterviewSetupScreenState();
}

class _LiveInterviewSetupScreenState extends State<LiveInterviewSetupScreen> {
  final _jobDescription = TextEditingController();
  String _industry = professionOptions.keys.first;
  late String _language = widget.initialLanguage;
  String _level = 'Junior';
  String _profession = professionOptions.values.first.first;
  int _duration = 15;
  bool _consent = false;

  @override
  void dispose() {
    _jobDescription.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final professions = professionOptions[_industry]!;
    return Scaffold(
      appBar: AppBar(title: const Text('Настройка интервью')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            'О чём поговорим?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'AI проведёт устное интервью и сможет задавать уточняющие вопросы по ходу разговора.',
          ),
          const SizedBox(height: 22),
          const _LiveFieldLabel('1. Индустрия'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _industry,
            decoration: appInputDecoration(),
            items: professionOptions.keys
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _industry = value;
                _profession = professionOptions[value]!.first;
              });
            },
          ),
          const SizedBox(height: 17),
          const _LiveFieldLabel('2. Профессия'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: professions.contains(_profession)
                ? _profession
                : professions.first,
            decoration: appInputDecoration(),
            items: professions
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _profession = value);
            },
          ),
          const SizedBox(height: 17),
          const _LiveFieldLabel('Требования из вакансии (необязательно)'),
          const SizedBox(height: 6),
          const Text(
            'Скопируй навыки или описание вакансии и вставь сюда. Ничего с сайтов автоматически не собираем.',
            style: TextStyle(color: _liveMuted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _jobDescription,
            minLines: 4,
            maxLines: 8,
            maxLength: 8000,
            decoration: appInputDecoration(
              hintText: 'Например: опыт работы с клиентами, CRM, переговоры...',
            ),
          ),
          const SizedBox(height: 10),
          const _LiveFieldLabel('Язык разговора'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['Русский', 'Қазақша', 'Қазақша + Русский', 'English']
                .map(
                  (language) => ChoiceChip(
                    label: Text(language),
                    selected: _language == language,
                    onSelected: (_) => setState(() => _language = language),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _level,
                  decoration: appInputDecoration(labelText: 'Уровень'),
                  items: ['Intern', 'Junior', 'Middle', 'Senior']
                      .map(
                        (level) =>
                            DropdownMenuItem(value: level, child: Text(level)),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _level = value);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _duration,
                  decoration: appInputDecoration(labelText: 'Время'),
                  items: [10, 15, 20]
                      .map(
                        (minutes) => DropdownMenuItem(
                          value: minutes,
                          child: Text('$minutes минут'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _duration = value);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5DF),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.all(14),
            child: const Text(
              'Для живого диалога голос и текст вакансии передаются Gemini Live. '
              'Бесплатный тариф может использовать данные для улучшения сервиса. '
              'Камера показывает локальное превью и не отправляет видео. '
              'Используй только синтетические данные; не вставляй персональные или конфиденциальные сведения.',
              style: TextStyle(
                color: Color(0xFF765315),
                height: 1.45,
                fontSize: 12,
              ),
            ),
          ),
          CheckboxListTile(
            value: _consent,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => setState(() => _consent = value ?? false),
            title: const Text(
              'Я согласен(на) отправить голос и выбранный текст вакансии в Gemini для демо-интервью.',
              style: TextStyle(color: _liveInk, fontSize: 12, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _consent
                  ? () => Navigator.of(context).pop(
                      LiveInterviewConfig(
                        industry: _industry,
                        profession: _profession,
                        jobDescription: _jobDescription.text,
                        language: _language,
                        level: _level,
                        durationMinutes: _duration,
                      ),
                    )
                  : null,
              icon: const Icon(Icons.video_call_outlined),
              label: const Text('Перейти в комнату интервью'),
            ),
          ),
        ],
      ),
    );
  }
}

class LiveLoginScreen extends StatefulWidget {
  const LiveLoginScreen({
    required this.onAuthenticated,
    this.initialError,
    this.pendingInvitation = false,
    super.key,
  });

  final ValueChanged<LiveUser> onAuthenticated;
  final String? initialError;

  /// True when the app was opened from a company interview link.
  final bool pendingInvitation;

  @override
  State<LiveLoginScreen> createState() => _LiveLoginScreenState();
}

class _LiveLoginScreenState extends State<LiveLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _company = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        await LiveApi.register(
          email: _email.text,
          password: _password.text,
          displayName: _name.text,
          company: _company,
        );
      }
      await LiveApi.login(email: _email.text, password: _password.text);
      final user = await LiveApi.profile();
      if (mounted) widget.onAuthenticated(user);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Interview Studio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          Text(
            _register ? 'Создать аккаунт' : 'Войти',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Войди через локальный backend платформы. Для демо используй синтетический email.',
          ),
          if (widget.pendingInvitation) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0D2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Вас пригласили на интервью. Войдите или создайте аккаунт кандидата — '
                'после входа интервью откроется автоматически.',
                style: TextStyle(color: _liveInk, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Form(
            key: _formKey,
            child: Column(
              children: [
                if (_register) ...[
                  CheckboxListTile(
                    value: _company,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (value) =>
                        setState(() => _company = value ?? false),
                    title: const Text('Я регистрируюсь как компания'),
                    subtitle: const Text(
                      'Компания создаёт ссылки на интервью и видит оценки кандидатов.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _name,
                    decoration: appInputDecoration(
                      labelText: _company
                          ? 'Название компании'
                          : 'Имя для демо',
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? (_company ? 'Укажи название компании' : 'Укажи имя')
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: appInputDecoration(labelText: 'Email'),
                  validator: (value) => (value ?? '').contains('@')
                      ? null
                      : 'Укажи корректный email',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: appInputDecoration(labelText: 'Пароль'),
                  validator: (value) => (value ?? '').length >= 10
                      ? null
                      : 'Для демо нужно минимум 10 символов',
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_register ? 'Создать и войти' : 'Войти'),
            ),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _register = !_register;
                    _error = null;
                  }),
            child: Text(
              _register ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Создать',
            ),
          ),
        ],
      ),
    );
  }
}

class LiveInterviewRoom extends StatefulWidget {
  const LiveInterviewRoom({required this.config, this.linkToken, super.key});

  final LiveInterviewConfig config;

  /// Set for an interview opened from a company link. Such an interview is saved
  /// on the backend while it runs, can be resumed after a crash, and is never scored
  /// in front of the candidate.
  final String? linkToken;

  @override
  State<LiveInterviewRoom> createState() => _LiveInterviewRoomState();
}

class _LiveInterviewRoomState extends State<LiveInterviewRoom>
    with WidgetsBindingObserver {
  final _recorder = AudioRecorder();
  final List<_LiveMessage> _messages = [];
  final _transcriptRevision = ValueNotifier<int>(0);
  CameraController? _camera;
  WebSocketChannel? _channel;
  StreamSubscription<Uint8List>? _micStream;
  StreamSubscription<dynamic>? _socketStream;
  Completer<void>? _setupComplete;
  Future<void> _audioQueue = Future<void>.value();
  Timer? _timer;
  Timer? _microphoneResumeTimer;
  int _secondsRemaining = 0;
  String _status = 'Готово к подключению';
  String? _cameraStatus;
  String? _error;
  String _userDraft = '';
  String _aiDraft = '';
  bool _connecting = false;
  bool _connected = false;
  bool _micEnabled = true;
  bool _cameraEnabled = false;
  bool _assistantSpeaking = false;
  bool _assistantTurnComplete = false;
  bool _audioBufferDrained = false;
  bool _ended = false;
  bool _soundReady = false;
  bool _recorderStarted = false;
  Future<void>? _closing;

  // Company link interview state.
  String? _attemptId;
  int _elapsedSeconds = 0;
  bool _checkpointRunning = false;
  bool _submitting = false;
  bool _submitted = false;
  String? _submitError;

  // Practice evaluation state.
  InterviewEvaluation? _evaluation;
  bool _evaluating = false;
  String? _evaluationError;

  bool get _isLink => widget.linkToken != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _secondsRemaining = widget.config.durationMinutes * 60;
    unawaited(_initializeCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The app may be killed in background: save progress so the attempt can be resumed.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_checkpoint());
    }
  }

  /// Saves the running link interview on the backend. Errors are ignored:
  /// the next turn retries, and the attempt itself is never lost.
  Future<void> _checkpoint() async {
    final attemptId = _attemptId;
    if (!_isLink || attemptId == null || _checkpointRunning || _submitted) {
      return;
    }
    _checkpointRunning = true;
    try {
      await LiveApi.checkpointLinkInterview(
        attemptId,
        _transcript(),
        _elapsedSeconds,
      );
    } on LiveApiException {
      // Retried on the next turn.
    } finally {
      _checkpointRunning = false;
    }
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(
          () => _cameraStatus =
              'Камера не найдена. Проверьте работу на реальном iPhone.',
        );
        return;
      }
      final camera = cameras.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _cameraEnabled = true;
        _cameraStatus = null;
      });
    } on CameraException catch (error) {
      if (mounted) {
        setState(() {
          _cameraEnabled = false;
          _cameraStatus = (error.description?.isEmpty ?? true)
              ? 'Нет доступа к камере. Проверьте разрешение в настройках.'
              : error.description!;
        });
      }
    }
  }

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _error = null;
      _status = 'Подключаем интервьюера…';
    });
    try {
      final LiveCredential credential;
      if (_isLink) {
        if (_attemptId != null) await _checkpoint();
        final start = await LiveApi.startLinkInterview(widget.linkToken!);
        if (_attemptId == null) {
          // First connect in this screen: continue from what the backend saved.
          _attemptId = start.attemptId;
          _elapsedSeconds = start.elapsedSeconds;
          _secondsRemaining =
              (start.durationMinutes * 60 - start.elapsedSeconds).clamp(
                0,
                3600,
              );
          if (_messages.isEmpty) {
            _messages.addAll(
              start.transcript.map(
                (entry) => _LiveMessage(
                  userText: entry.userText,
                  interviewerText: entry.interviewerText,
                ),
              ),
            );
          }
        }
        credential = start.credential;
      } else {
        credential = await LiveApi.createLiveCredential(widget.config);
      }
      final resumed = _messages.isNotEmpty;
      final uri = Uri.parse(
        'wss://generativelanguage.googleapis.com/ws/'
        'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained',
      ).replace(queryParameters: {'access_token': credential.token});
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 15));
      _setupComplete = Completer<void>();
      _socketStream = channel.stream.listen(
        _handleServerMessage,
        onError: (Object error, StackTrace stack) {
          _showSocketError('Связь с Gemini Live прервалась.');
          if (!(_setupComplete?.isCompleted ?? true)) {
            _setupComplete!.completeError(
              const LiveApiException('Не удалось установить Live-сессию.'),
            );
          }
        },
        onDone: () {
          if (!_ended && mounted) {
            final reason = channel.closeReason?.trim();
            final detail = reason == null || reason.isEmpty
                ? 'код ${channel.closeCode ?? "неизвестен"}'
                : 'код ${channel.closeCode ?? "неизвестен"}: $reason';
            final message = 'Gemini Live закрыл соединение ($detail).';
            _showSocketError(message);
            if (!(_setupComplete?.isCompleted ?? true)) {
              _setupComplete!.completeError(LiveApiException(message));
            }
          }
        },
      );
      channel.sink.add(jsonEncode(credential.setup));
      await _setupComplete!.future.timeout(const Duration(seconds: 20));
      await pcm.FlutterPcmSound.setup(
        sampleRate: 24000,
        channelCount: 1,
        iosAudioCategory: pcm.IosAudioCategory.playAndRecord,
      );
      _soundReady = true;
      pcm.FlutterPcmSound.setFeedCallback(_onAudioPlaybackProgress);
      pcm.FlutterPcmSound.start();
      await _startMicrophone();
      if (!mounted) return;
      channel.sink.add(
        jsonEncode({
          'clientContent': {
            'turns': [
              {
                'role': 'user',
                'parts': [
                  {
                    'text': resumed
                        ? 'Связь прервалась, продолжаем интервью. Не здоровайся заново: коротко скажи, что продолжаем, и задай следующий вопрос.'
                        : 'Начни интервью сейчас: поприветствуй кандидата и задай первый естественный вопрос.',
                  },
                ],
              },
            ],
            'turnComplete': true,
          },
        }),
      );
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _ended || !_connected) return;
        _elapsedSeconds++;
        if (_isLink && _elapsedSeconds % 15 == 0) unawaited(_checkpoint());
        if (_secondsRemaining <= 1) {
          setState(() => _secondsRemaining = 0);
          unawaited(_endInterview());
        } else {
          setState(() => _secondsRemaining--);
        }
      });
      setState(() {
        _connected = true;
        _connecting = false;
        _status = 'Интервьюер слушает';
      });
    } on LiveApiException catch (error) {
      await _closeConnection();
      if (mounted && _isLink && error.code == 'ALREADY_COMPLETED') {
        setState(() {
          _connecting = false;
          _connected = false;
          _ended = true;
          _submitted = true;
          _status = 'Интервью завершено';
        });
        return;
      }
      if (mounted) {
        setState(() {
          _connecting = false;
          _connected = false;
          _status = 'Не удалось подключиться';
          _error = error.message;
        });
      }
    } on TimeoutException {
      await _closeConnection();
      if (mounted) {
        setState(() {
          _connecting = false;
          _status = 'Не удалось подключиться';
          _error = 'Gemini Live не ответил вовремя. Попробуйте ещё раз.';
        });
      }
    } catch (error) {
      await _closeConnection();
      if (mounted) {
        setState(() {
          _connecting = false;
          _connected = false;
          _status = 'Не удалось подключиться';
          _error =
              'Проверьте backend, доступ к микрофону и настройки Gemini Live.';
        });
      }
    }
  }

  Future<void> _startMicrophone() async {
    if (!await _recorder.hasPermission()) {
      throw const LiveApiException(
        'Нужен доступ к микрофону. Разрешите его в настройках устройства.',
      );
    }
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
      ),
    );
    _recorderStarted = true;
    _micStream = stream.listen(
      (chunk) {
        if (!_connected && _channel == null) return;
        final channel = _channel;
        if (channel == null || !_micEnabled || _assistantSpeaking) return;
        channel.sink.add(
          jsonEncode({
            'realtimeInput': {
              'audio': {
                'mimeType': 'audio/pcm;rate=16000',
                'data': base64Encode(chunk),
              },
            },
          }),
        );
      },
      onError: (Object error) {
        if (mounted) {
          setState(() => _error = 'Не удалось получить аудио с микрофона.');
        }
      },
    );
  }

  void _handleServerMessage(dynamic rawMessage) {
    late final Map<String, dynamic> decoded;
    try {
      decoded = decodeLiveServerMessage(rawMessage);
    } on FormatException {
      _showSocketError('Gemini Live вернул некорректное сообщение.');
      return;
    }
    if (decoded.containsKey('setupComplete')) {
      _setupComplete?.complete();
      return;
    }
    final providerError = decoded['error'];
    if (providerError is Map<String, dynamic>) {
      final message = providerError['message'];
      final error = LiveApiException(
        message is String && message.isNotEmpty
            ? 'Gemini Live: ${message.length > 240 ? message.substring(0, 240) : message}'
            : 'Gemini Live отклонил подключение.',
      );
      _showSocketError(error.message);
      if (!(_setupComplete?.isCompleted ?? true)) {
        _setupComplete!.completeError(error);
      }
      return;
    }
    final serverContent = decoded['serverContent'];
    if (serverContent is! Map<String, dynamic>) {
      return;
    }

    final input = serverContent['inputTranscription'];
    if (input is Map<String, dynamic> && input['text'] is String) {
      _userDraft = _mergeTranscript(_userDraft, input['text'] as String);
    }
    final output = serverContent['outputTranscription'];
    if (output is Map<String, dynamic> && output['text'] is String) {
      _aiDraft = _mergeTranscript(_aiDraft, output['text'] as String);
    }
    final modelTurn = serverContent['modelTurn'];
    if (modelTurn is Map<String, dynamic>) {
      final parts = modelTurn['parts'];
      if (parts is List) {
        for (final part in parts) {
          if (part is! Map<String, dynamic>) continue;
          final inlineData = part['inlineData'];
          if (inlineData is! Map<String, dynamic>) continue;
          final mimeType = inlineData['mimeType'];
          final data = inlineData['data'];
          if (mimeType is String &&
              mimeType.startsWith('audio/pcm') &&
              data is String) {
            _queueAudio(base64Decode(data));
          }
        }
      }
    }

    if (serverContent['turnComplete'] == true) {
      _commitDrafts();
      _assistantTurnComplete = true;
      _resumeMicrophoneAfterPlayback();
    }
    _transcriptRevision.value++;
    if (mounted) {
      setState(
        () => _status = _assistantSpeaking
            ? 'Интервьюер говорит · микрофон временно приостановлен'
            : 'Интервьюер слушает',
      );
    }
  }

  String _mergeTranscript(String current, String next) {
    final text = next.trim();
    if (text.isEmpty) return current;
    if (text.startsWith(current)) return text;
    return current.isEmpty ? text : '$current $text';
  }

  void _commitDrafts() {
    if (_userDraft.isEmpty && _aiDraft.isEmpty) return;
    _messages.add(
      _LiveMessage(
        userText: _userDraft.trim(),
        interviewerText: _aiDraft.trim(),
      ),
    );
    _userDraft = '';
    _aiDraft = '';
    _transcriptRevision.value++;
    if (_isLink) unawaited(_checkpoint());
  }

  void _queueAudio(Uint8List bytes) {
    if (bytes.lengthInBytes < 2) return;
    _microphoneResumeTimer?.cancel();
    _assistantSpeaking = true;
    _assistantTurnComplete = false;
    _audioBufferDrained = false;
    if (mounted) {
      setState(
        () => _status = 'Интервьюер говорит · микрофон временно приостановлен',
      );
    }
    _audioQueue = _audioQueue
        .then((_) async {
          final data = ByteData.sublistView(bytes);
          final samples = List<int>.generate(
            bytes.lengthInBytes ~/ 2,
            (index) => data.getInt16(index * 2, Endian.little),
          );
          await pcm.FlutterPcmSound.feed(pcm.PcmArrayInt16.fromList(samples));
        })
        .catchError((Object error) {
          if (mounted) {
            setState(() {
              _error = 'Не удалось воспроизвести ответ AI.';
              _assistantSpeaking = false;
              _assistantTurnComplete = false;
              _audioBufferDrained = false;
              _status = 'Интервьюер слушает';
            });
          }
        });
  }

  void _onAudioPlaybackProgress(int remainingFrames) {
    if (!_assistantSpeaking || remainingFrames != 0) return;
    _audioBufferDrained = true;
    _resumeMicrophoneAfterPlayback();
  }

  void _resumeMicrophoneAfterPlayback() {
    if (!_assistantSpeaking ||
        !_assistantTurnComplete ||
        !_audioBufferDrained) {
      return;
    }
    _microphoneResumeTimer?.cancel();
    _microphoneResumeTimer = Timer(const Duration(milliseconds: 400), () {
      if (!_assistantTurnComplete || !_audioBufferDrained) return;
      _assistantSpeaking = false;
      _assistantTurnComplete = false;
      _audioBufferDrained = false;
      if (mounted) {
        setState(() => _status = 'Интервьюер слушает');
      }
    });
  }

  void _showSocketError(String message) {
    if (!mounted) return;
    final wasConnected = _connected;
    setState(() {
      _connected = false;
      _connecting = false;
      _status = 'Связь прервана';
      _error = _isLink
          ? '$message Прогресс сохранён — нажмите «Продолжить интервью».'
          : message;
    });
    if (wasConnected) {
      _commitDrafts();
      unawaited(_closeConnection());
    }
  }

  Future<void> _toggleMicrophone() async {
    if (!_connected) return;
    if (_micEnabled) {
      await _micStream?.cancel();
      _micStream = null;
      await _recorder.stop();
      _recorderStarted = false;
      setState(() => _micEnabled = false);
      return;
    }
    try {
      await _startMicrophone();
      if (mounted) setState(() => _micEnabled = true);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _toggleCamera() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      setState(
        () => _error =
            _cameraStatus ??
            'Камера недоступна; интервью продолжится без видео.',
      );
      return;
    }
    if (_cameraEnabled) {
      await camera.pausePreview();
    } else {
      await camera.resumePreview();
    }
    if (mounted) setState(() => _cameraEnabled = !_cameraEnabled);
  }

  Future<void> _endInterview() async {
    if (_ended) return;
    _timer?.cancel();
    _microphoneResumeTimer?.cancel();
    _commitDrafts();
    await _closeConnection();
    await _camera?.dispose();
    _camera = null;
    _cameraEnabled = false;
    if (mounted) {
      setState(() {
        _ended = true;
        _connected = false;
        _connecting = false;
        _status = 'Интервью завершено';
      });
    }
    if (_isLink) {
      await _submitLinkResult();
    } else {
      unawaited(_evaluatePractice());
    }
  }

  /// Completes the company attempt. The candidate gets no score back.
  Future<void> _submitLinkResult() async {
    final attemptId = _attemptId;
    if (attemptId == null || _submitting || _submitted) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      await LiveApi.finishLinkInterview(
        attemptId,
        _transcript(),
        _elapsedSeconds,
      );
      if (mounted) setState(() => _submitted = true);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _submitError = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _evaluatePractice() async {
    if (_evaluating || !mounted) return;
    setState(() {
      _evaluating = true;
      _evaluationError = null;
    });
    try {
      final evaluation = await LiveApi.evaluatePractice(
        widget.config,
        _transcript(),
      );
      if (mounted) setState(() => _evaluation = evaluation);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _evaluationError = error.message);
    } finally {
      if (mounted) setState(() => _evaluating = false);
    }
  }

  Future<void> _closeConnection() =>
      _closing ??= _closeConnectionNow().whenComplete(() => _closing = null);

  Future<void> _closeConnectionNow() async {
    _timer?.cancel();
    _microphoneResumeTimer?.cancel();
    _assistantSpeaking = false;
    _assistantTurnComplete = false;
    _audioBufferDrained = false;
    await _micStream?.cancel();
    _micStream = null;
    await _socketStream?.cancel();
    _socketStream = null;
    if (_recorderStarted) {
      try {
        await _recorder.stop();
      } on Exception {
        if (mounted) {
          setState(() => _error = 'Не удалось корректно остановить микрофон.');
        }
      } finally {
        _recorderStarted = false;
      }
    }
    await _channel?.sink.close();
    _channel = null;
    if (_soundReady) {
      pcm.FlutterPcmSound.setFeedCallback(null);
      await pcm.FlutterPcmSound.release();
      _soundReady = false;
    }
  }

  void _close() {
    Navigator.of(context).pop(
      LiveInterviewResult(
        transcript: _transcript(),
        evaluation: _isLink ? null : _evaluation,
        submittedToCompany: _isLink && _submitted,
      ),
    );
  }

  Future<void> _leave() async {
    if (_ended) {
      _close();
      return;
    }
    if (_connecting) return;
    if (!_connected) {
      // Link interview: leaving keeps the attempt, it can be continued later.
      // Practice without any dialog: nothing to keep.
      if (_isLink || _messages.isEmpty) {
        Navigator.of(context).pop();
      } else {
        await _endInterview();
      }
      return;
    }
    {
      final shouldEnd = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Завершить интервью?'),
          content: Text(
            _isLink
                ? 'Ответы будут отправлены компании. Пройти это интервью повторно будет нельзя.'
                : 'Диалог завершится, после чего AI оценит ваши ответы.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Продолжить'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Завершить'),
            ),
          ],
        ),
      );
      if (shouldEnd != true) return;
    }
    await _endInterview();
  }

  List<LiveTranscriptEntry> _transcript() => _messages
      .map(
        (message) => LiveTranscriptEntry(
          userText: message.userText,
          interviewerText: message.interviewerText,
        ),
      )
      .toList(growable: false);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    final attemptId = _attemptId;
    if (_isLink && attemptId != null && !_submitted && !_ended) {
      // Left the screen mid-interview (e.g. system back): keep the progress.
      unawaited(
        LiveApi.checkpointLinkInterview(
          attemptId,
          _transcript(),
          _elapsedSeconds,
        ).catchError((Object _) {}),
      );
    }
    unawaited(_disposeResources());
    _transcriptRevision.dispose();
    super.dispose();
  }

  Future<void> _disposeResources() async {
    await _closeConnection();
    await _camera?.dispose();
    await _recorder.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _ended
                ? 'Итоги интервью'
                : _isLink
                ? 'Интервью по приглашению'
                : 'Живое интервью',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          actions: [
            if (_connected)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Text(
                    '$minutes:$seconds',
                    style: const TextStyle(
                      color: _liveAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: _ended ? _buildSummary() : _buildRoom(),
      ),
    );
  }

  Widget _buildRoom() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              Row(
                children: [
                  Expanded(child: _cameraTile()),
                  const SizedBox(width: 10),
                  Expanded(child: _interviewerTile()),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    height: 9,
                    width: 9,
                    decoration: BoxDecoration(
                      color: _assistantSpeaking
                          ? _liveAccent
                          : _connected
                          ? _liveAccent
                          : _liveMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _status,
                      style: const TextStyle(
                        color: _liveInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Text(
                    'Gemini Live',
                    style: TextStyle(color: _liveMuted, fontSize: 12),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _RoomNotice(text: _error!),
              ],
              if (_cameraStatus != null) ...[
                const SizedBox(height: 10),
                _RoomNotice(text: _cameraStatus!),
              ],
              if (!_connected && !_connecting) ...[
                const SizedBox(height: 18),
                Text(
                  '${widget.config.profession} · ${widget.config.industry}',
                  style: const TextStyle(
                    color: _liveInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Камера остаётся на устройстве. После подключения голос передаётся Gemini Live.',
                  style: TextStyle(color: _liveMuted, height: 1.4),
                ),
                if (_isLink) ...[
                  const SizedBox(height: 7),
                  const Text(
                    'Прогресс сохраняется. Если приложение закроется или пропадёт связь, '
                    'попытка не сгорит — интервью можно продолжить с того же места.',
                    style: TextStyle(color: _liveMuted, height: 1.4),
                  ),
                ],
              ],
            ],
          ),
        ),
        _roomControls(),
      ],
    );
  }

  Widget _cameraTile() {
    final camera = _camera;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: 230,
        color: const Color(0xFF111111),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (camera != null && camera.value.isInitialized && _cameraEnabled)
              CameraPreview(camera)
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Color(0xFF2F2F2F),
                      child: Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                        size: 37,
                      ),
                    ),
                    SizedBox(height: 9),
                    Text(
                      'Ваше видео',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      _cameraStatus ??
                          (_camera == null
                              ? 'Ищем камеру…'
                              : 'Камера выключена'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _camera == null
                      ? 'Вы · камера недоступна'
                      : _cameraEnabled
                      ? 'Вы · видео не отправляется'
                      : 'Вы · камера выключена',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _interviewerTile() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 230,
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          border: Border.all(
            color: _assistantSpeaking ? _liveAccent : const Color(0xFF2F2F2F),
            width: _assistantSpeaking ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: const Color(0xFF2F2F2F),
                    child: Icon(
                      _assistantSpeaking
                          ? Icons.graphic_eq_rounded
                          : Icons.smart_toy_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    'AI-интервьюер',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _assistantSpeaking ? 'Говорит' : 'Без видео',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Text(
                  'AI-интервьюер',
                  style: TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openTranscript() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        builder: (context, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Чат интервью',
                      style: TextStyle(
                        color: _liveInk,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ValueListenableBuilder<int>(
                valueListenable: _transcriptRevision,
                builder: (context, _, _) {
                  final hasTranscript =
                      _messages.isNotEmpty ||
                      _userDraft.isNotEmpty ||
                      _aiDraft.isNotEmpty;
                  if (!hasTranscript) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Здесь появятся реплики интервьюера и ваши ответы.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _liveMuted, height: 1.4),
                        ),
                      ),
                    );
                  }
                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      ..._messages.map(_MessageBubble.new),
                      if (_userDraft.isNotEmpty)
                        _MessageBubble(
                          _LiveMessage(
                            userText: _userDraft,
                            interviewerText: '',
                          ),
                          isDraft: true,
                        ),
                      if (_aiDraft.isNotEmpty)
                        _MessageBubble(
                          _LiveMessage(userText: '', interviewerText: _aiDraft),
                          isDraft: true,
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roomControls() {
    if (_ended) return const SizedBox.shrink();
    if (!_connected) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: SizedBox(
            height: 52,
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _connecting ? null : _connect,
              icon: _connecting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.call_rounded),
              label: Text(
                _connecting
                    ? 'Подключаемся…'
                    : _messages.isNotEmpty
                    ? 'Продолжить интервью'
                    : 'Подключиться',
              ),
            ),
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E2E2))),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _RoomControl(
              icon: _micEnabled && !_assistantSpeaking
                  ? Icons.mic_rounded
                  : Icons.mic_off_rounded,
              label: !_micEnabled
                  ? 'Микрофон выкл.'
                  : _assistantSpeaking
                  ? 'Пауза'
                  : 'Микрофон',
              onTap: _toggleMicrophone,
            ),
            _RoomControl(
              icon: _cameraEnabled
                  ? Icons.videocam_rounded
                  : Icons.videocam_off_rounded,
              label: 'Камера',
              onTap: _toggleCamera,
            ),
            _RoomControl(
              icon: Icons.chat_bubble_outline_rounded,
              label: 'Чат',
              onTap: _openTranscript,
            ),
            _RoomControl(
              icon: Icons.call_end_rounded,
              label: 'Завершить',
              destructive: true,
              onTap: _leave,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      children: [
        if (_isLink) _linkSummary() else _practiceSummary(),
        const SizedBox(height: 22),
        const Text(
          'Транскрипт интервью',
          style: TextStyle(
            color: _liveInk,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        ..._messages.map(_MessageBubble.new),
        if (_messages.isEmpty)
          const Text(
            'Транскрипт не получен или был пустым.',
            style: TextStyle(color: _liveMuted),
          ),
        const SizedBox(height: 22),
        SizedBox(
          height: 50,
          child: FilledButton(
            onPressed: _submitting ? null : _close,
            child: const Text('Вернуться в приложение'),
          ),
        ),
      ],
    );
  }

  Widget _linkSummary() {
    final String title;
    final String text;
    if (_submitting) {
      title = 'Отправляем ответы…';
      text = 'Подождите несколько секунд.';
    } else if (_submitError != null) {
      title = 'Ответы ещё не отправлены';
      text =
          '$_submitError\nПрогресс сохранён: можно повторить отправку сейчас или позже, открыв ссылку снова.';
    } else {
      title = 'Спасибо, интервью завершено';
      text = 'Ваши ответы переданы компании. Результат интервью компания сообщит вам сама.';
    }
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9B8),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _submitting
              ? const SizedBox(
                  height: 28,
                  width: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Icon(
                  _submitError != null
                      ? Icons.cloud_off_rounded
                      : Icons.mark_email_read_outlined,
                  color: _liveInk,
                  size: 32,
                ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              color: _liveInk,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(text, style: const TextStyle(color: _liveMuted, height: 1.5)),
          if (_submitError != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _submitLinkResult,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Отправить ещё раз'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _practiceSummary() {
    final evaluation = _evaluation;
    if (evaluation != null) return EvaluationView(evaluation: evaluation);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9B8),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_evaluating || _evaluationError == null)
            const SizedBox(
              height: 28,
              width: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          else
            const Icon(Icons.error_outline_rounded, color: _liveInk, size: 32),
          const SizedBox(height: 16),
          Text(
            _evaluationError == null || _evaluating
                ? 'AI оценивает ваши ответы…'
                : 'Не удалось получить оценку',
            style: const TextStyle(
              color: _liveInk,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _evaluationError == null || _evaluating
                ? 'Обычно это занимает 10–30 секунд.'
                : _evaluationError!,
            style: const TextStyle(color: _liveMuted, height: 1.5),
          ),
          if (_evaluationError != null && !_evaluating) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _evaluatePractice,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Попробовать ещё раз'),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiveMessage {
  const _LiveMessage({required this.userText, required this.interviewerText});

  final String userText;
  final String interviewerText;
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble(this.message, {this.isDraft = false});

  final _LiveMessage message;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (message.interviewerText.isNotEmpty)
          _Bubble(
            label: 'AI-интервьюер',
            text: message.interviewerText,
            leading: true,
            isDraft: isDraft,
          ),
        if (message.userText.isNotEmpty)
          _Bubble(
            label: 'Вы',
            text: message.userText,
            leading: false,
            isDraft: isDraft,
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.label,
    required this.text,
    required this.leading,
    required this.isDraft,
  });

  final String label;
  final String text;
  final bool leading;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final color = leading ? Colors.white : const Color(0xFFFFE9B8);
    return Align(
      alignment: leading ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 330),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(17),
          border: leading ? Border.all(color: const Color(0xFFE2E2E2)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: _liveMuted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              style: const TextStyle(
                color: _liveInk,
                height: 1.4,
                fontSize: 13,
              ),
            ),
            if (isDraft)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Сейчас',
                  style: TextStyle(color: _liveMuted, fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RoomControl extends StatelessWidget {
  const _RoomControl({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final Future<void> Function() onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => unawaited(onTap()),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              backgroundColor: destructive
                  ? const Color(0xFFFFE8E8)
                  : const Color(0xFFF6F6F6),
              child: Icon(
                icon,
                color: destructive ? const Color(0xFFD84343) : _liveInk,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: _liveMuted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveFieldLabel extends StatelessWidget {
  const _LiveFieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _liveInk,
        fontWeight: FontWeight.w700,
        fontSize: 14,
      ),
    );
  }
}

class _RoomNotice extends StatelessWidget {
  const _RoomNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFECEC),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFF9B3131), fontSize: 12),
      ),
    );
  }
}

String languageCode(String label) => switch (label) {
  'English' => 'ENGLISH',
  'Қазақша' => 'KAZAKH',
  'Қазақша + Русский' => 'KAZAKH_RUSSIAN_MIXED',
  _ => 'RUSSIAN',
};

String languageLabel(String? code) => switch (code) {
  'ENGLISH' => 'English',
  'KAZAKH' => 'Қазақша',
  'KAZAKH_RUSSIAN_MIXED' => 'Қазақша + Русский',
  _ => 'Русский',
};

String levelCode(String label) => switch (label) {
  'Intern' => 'INTERN',
  'Middle' => 'MIDDLE',
  'Senior' => 'SENIOR',
  _ => 'JUNIOR',
};

String levelLabel(String? code) => switch (code) {
  'INTERN' => 'Intern',
  'MIDDLE' => 'Middle',
  'SENIOR' => 'Senior',
  _ => 'Junior',
};

const interviewLanguages = [
  'Русский',
  'Қазақша',
  'Қазақша + Русский',
  'English',
];
const interviewLevels = ['Intern', 'Junior', 'Middle', 'Senior'];

InputDecoration appInputDecoration({String? labelText, String? hintText}) =>
    InputDecoration(
      labelText: labelText,
      hintText: hintText,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE2E2E2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _liveAccent, width: 1.4),
      ),
    );
