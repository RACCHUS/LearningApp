import 'package:flutter/material.dart';
import 'package:learning_pwa/services/analytics/analytics_eligibility.dart';
import 'package:learning_pwa/services/analytics/lesson_comparisons.dart';
import 'package:learning_pwa/services/analytics/product_analytics_overview_service.dart';
import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';
import 'package:learning_pwa/widgets/analytics/analytics_eligibility_view.dart';
import 'package:learning_pwa/widgets/analytics/lesson_comparisons_view.dart';
import 'package:learning_pwa/widgets/analytics/product_analytics_report_views.dart';

/// Product analytics for administrators: six reports over one period, the
/// lesson comparisons, and who may opt in. Every number comes from a protected, aggregated server RPC; there is no feed of
/// what a person did.
class ProductAnalyticsOverviewScreen extends StatefulWidget {
  final ProductAnalyticsOverviewService? service;
  final LessonComparisonService? comparisons;
  final AnalyticsEligibilityService? eligibility;

  const ProductAnalyticsOverviewScreen({
    super.key,
    this.service,
    this.comparisons,
    this.eligibility,
  });

  @override
  State<ProductAnalyticsOverviewScreen> createState() =>
      _ProductAnalyticsOverviewScreenState();
}

class _ProductAnalyticsOverviewScreenState
    extends State<ProductAnalyticsOverviewScreen> {
  late final ProductAnalyticsOverviewService _service;
  late final LessonComparisonService _comparisons;
  late final AnalyticsEligibilityService _eligibility;
  bool _checkingAccess = true;
  bool _isAdmin = false;
  int _days = 7;

  /// Counts refreshes, so every report loads again.
  int _read = 0;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ProductAnalyticsOverviewService();
    _comparisons = widget.comparisons ?? LessonComparisonService();
    _eligibility = widget.eligibility ?? AnalyticsEligibilityService();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    final allowed = await _service.isAdmin();
    if (!mounted) return;
    setState(() {
      _checkingAccess = false;
      _isAdmin = allowed;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAccess || !_isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Product Analytics')),
        body: Center(
          child: _checkingAccess
              ? const CircularProgressIndicator()
              : const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Access Denied — administrative permission required.',
                    textAlign: TextAlign.center,
                  ),
                ),
        ),
      );
    }
    return DefaultTabController(
      length: 8,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Product Analytics'),
          actions: [
            IconButton(
              tooltip: 'Refresh analytics',
              onPressed: () => setState(() => _read++),
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Usage & discovery'),
              Tab(text: 'First steps'),
              Tab(text: 'Learning & content'),
              Tab(text: 'Comparisons'),
              Tab(text: 'Gaps'),
              Tab(text: 'Operations & data quality'),
              Tab(text: 'Who can opt in'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _tab(_loadOverview, (data) => _OverviewReport(data)),
            _tab(
              (days) => _service.fetchUsage(days: days),
              UsageReportView.new,
            ),
            _tab(
              (days) => _service.fetchFirstSteps(days: days),
              FirstStepsReportView.new,
            ),
            _tab(
              (days) => _service.fetchLearning(days: days),
              LearningReportView.new,
            ),
            _tab(
              (_) => _comparisons.fetch(),
              (data) => LessonComparisonsView(
                data,
                service: _comparisons,
                onChanged: () => setState(() => _read++),
              ),
            ),
            _tab((days) => _service.fetchGaps(days: days), GapReportView.new),
            _tab(
              (days) => _service.fetchOperations(days: days),
              OperationsReportView.new,
            ),
            _tab(
              (_) => _eligibility.summary(),
              (data) => AnalyticsEligibilityView(
                data,
                service: _eligibility,
                onChanged: () => setState(() => _read++),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab<T>(
    Future<T> Function(int days) load,
    Widget Function(T report) show,
  ) => _ReportTab<T>(
    days: _days,
    read: _read,
    onDays: (days) => setState(() => _days = days),
    load: load,
    show: show,
  );

  Future<_OverviewData> _loadOverview(int days) async {
    final snapshot = await _service.fetch(days: days);
    ProductAnalyticsDaily? daily;
    try {
      daily = await _service.fetchDaily(days: days == 30 ? 30 : 7);
    } catch (_) {
      // Shown as unavailable. The totals stay valid.
    }
    AnalyticsAccounts? accounts;
    try {
      accounts = (await _service.fetchOperations(days: days)).accounts;
    } catch (_) {
      // Shown as unavailable. The totals stay valid.
    }
    return (snapshot: snapshot, daily: daily, accounts: accounts);
  }
}

/// One report: the period, then the figures, a wait or a failure. A report that
/// failed or is being read again shows no old figures.
class _ReportTab<T> extends StatefulWidget {
  const _ReportTab({
    super.key,
    required this.days,
    required this.read,
    required this.onDays,
    required this.load,
    required this.show,
  });

  final int days;
  final int read;
  final ValueChanged<int> onDays;
  final Future<T> Function(int days) load;
  final Widget Function(T report) show;

  @override
  State<_ReportTab<T>> createState() => _ReportTabState<T>();
}

class _ReportTabState<T> extends State<_ReportTab<T>>
    with AutomaticKeepAliveClientMixin {
  late Future<T> _report;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _report = widget.load(widget.days);
  }

  @override
  void didUpdateWidget(_ReportTab<T> old) {
    super.didUpdateWidget(old);
    if (old.days != widget.days || old.read != widget.read) {
      _report = widget.load(widget.days);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('1 day')),
              ButtonSegment(value: 7, label: Text('7 days')),
              ButtonSegment(value: 30, label: Text('30 days')),
            ],
            selected: {widget.days},
            onSelectionChanged: (selection) => widget.onDays(selection.first),
          ),
        ),
        const SizedBox(height: 16),
        FutureBuilder<T>(
          future: _report,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Analytics unavailable. Server deployment, '
                        'authorization or connectivity may need '
                        'attention. No counts are being assumed.',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() {
                      _report = widget.load(widget.days);
                    }),
                    child: const Text('Retry'),
                  ),
                ],
              );
            }
            return widget.show(snapshot.data as T);
          },
        ),
      ],
    );
  }
}

typedef _OverviewData = ({
  ProductAnalyticsOverview snapshot,
  ProductAnalyticsDaily? daily,
  AnalyticsAccounts? accounts,
});

class _OverviewReport extends StatelessWidget {
  const _OverviewReport(this.data);

  final _OverviewData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snapshot = data.snapshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Only explicitly opted-in, eligible accounts are '
          'included. Activity outside that cohort is not '
          'measured. No assessment scores or user-level '
          'events are included.',
        ),
        const SizedBox(height: 8),
        Text(
          'Read from the server at ${analyticsTime(snapshot.asOf)}.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        if (snapshot.status == 'not_measured')
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Not measured — no consented product events '
                'are present for this time window. '
                'This is not zero platform usage.',
              ),
            ),
          )
        else if (snapshot.status == 'small_cohort_suppressed')
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Small cohort suppressed — fewer than five '
                'eligible users. Counts are hidden.',
              ),
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Metric('Opt-in active users', snapshot.activeUsers),
              _Metric('Events', snapshot.eventCount),
              _Metric('Session starts', snapshot.sessionStarts),
              _Metric('Resource opens', snapshot.resourceOpens),
              _Metric('External clicks', snapshot.externalClicks),
            ],
          ),
        const SizedBox(height: 16),
        if (data.accounts case final accounts?)
          AnalyticsAccountsSection(accounts)
        else
          const AnalyticsSection(
            title: 'Accounts',
            children: [Text('Unavailable. No counts are being assumed.')],
          ),
        const AnalyticsSection(
          title: 'Payments',
          children: [Text('Not available. Nothing is sold in the app.')],
        ),
        const SizedBox(height: 12),
        _DailySection(daily: data.daily),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.count);

  final String label;

  /// Null when the server withheld it.
  final int? count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 190,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.bodySmall),
              const SizedBox(height: 8),
              count == null
                  ? const Text('Withheld (fewer than 5 people)')
                  : Text('$count', style: text.headlineSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// ANA-107 daily rollup: one row per UTC day, newest first. Days inside the
/// 8-day late-arrival window are provisional and may still change.
class _DailySection extends StatelessWidget {
  final ProductAnalyticsDaily? daily;

  const _DailySection({required this.daily});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final series = daily;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Daily (UTC)', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (series == null)
          const Text('Daily series unavailable. No counts are being assumed.')
        else ...[
          Text(
            'Final through ${_date(series.finalThrough)}; later days are '
            'provisional (events can arrive up to 7 days late).',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final day in series.days.reversed)
            ListTile(
              key: ValueKey('analytics-day-${_date(day.day)}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_date(day.day)}${day.isFinal ? '' : '  (provisional)'}',
              ),
              subtitle: Text(_summary(day)),
            ),
        ],
      ],
    );
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _summary(ProductAnalyticsDay day) {
    switch (day.status) {
      case 'not_measured':
        return 'Not measured';
      case 'small_cohort_suppressed':
        return 'Fewer than 5 users; withheld';
    }
    final parts = <String>[
      if (day.activeUsers != null) '${day.activeUsers} active',
      if (day.sessions != null) '${day.sessions} sessions',
      if (day.events != null) '${day.events} events',
      if (day.lateEvents != null && day.lateEvents! > 0)
        '${day.lateEvents} late',
      if (day.clockAheadEvents != null && day.clockAheadEvents! > 0)
        '${day.clockAheadEvents} clock ahead',
      if (day.learnersStudying != null) '${day.learnersStudying} studying',
      if (day.lessonDaysCompleted != null)
        '${day.lessonDaysCompleted} lesson-days done',
      if (day.activeStudyMinutes != null) '${day.activeStudyMinutes} min',
    ];
    return parts.join(' · ');
  }
}
