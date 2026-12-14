import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api_models.dart';
import 'live_interview.dart';

const _ink = Color(0xFF111111);
const _muted = Color(0xFF2F2F2F);

class LinkInterviewOutcome {
  const LinkInterviewOutcome({required this.info, required this.result});

  final LinkInterviewInfo info;
  final LiveInterviewResult result;
}

/// Page a candidate lands on after opening a company link.
/// One account has one attempt; an unfinished attempt is continued, not restarted.
class LinkInterviewScreen extends StatefulWidget {
  const LinkInterviewScreen({required this.token, super.key});

  final String token;

  @override
  State<LinkInterviewScreen> createState() => _LinkInterviewScreenState();
}

class _LinkInterviewScreenState extends State<LinkInterviewScreen> {
  LinkInterviewInfo? _info;
  String? _error;
  bool _loading = true;
  bool _consent = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await LiveApi.openLinkInterview(widget.token);
      if (mounted) setState(() => _info = info);
    } on LiveApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _start(LinkInterviewInfo info) async {
    final config = LiveInterviewConfig(
      industry: info.industry,
      profession: info.profession,
      jobDescription: '',
      language: languageLabel(info.language),
      level: levelLabel(info.level),
      durationMinutes: info.durationMinutes,
    );
    final result = await Navigator.of(context).push<LiveInterviewResult>(
      MaterialPageRoute(
        builder: (_) =>
            LiveInterviewRoom(config: config, linkToken: widget.token),
      ),
    );
    if (!mounted) return;
    if (result != null && result.submittedToCompany) {
      Navigator.of(context)
          .pop(LinkInterviewOutcome(info: info, result: result));
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Интервью по приглашению')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ErrorState(message: _error!, onRetry: _load)
          : _buildInfo(_info!),
    );
  }

  Widget _buildInfo(LinkInterviewInfo info) {
    final completed = info.status == 'COMPLETED';
    final inProgress = info.status == 'IN_PROGRESS';
    final minutesLeft = ((info.durationMinutes * 60 - info.elapsedSeconds) / 60)
        .ceil();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Text(
          completed ? 'Интервью пройдено' : 'Вас пригласили\nна интервью',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 18),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                info.companyName,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(info.title, style: const TextStyle(color: _muted)),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _Line(
                Icons.work_outline_rounded,
                '${info.profession} · ${levelLabel(info.level)}',
              ),
              _Line(Icons.translate_rounded, languageLabel(info.language)),
              _Line(
                Icons.timer_outlined,
                'До ${info.durationMinutes} минут, живой голосовой диалог',
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (completed)
          const _Notice(
            icon: Icons.mark_email_read_outlined,
            text:
                'Вы уже прошли это интервью — ответы переданы компании. '
                'С одного аккаунта интервью проходится только один раз.',
          )
        else ...[
          if (inProgress)
            _Notice(
              icon: Icons.restore_rounded,
              text:
                  'Интервью было прервано, но попытка сохранена. '
                  'Можно продолжить с того же места — осталось примерно $minutesLeft мин.',
            )
          else
            const _Notice(
              icon: Icons.info_outline_rounded,
              text:
                  'Интервью можно пройти только один раз. Если случайно выйдете '
                  'или пропадёт связь — попытка не сгорит, вы сможете продолжить.',
            ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _consent,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => setState(() => _consent = value ?? false),
            title: const Text(
              'Согласен(на): голос передаётся Gemini Live для проведения интервью, '
              'а транскрипт и ответы — этой компании.',
              style: TextStyle(color: _ink, fontSize: 12, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _consent ? () => _start(info) : null,
              icon: const Icon(Icons.video_call_outlined),
              label: Text(
                inProgress ? 'Продолжить интервью' : 'Начать интервью',
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.link_off_rounded, size: 42, color: _muted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onRetry, child: const Text('Повторить')),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Icon(icon, size: 17, color: const Color(0xFFE0A019)),
        const SizedBox(width: 9),
        Expanded(
          child: Text(text, style: const TextStyle(color: _muted)),
        ),
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF5DF),
      borderRadius: BorderRadius.circular(15),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _ink, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: _ink, fontSize: 13, height: 1.45),
          ),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFE2E2E2)),
    ),
    child: child,
  );
}
