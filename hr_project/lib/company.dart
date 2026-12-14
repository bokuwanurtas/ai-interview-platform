import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api_models.dart';
import 'evaluation_view.dart';
import 'live_interview.dart';

const _ink = Color(0xFF111111);
const _muted = Color(0xFF2F2F2F);
const _accent = Color(0xFFFFCB74);

String _date(DateTime time) =>
    '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}.${time.year} '
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// Home of a company account: its interview links.
class CompanyHomeScreen extends StatefulWidget {
  const CompanyHomeScreen({
    required this.user,
    required this.onLogout,
    super.key,
  });

  final LiveUser user;
  final Future<void> Function() onLogout;

  @override
  State<CompanyHomeScreen> createState() => _CompanyHomeScreenState();
}

class _CompanyHomeScreenState extends State<CompanyHomeScreen> {
  List<CompanyLink> _links = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final links = await LiveApi.companyLinks();
      if (mounted) setState(() => _links = links);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final link = await Navigator.of(context).push<CompanyLink>(
      MaterialPageRoute(builder: (_) => const CreateLinkScreen()),
    );
    if (link == null || !mounted) return;
    await _load();
    if (!mounted) return;
    await _open(link);
  }

  Future<void> _open(CompanyLink link) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => LinkDetailScreen(link: link)),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user.displayName?.trim().isNotEmpty ?? false
        ? widget.user.displayName!.trim()
        : widget.user.email;
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          IconButton(
            tooltip: 'Выйти из аккаунта',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: _accent,
        foregroundColor: _ink,
        icon: const Icon(Icons.add_link_rounded),
        label: const Text('Новое интервью'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  Text(
                    'Интервью компании',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Создайте интервью, отправьте ссылку кандидатам и смотрите их оценки — сильные сверху.',
                  ),
                  const SizedBox(height: 18),
                  if (_error != null)
                    _Panel(child: Text(_error!))
                  else if (_links.isEmpty)
                    const _Panel(
                      child: Text(
                        'Пока нет интервью. Нажмите «Новое интервью», чтобы задать параметры и получить ссылку.',
                      ),
                    )
                  else
                    ..._links.map(
                      (link) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _open(link),
                          child: _Panel(
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: link.active
                                      ? const Color(0xFFFFE9B8)
                                      : const Color(0xFFEDEDED),
                                  child: const Icon(
                                    Icons.link_rounded,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        link.title,
                                        style: const TextStyle(
                                          color: _ink,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${link.profession} · ${levelLabel(link.level)} · ${link.durationMinutes} мин',
                                        style: const TextStyle(
                                          color: _muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Прошли: ${link.completedCount}'
                                        '${link.inProgressCount > 0 ? ' · в процессе: ${link.inProgressCount}' : ''}'
                                        '${link.active ? '' : ' · закрыто'}',
                                        style: const TextStyle(
                                          color: _muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: _muted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// The company sets all interview parameters here; the candidate can't change them.
class CreateLinkScreen extends StatefulWidget {
  const CreateLinkScreen({super.key});

  @override
  State<CreateLinkScreen> createState() => _CreateLinkScreenState();
}

class _CreateLinkScreenState extends State<CreateLinkScreen> {
  final _title = TextEditingController();
  final _jobDescription = TextEditingController();
  String _industry = professionOptions.keys.first;
  String _profession = professionOptions.values.first.first;
  String _language = 'Русский';
  String _level = 'Junior';
  int _duration = 15;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _jobDescription.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim().isEmpty
        ? '$_profession ($_level)'
        : _title.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final link = await LiveApi.createCompanyLink(
        title: title,
        industry: _industry,
        profession: _profession,
        jobDescription: _jobDescription.text,
        language: _language,
        level: _level,
        durationMinutes: _duration,
      );
      if (mounted) Navigator.of(context).pop(link);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final professions = professionOptions[_industry]!;
    return Scaffold(
      appBar: AppBar(title: const Text('Новое интервью')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          TextField(
            controller: _title,
            maxLength: 160,
            decoration: appInputDecoration(
              labelText: 'Название (видят кандидаты)',
              hintText: 'Например: Junior Backend, осенний набор',
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _industry,
            decoration: appInputDecoration(labelText: 'Индустрия'),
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
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            key: ValueKey(_industry),
            initialValue: professions.contains(_profession)
                ? _profession
                : professions.first,
            decoration: appInputDecoration(labelText: 'Профессия'),
            items: professions
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _profession = value);
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _jobDescription,
            minLines: 4,
            maxLines: 8,
            maxLength: 8000,
            decoration: appInputDecoration(
              labelText: 'Требования вакансии (необязательно)',
              hintText: 'Навыки и обязанности — по ним AI задаёт вопросы и оценивает ответы',
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Язык интервью',
            style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: interviewLanguages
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
                  items: interviewLevels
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
                  items: [10, 15, 20, 30]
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
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_link_rounded),
              label: const Text('Создать ссылку'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Link + its candidates ranked by score.
class LinkDetailScreen extends StatefulWidget {
  const LinkDetailScreen({required this.link, super.key});

  final CompanyLink link;

  @override
  State<LinkDetailScreen> createState() => _LinkDetailScreenState();
}

class _LinkDetailScreenState extends State<LinkDetailScreen> {
  late CompanyLink _link = widget.link;
  List<LinkAttempt> _attempts = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final attempts = await LiveApi.linkAttempts(_link.id);
      if (mounted) setState(() => _attempts = attempts);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link.url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Ссылка скопирована — отправьте её кандидату'),
      ),
    );
  }

  Future<void> _toggleActive() async {
    try {
      final link = await LiveApi.setCompanyLinkActive(_link.id, !_link.active);
      if (mounted) setState(() => _link = link);
    } on LiveApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final completed = _attempts.where((a) => a.status == 'COMPLETED').toList();
    final inProgress = _attempts.where((a) => a.status != 'COMPLETED').toList();
    return Scaffold(
      appBar: AppBar(title: Text(_link.title)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_link.profession} · ${levelLabel(_link.level)}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_link.industry} · ${languageLabel(_link.language)} · ${_link.durationMinutes} мин',
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            _link.url,
                            style: const TextStyle(fontSize: 12, color: _ink),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Скопировать ссылку',
                          onPressed: _copy,
                          icon: const Icon(Icons.copy_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Каждый аккаунт может пройти интервью один раз. Кандидат не видит свою оценку.',
                    style: TextStyle(color: _muted, fontSize: 11),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _link.active,
                    onChanged: (_) => _toggleActive(),
                    title: const Text('Приём кандидатов открыт'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Кандидаты (${completed.length})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text('Отсортированы по оценке: сильные первыми.'),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              _Panel(child: Text(_error!))
            else if (_attempts.isEmpty)
              const _Panel(
                child: Text('Пока никто не прошёл интервью по этой ссылке.'),
              )
            else ...[
              for (var i = 0; i < completed.length; i++)
                _AttemptTile(
                  rank: i + 1,
                  attempt: completed[i],
                  onTap: () => _openAttempt(completed[i]),
                ),
              if (inProgress.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Проходят сейчас',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                for (final attempt in inProgress)
                  _AttemptTile(
                    attempt: attempt,
                    onTap: () => _openAttempt(attempt),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openAttempt(LinkAttempt attempt) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AttemptDetailScreen(linkId: _link.id, attempt: attempt),
      ),
    );
    if (mounted) await _load();
  }
}

class _AttemptTile extends StatelessWidget {
  const _AttemptTile({required this.attempt, required this.onTap, this.rank});

  final LinkAttempt attempt;
  final VoidCallback onTap;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final Widget trailing;
    if (attempt.status != 'COMPLETED') {
      trailing = const Text(
        'В процессе',
        style: TextStyle(color: _muted, fontSize: 12),
      );
    } else if (attempt.score != null) {
      trailing = ScoreBadge(score: attempt.score!);
    } else if (attempt.evaluationStatus == 'FAILED') {
      trailing = const Text(
        'Оценка не удалась,\nповторим автоматически',
        textAlign: TextAlign.end,
        style: TextStyle(color: _muted, fontSize: 11),
      );
    } else {
      trailing = const Text(
        'Оценивается…',
        style: TextStyle(color: _muted, fontSize: 12),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: _Panel(
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFFFE9B8),
                child: rank == null
                    ? const Icon(Icons.hourglass_top_rounded, color: _ink)
                    : Text(
                        '$rank',
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attempt.candidateName,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      attempt.candidateEmail,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class AttemptDetailScreen extends StatefulWidget {
  const AttemptDetailScreen({
    required this.linkId,
    required this.attempt,
    super.key,
  });

  final String linkId;
  final LinkAttempt attempt;

  @override
  State<AttemptDetailScreen> createState() => _AttemptDetailScreenState();
}

class _AttemptDetailScreenState extends State<AttemptDetailScreen> {
  LinkAttempt? _attempt;
  InterviewEvaluation? _evaluation;
  List<LiveTranscriptEntry> _transcript = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final detail = await LiveApi.linkAttempt(
        widget.linkId,
        widget.attempt.id,
      );
      if (mounted) {
        setState(() {
          _attempt = detail.attempt;
          _evaluation = detail.evaluation;
          _transcript = detail.transcript;
        });
      }
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt ?? widget.attempt;
    final evaluation = _evaluation;
    return Scaffold(
      appBar: AppBar(title: Text(attempt.candidateName)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Text(
                    '${attempt.candidateEmail}\n'
                    'Начал(а): ${_date(attempt.startedAt)}'
                    '${attempt.finishedAt == null ? '' : '\nЗавершил(а): ${_date(attempt.finishedAt!)}'}',
                    style: const TextStyle(color: _muted, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    _Panel(child: Text(_error!))
                  else if (evaluation != null)
                    EvaluationView(evaluation: evaluation)
                  else
                    _Panel(
                      child: Text(
                        attempt.status != 'COMPLETED'
                            ? 'Кандидат ещё проходит интервью. Оценка появится после завершения.'
                            : attempt.evaluationStatus == 'FAILED'
                            ? 'AI не смог оценить интервью. Оценка будет повторена автоматически — обновите экран позже.'
                            : 'AI оценивает интервью. Потяните вниз, чтобы обновить.',
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text(
                    'Транскрипт',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  if (_transcript.isEmpty)
                    const _Panel(child: Text('Транскрипт пуст.'))
                  else
                    ..._transcript.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (entry.interviewerText.isNotEmpty) ...[
                                const Text(
                                  'AI-интервьюер',
                                  style: TextStyle(
                                    color: Color(0xFFE0A019),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(entry.interviewerText),
                              ],
                              if (entry.userText.isNotEmpty) ...[
                                if (entry.interviewerText.isNotEmpty)
                                  const SizedBox(height: 12),
                                const Text(
                                  'Кандидат',
                                  style: TextStyle(
                                    color: Color(0xFFE0A019),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(entry.userText),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFE2E2E2)),
    ),
    child: child,
  );
}
