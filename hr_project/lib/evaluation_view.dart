import 'package:material_ui/material_ui.dart';

import 'api_models.dart';

const _ink = Color(0xFF111111);
const _muted = Color(0xFF2F2F2F);

Color scoreColor(int score) {
  if (score >= 75) return const Color(0xFF2E9E5B);
  if (score >= 50) return const Color(0xFFE0A019);
  return const Color(0xFFD84343);
}

String scoreLabel(int score) {
  if (score >= 85) return 'Отлично';
  if (score >= 70) return 'Хорошо';
  if (score >= 50) return 'Средне';
  if (score >= 30) return 'Слабо';
  return 'Недостаточно';
}

/// Small "78/100" pill for lists.
class ScoreBadge extends StatelessWidget {
  const ScoreBadge({required this.score, super.key});

  final int score;

  @override
  Widget build(BuildContext context) {
    final color = scoreColor(score);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$score/100',
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Full evaluation: overall score, criteria, strengths and what to improve.
class EvaluationView extends StatelessWidget {
  const EvaluationView({required this.evaluation, super.key});

  final InterviewEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    final score = evaluation.overallScore;
    final color = scoreColor(score);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF111111), Color(0xFF2F2F2F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              SizedBox(
                height: 84,
                width: 84,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: score / 100,
                      strokeWidth: 8,
                      backgroundColor: Colors.white12,
                      color: color,
                    ),
                    Center(
                      child: Text(
                        '$score',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Оценка интервью',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${scoreLabel(score)} · $score из 100',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (evaluation.summary.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Card(
            child: Text(
              evaluation.summary,
              style: const TextStyle(color: _ink, height: 1.45),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Heading('По критериям'),
              for (final criterion in evaluation.criteria) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        criterion.name,
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${criterion.score}/10',
                      style: TextStyle(
                        color: scoreColor(criterion.score * 10),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: criterion.score / 10,
                    minHeight: 6,
                    backgroundColor: const Color(0xFFEDEDED),
                    color: scoreColor(criterion.score * 10),
                  ),
                ),
                if (criterion.comment.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    criterion.comment,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        if (evaluation.strengths.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ListCard(
            title: 'Сильные стороны',
            icon: Icons.thumb_up_alt_outlined,
            items: evaluation.strengths,
          ),
        ],
        if (evaluation.improvements.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ListCard(
            title: 'Что улучшить',
            icon: Icons.trending_up_rounded,
            items: evaluation.improvements,
          ),
        ],
      ],
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.title,
    required this.icon,
    required this.items,
  });

  final String title;
  final IconData icon;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Heading(title),
          for (final item in items) ...[
            const SizedBox(height: 9),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 17, color: _muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item,
                    style: const TextStyle(color: _ink, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: _ink,
      fontSize: 15,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFE2E2E2)),
    ),
    child: child,
  );
}
