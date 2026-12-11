import 'package:learning_pwa/models/resume/resume_from_app.dart';

/// Help me figure it out, FIO-1 (LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09
/// .md §12.1-§12.2): finding a job by any name people use for it, and the
/// interest scores and Job Zones the interview uses. Everything here runs on
/// the device; what a learner types is never sent anywhere.

/// One occupation's other names, interest scores and Job Zone, from
/// `assets/onet/onet_31_0_job_finder.json` (`tool/onet_job_finder.py`).
class JobFinderEntry {
  const JobFinderEntry({
    required this.code,
    required this.zone,
    required this.interests,
    required this.names,
  });

  final String code;

  /// O*NET Job Zone, 1 (little preparation) to 5 (extensive preparation).
  final int zone;

  /// Six scores from 1 to 7, in [JobFinderData.interestAreas] order.
  final List<double> interests;

  /// Other names for the job, the ones people use most first.
  final List<String> names;

  /// Indexes into [JobFinderData.interestAreas] of the two highest scores,
  /// highest first (ties keep the fixed order).
  List<int> get topInterests {
    final order = List<int>.generate(interests.length, (i) => i)
      ..sort((a, b) {
        final byScore = interests[b].compareTo(interests[a]);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    return order.take(2).toList();
  }
}

/// The job finder file.
class JobFinderData {
  JobFinderData({
    required this.release,
    required this.credit,
    required this.interestAreas,
    required this.byCode,
  });

  factory JobFinderData.fromJson(Map<String, dynamic> json) {
    final areas = [for (final a in json['interest_areas'] as List) a as String];
    return JobFinderData(
      release: json['release'] as String,
      credit: json['credit'] as String,
      interestAreas: areas,
      byCode: {
        for (final raw in json['jobs'] as List)
          if (raw is Map<String, dynamic>)
            raw['code'] as String: JobFinderEntry(
              code: raw['code'] as String,
              zone: raw['zone'] as int,
              interests: [
                for (final v in raw['interests'] as List) (v as num).toDouble(),
              ],
              names: [for (final n in raw['names'] as List) n as String],
            ),
      },
    );
  }

  final String release;
  final String credit;

  /// Realistic, Investigative, Artistic, Social, Enterprising, Conventional.
  final List<String> interestAreas;
  final Map<String, JobFinderEntry> byCode;
}

/// A job found by a search. [alsoCalled] is the other name that matched
/// when the title itself didn't.
class JobMatch {
  const JobMatch(this.job, {this.alsoCalled});

  final OnetJob job;
  final String? alsoCalled;
}

/// Jobs for what the learner typed, best first, at most [limit].
///
/// Every typed word has to match a word of the title, or of one other name:
/// the whole word (a final "s" aside), its start, or (for words of five
/// letters or more) the word with one letter wrong, missing or extra.
/// Titles beat other names. Within each, whole words beat word starts and
/// word starts beat typos; a title starting with the first word, and an
/// other name that is exactly what was typed, come first. Then shorter
/// titles. Without [finder] only titles are searched.
List<JobMatch> findJobs(
  OnetJobWords words,
  JobFinderData? finder,
  String query, {
  int limit = 8,
}) {
  final typed = jobSearchWords(query);
  if (typed.isEmpty) return const [];
  final hits = <(int, JobMatch)>[];
  for (final job in words.jobs) {
    final titleWords = jobSearchWords(job.title);
    final titleFit = _fit(typed, titleWords);
    if (titleFit != null) {
      final first =
          titleWords.isNotEmpty && titleWords.first.startsWith(typed.first);
      hits.add((titleFit * 2 + (first ? 0 : 1), JobMatch(job)));
      continue;
    }
    final entry = finder?.byCode[job.code];
    if (entry == null) continue;
    int? best;
    String? bestName;
    for (final name in entry.names) {
      final nameWords = jobSearchWords(name);
      final fit = _sameWords(typed, nameWords) ? -1 : _fit(typed, nameWords);
      if (fit != null && (best == null || fit < best)) {
        best = fit;
        bestName = name;
        if (fit < 0) break;
      }
    }
    if (best != null) {
      hits.add((7 + best, JobMatch(job, alsoCalled: bestName)));
    }
  }
  hits.sort((a, b) {
    final rank = a.$1.compareTo(b.$1);
    return rank != 0
        ? rank
        : a.$2.job.title.length.compareTo(b.$2.job.title.length);
  });
  return [for (final h in hits.take(limit)) h.$2];
}

/// Lower-case letters and digits only, split into words.
List<String> jobSearchWords(String text) => RegExp(
  r'[a-z0-9]+',
).allMatches(text.toLowerCase()).map((m) => m.group(0)!).toList();

/// The same forgiving match for other lists searched on the device (the
/// topic directory, FIO-10): -1 when [target] is exactly the typed words,
/// else as [_fit].
int? searchWordsFit(List<String> typed, List<String> target) =>
    _sameWords(typed, target) ? -1 : _fit(typed, target);

/// How well every typed word matches [target]: 0 whole words, 1 some only
/// at a word start, 2 some only with a typo allowance; null when some word
/// doesn't match.
int? _fit(List<String> typed, List<String> target) {
  var fit = 0;
  for (final w in typed) {
    if (target.any((t) => _stem(t) == _stem(w))) continue;
    if (target.any((t) => t.startsWith(w))) {
      if (fit < 1) fit = 1;
      continue;
    }
    if (w.length >= 5 && target.any((t) => _nearly(w, t))) {
      fit = 2;
      continue;
    }
    return null;
  }
  return fit;
}

bool _sameWords(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (_stem(a[i]) != _stem(b[i])) return false;
  }
  return true;
}

String _stem(String w) =>
    w.length > 3 && w.endsWith('s') ? w.substring(0, w.length - 1) : w;

/// One letter wrong, missing or extra, against the whole word or against
/// its start (the learner may still be typing).
bool _nearly(String typed, String word) {
  if (word.length < 4) return false;
  if (_withinOne(typed, word)) return true;
  for (final len in [typed.length - 1, typed.length, typed.length + 1]) {
    if (len > 3 &&
        len < word.length &&
        _withinOne(typed, word.substring(0, len))) {
      return true;
    }
  }
  return false;
}

bool _withinOne(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0, j = 0, edits = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++edits > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (a.length < b.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return edits + (a.length - i) + (b.length - j) <= 1;
}

/// The O*NET jobs for occupation codes a goal is linked to (SOC codes such
/// as `15-2051`, or O*NET codes such as `15-2051.00`). Each code gives its
/// own job when O*NET has one (`15-2051.00`, Data Scientists); only a code
/// with no job of its own gives its specialties (`15-2051.01`, …), so one
/// linked job's specialties never crowd out the others.
List<OnetJob> jobsForCodes(Iterable<String> codes, List<OnetJob> jobs) {
  final found = <String, OnetJob>{};
  for (final code in codes) {
    final own = [
      for (final j in jobs)
        if (j.code == code || j.code == '$code.00') j,
    ];
    final matches = own.isNotEmpty
        ? own
        : [
            for (final j in jobs)
              if (j.code.startsWith('$code.')) j,
          ];
    for (final j in matches) {
      found[j.code] = j;
    }
  }
  return found.values.toList();
}
