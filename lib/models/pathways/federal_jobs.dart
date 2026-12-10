/// Open federal jobs from USAJOBS for a career (next steps NS-8,
/// `content.federal_jobs`). Fetched live by the `usajobs-search` Edge
/// Function; nothing is stored.
class FederalJob {
  const FederalJob({
    required this.title,
    required this.organization,
    required this.location,
    required this.url,
    this.closesOn,
  });

  final String title;
  final String organization;
  final String location;
  final String url;
  final DateTime? closesOn;

  static FederalJob? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'];
    final url = raw['url'];
    if (title is! String || title.isEmpty || url is! String) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || !(uri.host == 'www.usajobs.gov' || uri.host == 'usajobs.gov')) {
      return null;
    }
    final closes = raw['closes_on'];
    return FederalJob(
      title: title,
      organization: raw['organization'] is String ? raw['organization'] as String : '',
      location: raw['location'] is String ? raw['location'] as String : '',
      url: url,
      closesOn: closes is String ? DateTime.tryParse(closes) : null,
    );
  }
}

/// What the function answered. [jobs] is empty when the feature is off, not
/// set up, or USAJOBS could not be reached; [searchUrl] always works.
class FederalJobsAnswer {
  const FederalJobsAnswer({required this.jobs, required this.total, required this.searchUrl, this.problem});

  final List<FederalJob> jobs;
  final int total;
  final String searchUrl;

  /// null when the listing came back; otherwise why there is only a link.
  final String? problem;

  static String searchUrlFor(String keyword) =>
      'https://www.usajobs.gov/search/results/?k=${Uri.encodeQueryComponent(keyword).replaceAll('+', '%20')}';

  factory FederalJobsAnswer.fromJson(Object? raw, String keyword) {
    final map = raw is Map ? raw : const {};
    final jobs = <FederalJob>[
      for (final j in (map['jobs'] is List ? map['jobs'] as List : const [])) ?FederalJob.fromJson(j),
    ];
    final total = map['total'] is num ? (map['total'] as num).toInt() : jobs.length;
    return FederalJobsAnswer(jobs: jobs, total: total, searchUrl: searchUrlFor(keyword));
  }

  factory FederalJobsAnswer.linkOnly(String keyword, String problem) =>
      FederalJobsAnswer(jobs: const [], total: 0, searchUrl: searchUrlFor(keyword), problem: problem);
}

/// Learner-facing words (need the owner's yes before the switch goes on).
class FederalJobsTexts {
  static const title = 'Federal jobs';
  static const note = 'Open jobs with the U.S. government from USAJOBS, the official site. '
      'You apply on USAJOBS; LearningApp only shows the list.';
  static const none = 'No open federal jobs matched this career right now.';
  static const unavailable = "The federal job list isn't available here right now.";
  static const seeAll = 'See all on USAJOBS';
  static String closes(DateTime d) => 'Closes ${_months[d.month - 1]} ${d.day}, ${d.year}';
  static String count(int shown, int total) =>
      total > shown ? 'Showing $shown of $total open jobs.' : '';
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
}
