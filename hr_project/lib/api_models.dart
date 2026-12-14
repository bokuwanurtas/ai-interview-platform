// Data classes for interview evaluation and company interview links.

class EvaluationCriterion {
  const EvaluationCriterion({
    required this.name,
    required this.score,
    required this.comment,
  });

  final String name;
  final int score; // 0..10
  final String comment;

  factory EvaluationCriterion.fromJson(Map<String, dynamic> json) =>
      EvaluationCriterion(
        name: json['name'] as String? ?? '',
        score: (json['score'] as num?)?.toInt() ?? 0,
        comment: json['comment'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {
    'name': name,
    'score': score,
    'comment': comment,
  };
}

class InterviewEvaluation {
  const InterviewEvaluation({
    required this.overallScore,
    required this.summary,
    required this.criteria,
    required this.strengths,
    required this.improvements,
  });

  final int overallScore; // 0..100
  final String summary;
  final List<EvaluationCriterion> criteria;
  final List<String> strengths;
  final List<String> improvements;

  factory InterviewEvaluation.fromJson(Map<String, dynamic> json) =>
      InterviewEvaluation(
        overallScore: (json['overallScore'] as num?)?.toInt() ?? 0,
        summary: json['summary'] as String? ?? '',
        criteria: (json['criteria'] as List<dynamic>? ?? const [])
            .map(
              (item) =>
                  EvaluationCriterion.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        strengths: _strings(json['strengths']),
        improvements: _strings(json['improvements']),
      );

  Map<String, Object?> toJson() => {
    'overallScore': overallScore,
    'summary': summary,
    'criteria': criteria.map((item) => item.toJson()).toList(),
    'strengths': strengths,
    'improvements': improvements,
  };
}

/// Interview link as the candidate sees it. Never contains a score.
class LinkInterviewInfo {
  const LinkInterviewInfo({
    required this.companyName,
    required this.title,
    required this.industry,
    required this.profession,
    required this.language,
    required this.level,
    required this.durationMinutes,
    required this.status,
    required this.elapsedSeconds,
  });

  final String companyName;
  final String title;
  final String industry;
  final String profession;
  final String language; // API code, e.g. RUSSIAN
  final String level; // API code, e.g. JUNIOR
  final int durationMinutes;
  final String status; // NOT_STARTED | IN_PROGRESS | COMPLETED
  final int elapsedSeconds;

  factory LinkInterviewInfo.fromJson(Map<String, dynamic> json) =>
      LinkInterviewInfo(
        companyName: json['companyName'] as String? ?? 'Компания',
        title: json['title'] as String? ?? '',
        industry: json['industry'] as String? ?? '',
        profession: json['profession'] as String? ?? '',
        language: json['language'] as String? ?? 'RUSSIAN',
        level: json['level'] as String? ?? 'JUNIOR',
        durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 15,
        status: json['status'] as String? ?? 'NOT_STARTED',
        elapsedSeconds: (json['elapsedSeconds'] as num?)?.toInt() ?? 0,
      );
}

class CompanyLink {
  const CompanyLink({
    required this.id,
    required this.token,
    required this.title,
    required this.industry,
    required this.profession,
    required this.jobDescription,
    required this.language,
    required this.level,
    required this.durationMinutes,
    required this.active,
    required this.createdAt,
    required this.completedCount,
    required this.inProgressCount,
  });

  final String id;
  final String token;
  final String title;
  final String industry;
  final String profession;
  final String? jobDescription;
  final String language;
  final String level;
  final int durationMinutes;
  final bool active;
  final DateTime createdAt;
  final int completedCount;
  final int inProgressCount;

  /// The link the company sends. Opening it on a phone launches the app.
  String get url => interviewLinkUrl(token);

  factory CompanyLink.fromJson(Map<String, dynamic> json) => CompanyLink(
    id: json['id'] as String,
    token: json['token'] as String,
    title: json['title'] as String? ?? '',
    industry: json['industry'] as String? ?? '',
    profession: json['profession'] as String? ?? '',
    jobDescription: json['jobDescription'] as String?,
    language: json['language'] as String? ?? 'RUSSIAN',
    level: json['level'] as String? ?? 'JUNIOR',
    durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 15,
    active: json['active'] as bool? ?? true,
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    completedCount: (json['completedCount'] as num?)?.toInt() ?? 0,
    inProgressCount: (json['inProgressCount'] as num?)?.toInt() ?? 0,
  );
}

class LinkAttempt {
  const LinkAttempt({
    required this.id,
    required this.candidateName,
    required this.candidateEmail,
    required this.status,
    required this.evaluationStatus,
    required this.score,
    required this.startedAt,
    required this.finishedAt,
  });

  final String id;
  final String candidateName;
  final String candidateEmail;
  final String status; // IN_PROGRESS | COMPLETED
  final String evaluationStatus; // PENDING | READY | FAILED
  final int? score;
  final DateTime startedAt;
  final DateTime? finishedAt;

  factory LinkAttempt.fromJson(Map<String, dynamic> json) => LinkAttempt(
    id: json['id'] as String,
    candidateName: json['candidateName'] as String? ?? '',
    candidateEmail: json['candidateEmail'] as String? ?? '',
    status: json['status'] as String? ?? 'IN_PROGRESS',
    evaluationStatus: json['evaluationStatus'] as String? ?? 'PENDING',
    score: (json['score'] as num?)?.toInt(),
    startedAt: DateTime.parse(json['startedAt'] as String).toLocal(),
    finishedAt: json['finishedAt'] == null
        ? null
        : DateTime.parse(json['finishedAt'] as String).toLocal(),
  );
}

const interviewLinkScheme = 'interviewstudio';

String interviewLinkUrl(String token) =>
    '$interviewLinkScheme://interview/$token';

/// Accepts a full link (`interviewstudio://interview/<token>`) or a bare code.
String? parseInterviewToken(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  final candidate = uri != null && uri.pathSegments.isNotEmpty
      ? uri.pathSegments.last
      : text;
  return RegExp(r'^[A-Za-z0-9_-]{20,64}$').hasMatch(candidate)
      ? candidate
      : null;
}

List<String> _strings(Object? value) => (value as List<dynamic>? ?? const [])
    .whereType<String>()
    .toList(growable: false);
