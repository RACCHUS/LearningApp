import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';

/// NS-4: help for the résumé from what the learner did in the app. Every
/// part runs on the device; nothing here is sent or stored on a server.

/// One occupation from the O*NET 31.0 Database, as the app keeps it
/// (`tool/onet_job_words.py`): the title, the skills rated most important
/// and the core tasks, most important first.
class OnetJob {
  const OnetJob({
    required this.code,
    required this.title,
    required this.skills,
    required this.tasks,
  });

  final String code;
  final String title;
  final List<String> skills;
  final List<String> tasks;
}

/// The job words file (`assets/onet/onet_31_0_job_words.json`).
class OnetJobWords {
  OnetJobWords({
    required this.release,
    required this.credit,
    required this.jobs,
  });

  factory OnetJobWords.fromJson(Map<String, dynamic> json) {
    final names = [for (final s in json['skills'] as List) s as String];
    return OnetJobWords(
      release: json['release'] as String,
      credit: json['credit'] as String,
      jobs: [
        for (final raw in json['jobs'] as List)
          if (raw is Map<String, dynamic>)
            OnetJob(
              code: raw['code'] as String,
              title: raw['title'] as String,
              skills: [for (final i in raw['skills'] as List) names[i as int]],
              tasks: [for (final t in raw['tasks'] as List) t as String],
            ),
      ],
    );
  }

  final String release;
  final String credit;
  final List<OnetJob> jobs;

  /// Jobs whose title holds every word typed, ignoring case and a final
  /// "s". Titles starting with the first word come first. At most [limit].
  List<OnetJob> search(String query, {int limit = 8}) {
    final words = _words(query);
    if (words.isEmpty) return const [];
    final hits = <(int, OnetJob)>[];
    for (final job in jobs) {
      final titleWords = _words(job.title);
      final all = words.every(
        (w) => titleWords.any((t) => t.startsWith(w) || _stem(t) == _stem(w)),
      );
      if (!all) continue;
      final first =
          titleWords.isNotEmpty && titleWords.first.startsWith(words.first);
      hits.add((first ? 0 : 1, job));
    }
    hits.sort((a, b) {
      final rank = a.$1.compareTo(b.$1);
      return rank != 0 ? rank : a.$2.title.length.compareTo(b.$2.title.length);
    });
    return [for (final h in hits.take(limit)) h.$2];
  }

  static List<String> _words(String text) => RegExp(
    r'[a-z0-9]+',
  ).allMatches(text.toLowerCase()).map((m) => m.group(0)!).toList();
}

/// A line the app can back up about something the learner studied here.
/// Only counts the app knows; never "passed", "certified" or "mastered".
class ResumeStudyLine {
  const ResumeStudyLine({
    required this.key,
    required this.title,
    required this.practiced,
    required this.total,
  });

  final String key;
  final String title;
  final int practiced;
  final int total;

  String get text => ResumeTexts.studyLine(title, practiced, total);

  /// The Education entry it becomes when the learner adds it. Dates are left
  /// for the learner, who knows when they started.
  ResumeEducation toEducation() => ResumeEducation(
    institution: ResumeTexts.studyInstitution,
    credential: text,
  );

  /// Whether the résumé already holds this line (added before).
  bool isIn(Resume r) => r.education.any(
    (e) =>
        e.institution.trim() == ResumeTexts.studyInstitution &&
        e.credential.trim().startsWith(ResumeTexts.studyLinePrefix(title)),
  );

  /// Lines for goals with at least one topic practised, most practised first.
  static List<ResumeStudyLine> from(
    Iterable<({String key, String title, int practiced, int total})> goals,
  ) {
    final seen = <String>{};
    final lines = <ResumeStudyLine>[];
    for (final g in goals) {
      final title = g.title.trim();
      if (title.isEmpty || g.practiced <= 0 || g.total <= 0) continue;
      if (!seen.add(g.key)) continue;
      lines.add(
        ResumeStudyLine(
          key: g.key,
          title: title,
          practiced: g.practiced.clamp(0, g.total),
          total: g.total,
        ),
      );
    }
    lines.sort((a, b) => b.practiced.compareTo(a.practiced));
    return lines;
  }
}

/// Which of a job ad's words the résumé already uses. The ad is compared in
/// memory and never saved.
class JobAdComparison {
  const JobAdComparison({required this.found, required this.missing});

  final List<String> found;
  final List<String> missing;

  bool get isEmpty => found.isEmpty && missing.isEmpty;

  /// The ad's most frequent words (at most [limit]), split by whether the
  /// résumé uses them. Common words and job-ad filler are skipped.
  static JobAdComparison compare(
    String ad,
    String resumeText, {
    int limit = 24,
  }) {
    final counts = <String, int>{};
    final firstSeen = <String, int>{};
    final shown = <String, String>{};
    for (final (i, word) in _tokens(ad).indexed) {
      if (word.length < 3 ||
          _stopWords.contains(word) ||
          RegExp(r'^\d+$').hasMatch(word)) {
        continue;
      }
      final stem = _stem(word);
      counts[stem] = (counts[stem] ?? 0) + 1;
      firstSeen.putIfAbsent(stem, () => i);
      shown.putIfAbsent(stem, () => word);
    }
    final ranked = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0 ? byCount : firstSeen[a]!.compareTo(firstSeen[b]!);
      });
    final mine = {for (final w in _tokens(resumeText)) _stem(w)};
    final found = <String>[];
    final missing = <String>[];
    for (final stem in ranked.take(limit)) {
      (mine.contains(stem) ? found : missing).add(shown[stem]!);
    }
    return JobAdComparison(found: found, missing: missing);
  }

  static List<String> _tokens(String text) => RegExp(
    r"[a-z0-9][a-z0-9+#]*(?:['-][a-z0-9+#]+)*",
  ).allMatches(text.toLowerCase()).map((m) => m.group(0)!).toList();

  static const _stopWords = {
    'the',
    'and',
    'for',
    'are',
    'but',
    'not',
    'you',
    'your',
    'yours',
    'our',
    'ours',
    'we',
    'with',
    'will',
    'can',
    'may',
    'must',
    'should',
    'would',
    'could',
    'this',
    'that',
    'these',
    'those',
    'from',
    'into',
    'onto',
    'over',
    'under',
    'about',
    'above',
    'below',
    'have',
    'has',
    'had',
    'having',
    'was',
    'were',
    'been',
    'being',
    'who',
    'whom',
    'whose',
    'what',
    'when',
    'where',
    'why',
    'how',
    'which',
    'while',
    'their',
    'they',
    'them',
    'his',
    'her',
    'hers',
    'its',
    'all',
    'any',
    'each',
    'other',
    'some',
    'such',
    'than',
    'then',
    'there',
    'here',
    'also',
    'only',
    'very',
    'more',
    'most',
    'less',
    'least',
    'per',
    'via',
    'etc',
    'including',
    'include',
    'includes',
    'within',
    'without',
    'across',
    'after',
    'before',
    'during',
    'between',
    'through',
    'both',
    'either',
    'neither',
    'own',
    'same',
    'one',
    'two',
    'three',
    'well',
    'able',
    'ability',
    'abilities',
    'job',
    'jobs',
    'role',
    'roles',
    'position',
    'positions',
    'candidate',
    'candidates',
    'applicant',
    'applicants',
    'apply',
    'company',
    'companies',
    'employer',
    'employee',
    'employees',
    'work',
    'working',
    'works',
    'team',
    'teams',
    'experience',
    'experienced',
    'years',
    'year',
    'month',
    'months',
    'week',
    'weeks',
    'day',
    'days',
    'hour',
    'hours',
    'time',
    'full',
    'part',
    'new',
    'strong',
    'excellent',
    'good',
    'great',
    'preferred',
    'required',
    'requirements',
    'requirement',
    'responsibilities',
    'responsibility',
    'duties',
    'duty',
    'qualifications',
    'qualification',
    'skills',
    'skill',
    'knowledge',
    'opportunity',
    'opportunities',
    'equal',
    'benefits',
    'benefit',
    'salary',
    'pay',
    'paid',
    'please',
    'help',
    'make',
    'use',
    'using',
    'used',
    'like',
    'just',
    'get',
    'need',
    'needs',
    'needed',
    'want',
    'looking',
    'join',
    'seeking',
    'ensure',
    'related',
    'relevant',
    'similar',
    'based',
    'level',
    'plus',
  };
}

/// A word without a plain English ending, so "managed" meets "manage" and
/// "customers" meets "customer".
String _stem(String word) {
  var w = word;
  for (final end in const ['ing', 'ies', 'ed', 'es', 's']) {
    if (w.length > end.length + 3 && w.endsWith(end)) {
      w = w.substring(0, w.length - end.length);
      if (end == 'ies') w = '${w}y';
      break;
    }
  }
  if (w.length > 4 && w.endsWith('e')) w = w.substring(0, w.length - 1);
  return w;
}
