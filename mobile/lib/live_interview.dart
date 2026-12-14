import 'dart:async';

import 'practice_cv.dart';

import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart'
    show MethodChannel, Clipboard, ClipboardData;
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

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
    this.profile = const {},
    this.training = false,
  });

  final String industry;
  final String profession;
  final String jobDescription;
  final String language;
  final String level;
  final int durationMinutes;
  final Profile profile;
  final bool training;
}

class LiveApiException implements Exception {
  const LiveApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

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
  });

  final String id;
  final String email;
  final String? displayName;
  final String? uiLocale;
  final String? preferredLanguage;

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
}

class LiveInterviewResult {
  const LiveInterviewResult({required this.transcript});

  final List<LiveTranscriptEntry> transcript;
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
  }) async {
    await _post('/auth/register', {
      'email': email.trim(),
      'password': password,
      'displayName': displayName.trim(),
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

  static Future<Map<String, dynamic>> _private(
    String method,
    String route,
    Map<String, Object?>? body,
  ) async {
    await _ensureFreshToken();
    final token = _accessToken;
    if (token == null) {
      throw const LiveApiException('Сначала войдите в демо-аккаунт.');
    }
    return _send(method, route, body: body, bearer: token);
  }

  static Future<Profile> profileRequest(String method, Profile? data) async {
    final value = await _private(
      method,
      method == 'POST' ? '/resumes/parse' : '/me/resume',
      data,
    );
    return {
      for (final key in ['experience', 'projects', 'skills', 'education'])
        key: value[key] as String? ?? '',
    };
  }

  static Map<String, Object?> practiceContext(
    LiveInterviewConfig config,
    List<Map<String, String>> history,
    int seconds,
  ) => {
    'industry': config.industry,
    'profession': config.profession,
    'jobDescription': config.jobDescription.trim(),
    'language': _languageCode(config.language),
    'level': _levelCode(config.level),
    'durationMinutes': config.durationMinutes,
    'secondsLeft': seconds,
    if (config.profile.isNotEmpty) 'profile': config.profile,
    'history': history,
  };

  static Future<LocalReply> turn(
    LiveInterviewConfig config,
    List<Map<String, String>> history,
    int seconds,
  ) async => LocalReply.parse(
    await _private(
      'POST',
      '/live/turn',
      practiceContext(config, history, seconds),
    ),
  );

  static Future<String> suggest(
    LiveInterviewConfig config,
    List<Map<String, String>> history,
    int seconds,
    String question,
    String? previous,
  ) async {
    if (!config.training || config.profile.isEmpty) {
      throw const LiveApiException('Нужно резюме для тренировки.');
    }
    final result = await _private('POST', '/live/suggestion', {
      'context': practiceContext(config, history, seconds),
      'question': question,
      'previous': previous,
    });
    return LocalReply.parse(result).text;
  }

  static String _languageCode(String label) => switch (label) {
    'English' => 'ENGLISH',
    'Қазақша' => 'KAZAKH',
    'Қазақша + Русский' => 'KAZAKH_RUSSIAN_MIXED',
    _ => 'RUSSIAN',
  };

  static String _levelCode(String label) => switch (label) {
    'Intern' => 'INTERN',
    'Middle' => 'MIDDLE',
    'Senior' => 'SENIOR',
    _ => 'JUNIOR',
  };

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
      final streamed = await _client
          .send(request)
          .timeout(
            Duration(
              seconds: (route.startsWith('/live/') || route == '/resumes/parse')
                  ? 100
                  : 15,
            ),
          );
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final code = _problemCode(response.body);
        throw LiveApiException(
          _errorMessage(response.statusCode, code),
          statusCode: response.statusCode,
        );
      }
      if (response.body.isEmpty) return {};
      final decoded = jsonDecode(response.body);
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

  static String _errorMessage(int status, String? code) {
    if (status == 401) return 'Неверный email или пароль. Проверьте данные.';
    if (code == 'ORIGIN_FORBIDDEN') {
      return 'Backend отклонил Origin мобильного приложения. Проверьте AUTH_ALLOWED_ORIGINS и адрес API.';
    }
    if (status == 403) {
      return 'Backend запретил запрос (403). Проверьте CSRF-токен и права доступа.';
    }
    if (status == 409) return 'Этот email уже зарегистрирован.';
    if (status == 429) return 'Слишком много попыток. Подождите минуту.';
    if (code == 'LIVE_AI_BUSY') {
      return 'Модель занята. Повторите через несколько секунд.';
    }
    if (code == 'LIVE_AI_TIMEOUT') {
      return 'Модель не успела ответить. Попробуйте снова.';
    }
    if (code == 'PROFILE_REQUIRED') {
      return 'Нужен заполненный профиль для тренировки.';
    }
    if (code == 'LIVE_AI_PROVIDER_UNAVAILABLE') {
      return 'Интервьюер Ollama временно недоступен. Повторите попытку позже.';
    }
    if (status == 503) return 'Live-интервью пока не настроено на backend.';
    if (status >= 500) return 'Ошибка backend. Попробуйте ещё раз.';
    return 'Запрос отклонён backend (HTTP $status).';
  }
}

class LocalReply {
  const LocalReply(this.text, this.finished);
  final String text;
  final bool finished;
  factory LocalReply.parse(Map<String, dynamic> data) {
    final text = data['text'];
    final finished = data['finished'];
    if (text is! String || text.trim().isEmpty || finished is! bool) {
      throw const LiveApiException('Некорректный ответ интервьюера.');
    }
    return LocalReply(text.trim(), finished);
  }
}

const Map<String, List<String>> _professionOptions = {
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
  String _industry = _professionOptions.keys.first;
  late String _language = widget.initialLanguage;
  String _level = 'Junior';
  String _profession = _professionOptions.values.first.first;
  int _duration = 15;
  bool _consent = false;
  Profile _profile = {};
  bool _training = false;

  Future<void> _editCv() async {
    final result = await Navigator.push<Profile>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CvEditor(initial: _profile, request: LiveApi.profileRequest),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _profile = result.values.any((v) => v.trim().isNotEmpty) ? result : {};
      if (_profile.isEmpty) _training = false;
      _consent = false;
    });
  }

  @override
  void dispose() {
    _jobDescription.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final professions = _professionOptions[_industry]!;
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
            decoration: _inputDecoration(),
            items: _professionOptions.keys
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _industry = value;
                _profession = _professionOptions[value]!.first;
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
            decoration: _inputDecoration(),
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
            decoration: _inputDecoration(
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
                  decoration: _inputDecoration(labelText: 'Уровень'),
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
                  decoration: _inputDecoration(labelText: 'Время'),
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
          OutlinedButton.icon(
            onPressed: _editCv,
            icon: const Icon(Icons.description_outlined),
            label: Text(
              _profile.isEmpty ? 'Добавить резюме' : 'Проверить резюме',
            ),
          ),
          if (_profile.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                _profile = {};
                _training = false;
                _consent = false;
              }),
              child: const Text('Не использовать резюме'),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _training,
            onChanged: _profile.isEmpty
                ? null
                : (value) => setState(() => _training = value),
            title: Text(
              _training
                  ? 'Тренировка с подсказками'
                  : 'Симуляция без подсказок',
            ),
            subtitle: Text(
              _profile.isEmpty
                  ? 'Добавьте резюме для примеров ответов.'
                  : 'Подсказки видите только вы.',
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5DF),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.all(14),
            child: const Text(
              'Профиль, текст вакансии и ответы получает локальная модель Ollama. История сохраняется на устройстве. '
              'Системные службы речи могут использовать интернет. Можно отвечать текстом. '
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
              'Я согласен(на) передать текст интервью локальной модели и сохранить историю на устройстве.',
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
                        training: _training,
                        profile: _profile,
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
    super.key,
  });

  final ValueChanged<LiveUser> onAuthenticated;
  final String? initialError;

  @override
  State<LiveLoginScreen> createState() => _LiveLoginScreenState();
}

class _LiveLoginScreenState extends State<LiveLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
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
          const SizedBox(height: 20),
          Form(
            key: _formKey,
            child: Column(
              children: [
                if (_register) ...[
                  TextFormField(
                    controller: _name,
                    decoration: _inputDecoration(labelText: 'Имя для демо'),
                    validator: (value) =>
                        (value ?? '').trim().isEmpty ? 'Укажи имя' : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _inputDecoration(labelText: 'Email'),
                  validator: (value) => (value ?? '').contains('@')
                      ? null
                      : 'Укажи корректный email',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: _inputDecoration(labelText: 'Пароль'),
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
  const LiveInterviewRoom({required this.config, super.key});

  final LiveInterviewConfig config;

  @override
  State<LiveInterviewRoom> createState() => _LiveInterviewRoomState();
}

Map<String, String>? installedVoice(List<dynamic> voices, String locale) {
  for (final voice in voices.whereType<Map>()) {
    final tag = voice['locale'];
    final name = voice['name'];
    if (tag is String &&
        name is String &&
        tag.replaceAll('_', '-').toLowerCase() == locale.toLowerCase() &&
        voice['network_required'].toString() == '0' &&
        !voice['features'].toString().contains('notInstalled') &&
        !name.endsWith('-server')) {
      return {'locale': tag, 'name': name};
    }
  }
  return null;
}

class _LiveInterviewRoomState extends State<LiveInterviewRoom> {
  final _speech = SpeechToText();
  final _tts = FlutterTts();
  final _answer = TextEditingController();
  final _history = <Map<String, String>>[];
  bool _finished = false;
  int _hintRevision = 0;
  String? _hint;
  bool _hintBusy = false;
  String? _hintError;

  Future<void> _requestHint() async {
    if (!widget.config.training || _finished || _ended || _hintBusy) return;
    final revision = ++_hintRevision;
    setState(() {
      _hintBusy = true;
      _hintError = null;
    });
    try {
      final value = await LiveApi.suggest(
        widget.config,
        List.of(_history),
        _secondsRemaining,
        _messages.last.interviewerText,
        _hint,
      );
      if (mounted && !_ended && revision == _hintRevision) {
        setState(() => _hint = value);
      }
    } catch (error) {
      if (mounted && !_ended && revision == _hintRevision) {
        setState(
          () => _hintError = error is LiveApiException
              ? error.message
              : 'Не удалось получить подсказку.',
        );
      }
    } finally {
      if (mounted && !_ended && revision == _hintRevision) {
        setState(() => _hintBusy = false);
      }
    }
  }

  Widget _hintCard() => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xfffff5df),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.auto_awesome, size: 18),
            SizedBox(width: 8),
            Text(
              'Пример ответа',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_hintBusy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          const Text(
            'Готовлю пример по вашему резюме. Можно отвечать, не дожидаясь подсказки.',
          ),
        ],
        if (_hintError != null) Text(_hintError!),
        if (_hint != null)
          SelectableText(
            _hint!,
            style: const TextStyle(fontSize: 15, height: 1.45),
          ),
        const SizedBox(height: 8),
        const Text(
          'Проверьте факты и ответьте своими словами. Этот текст не отправляется интервьюеру.',
          style: TextStyle(fontSize: 12),
        ),
        if (!_hintBusy)
          Wrap(
            children: [
              TextButton.icon(
                onPressed: _connecting ? null : _requestHint,
                icon: const Icon(Icons.refresh),
                label: Text(
                  _hintError != null ? 'Повторить' : 'Другой вариант',
                ),
              ),
              if (_hint != null)
                IconButton(
                  tooltip: 'Скопировать',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: _hint!)),
                ),
            ],
          ),
      ],
    ),
  );

  String get _locale => switch (widget.config.language) {
    'English' => 'en-US',
    'Қазақша' => 'kk-KZ',
    _ => 'ru-RU',
  };

  final List<_LiveMessage> _messages = [];
  final _transcriptRevision = ValueNotifier<int>(0);
  CameraController? _camera;
  Timer? _timer;
  int _secondsRemaining = 0;
  String _status = 'Готово к подключению';
  String? _cameraStatus;
  String? _error;
  bool _connecting = false;
  bool _connected = false;
  bool _micEnabled = false;
  bool _cameraEnabled = false;
  bool _assistantSpeaking = false;
  bool _voiceFailed = false;
  Timer? _speechTimeout;
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.config.durationMinutes * 60;
    _tts.setCompletionHandler(_finishSpeech);
    _tts.setCancelHandler(_finishSpeech);
    _tts.setErrorHandler((_) => _finishSpeech(failed: true));
    unawaited(_initializeCamera());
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
    if (_connecting || _finished || _ended || _micEnabled) return;
    final answer = _answer.text.trim();
    if (_connected && answer.isEmpty) return;
    final next = [
      ..._history,
      if (_connected)
        {'question': _messages.last.interviewerText, 'answer': answer},
    ];
    setState(() {
      _connecting = true;
      _error = null;
      _status = 'Интервьюер думает…';
    });
    try {
      final reply = await LiveApi.turn(widget.config, next, _secondsRemaining);
      if (!mounted || _ended) return;
      _history
        ..clear()
        ..addAll(next);
      _answer.clear();
      setState(() {
        if (_messages.isNotEmpty) {
          final previous = _messages.removeLast();
          _messages.add(
            _LiveMessage(
              userText: answer,
              interviewerText: previous.interviewerText,
            ),
          );
        }
        _messages.add(_LiveMessage(userText: '', interviewerText: reply.text));
        _connected = true;
        _hintRevision++;
        _hint = null;
        _hintBusy = false;
        _hintError = null;
        _finished = reply.finished;
        _status = _finished ? 'Обратная связь' : 'Ваш ответ';
      });
      _transcriptRevision.value++;
      if (_finished) {
        _timer?.cancel();
      } else {
        _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() => _secondsRemaining--);
          if (_secondsRemaining <= 0) unawaited(_endInterview());
        });
      }
      unawaited(_speak(reply.text));
      if (widget.config.training && !_finished) unawaited(_requestHint());
    } on LiveApiException catch (e) {
      if (mounted && !_ended) {
        setState(() {
          _error = e.message;
          _status = 'Повторите попытку';
        });
      }
    } finally {
      if (mounted && !_ended) setState(() => _connecting = false);
    }
  }

  void _finishSpeech({bool failed = false}) {
    if (!mounted || _ended || !_assistantSpeaking) return;
    _speechTimeout?.cancel();
    setState(() {
      _assistantSpeaking = false;
      _voiceFailed = failed;
    });
  }

  Future<void> _stopVoice() async {
    _finishSpeech();
    await _tts.stop();
  }

  Future<void> _installVoice() async {
    try {
      if (await const MethodChannel('interview/voices')
              .invokeMethod<bool>('install') ==
          true) {
        return;
      }
    } catch (_) {
      // Some Android engines do not provide a voice manager.
    }
    if (mounted) {
      setState(
        () => _error =
            'Откройте настройки синтеза речи Android и скачайте голос $_locale.',
      );
    }
  }

  Future<void> _speak(String text) async {
    if (_assistantSpeaking || _micEnabled || _ended) return;
    setState(() {
      _assistantSpeaking = true;
      _voiceFailed = false;
    });
    _speechTimeout = Timer(const Duration(minutes: 2), () {
      _finishSpeech(failed: true);
      unawaited(_tts.stop());
    });
    try {
      // Android can report synthesis errors without resolving an awaited speak.
      await _tts.awaitSpeakCompletion(false);
      if (Platform.isIOS) {
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [],
        );
      }
      final selected = await _tts.setLanguage(_locale);
      if (selected == 0 || selected == false) {
        _finishSpeech(failed: true);
        return;
      }
      if (Platform.isAndroid) {
        final voices = await _tts.getVoices;
        if (voices is List) {
          final voice = installedVoice(voices, _locale);
          if (voice != null) await _tts.setVoice(voice);
        }
      }
      if (!mounted || _ended || !_assistantSpeaking || _micEnabled) return;
      final started = await _tts.speak(text, focus: true);
      if (started == 0 || started == false) _finishSpeech(failed: true);
    } catch (_) {
      _finishSpeech(failed: true);
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_connecting || _finished || _ended) return;
    if (_micEnabled) {
      await _speech.stop();
      if (mounted) setState(() => _micEnabled = false);
      return;
    }
    if (_assistantSpeaking) await _stopVoice();
    if (!mounted || _ended) return;
    setState(() {
      _micEnabled = true;
      _error = null;
    });
    void stopped({bool failed = false}) {
      if (!mounted || _ended) return;
      setState(() {
        _micEnabled = false;
        if (failed) _error = 'Диктовка недоступна. Введите ответ вручную.';
      });
    }

    try {
      final ready = await _speech.initialize(
        onError: (_) => stopped(failed: true),
        onStatus: (status) {
          if (status == 'done') stopped();
        },
      );
      if (!ready) {
        stopped(failed: true);
        return;
      }
      if (!mounted || !_micEnabled || _ended) return;
      final prefix = _answer.text.trim();
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: _locale.replaceAll('-', '_'),
          listenFor: const Duration(minutes: 2),
        ),
        onResult: (result) {
          if (!mounted || _ended || !_micEnabled) return;
          _answer.text = '$prefix ${result.recognizedWords}'.trim();
          if (result.finalResult) stopped();
        },
      );
    } catch (_) {
      stopped(failed: true);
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
    _ended = true;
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
  }

  Future<void> _closeConnection() async {
    _speechTimeout?.cancel();
    if (_micEnabled) await _speech.cancel();
    if (_assistantSpeaking) await _tts.stop();
  }

  Future<void> _leave() async {
    if (!_ended && _connected) {
      final shouldEnd = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Завершить интервью?'),
          content: const Text(
            'Диалог завершится. Транскрипт сохранится в истории на устройстве.',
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
    if (mounted) {
      Navigator.of(context).pop(LiveInterviewResult(transcript: _transcript()));
    }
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
    _timer?.cancel();
    _answer.dispose();
    unawaited(_disposeResources());
    _transcriptRevision.dispose();
    super.dispose();
  }

  Future<void> _disposeResources() async {
    await _closeConnection();
    await _camera?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return PopScope(
      canPop: _ended,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _ended ? 'Итоги интервью' : 'Живое интервью',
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
                    'Ollama',
                    style: TextStyle(color: _liveMuted, fontSize: 12),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _RoomNotice(text: _error!),
              ],
              if (_connected) ...[
                const SizedBox(height: 12),
                _MessageBubble(_messages.last),
                if (_voiceFailed) ...[
                  _RoomNotice(
                    text:
                        'Не удалось озвучить ответ. Установите голос $_locale и повторите воспроизведение.',
                  ),
                  if (Platform.isAndroid)
                    TextButton(
                      onPressed: _installVoice,
                      child: const Text('Установить голос'),
                    ),
                ],
                TextButton.icon(
                  onPressed: _connecting || _micEnabled
                      ? null
                      : _assistantSpeaking
                      ? _stopVoice
                      : () => _speak(_messages.last.interviewerText),
                  icon: Icon(
                    _assistantSpeaking
                        ? Icons.stop_rounded
                        : Icons.volume_up_rounded,
                  ),
                  label: Text(_assistantSpeaking ? 'Остановить' : 'Прослушать'),
                ),
                if (!_finished && widget.config.training && !_connecting)
                  _hintCard(),
                if (!_finished)
                  TextField(
                    controller: _answer,
                    enabled: !_connecting && !_micEnabled,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 4000,
                    decoration: InputDecoration(
                      hintText: _micEnabled
                          ? 'Говорите…'
                          : 'Введите ответ или нажмите микрофон',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.send_rounded),
                        onPressed:
                            _connecting || _micEnabled || _assistantSpeaking
                            ? null
                            : _connect,
                      ),
                    ),
                  ),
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
                  'Камера остаётся на устройстве. Проверьте текст диктовки перед отправкой.',
                  style: TextStyle(color: _liveMuted, height: 1.4),
                ),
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
                  final hasTranscript = _messages.isNotEmpty;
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
                    children: [..._messages.map(_MessageBubble.new)],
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
              label: Text(_connecting ? 'Подключаемся…' : 'Подключиться'),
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
              label: _finished
                  ? 'Итог'
                  : _micEnabled
                  ? 'Стоп'
                  : 'Диктовка',
              onTap: _finished ? _endInterview : _toggleMicrophone,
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
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFFFE9B8),
            borderRadius: BorderRadius.circular(23),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                color: _liveAccent,
                size: 32,
              ),
              SizedBox(height: 16),
              Text(
                'Разговор завершён',
                style: TextStyle(
                  color: _liveInk,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 7),
              Text(
                'Это демо не выставляет баллы и не оценивает пригодность к найму. '
                'Диалог не сохранён на сервере.',
                style: TextStyle(color: _liveMuted, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Транскрипт этого запуска',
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
            onPressed: () =>
                Navigator.of(context)
                    .pop(LiveInterviewResult(transcript: _transcript())),
            child: const Text('Вернуться в приложение'),
          ),
        ),
      ],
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

InputDecoration _inputDecoration({String? labelText, String? hintText}) =>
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
