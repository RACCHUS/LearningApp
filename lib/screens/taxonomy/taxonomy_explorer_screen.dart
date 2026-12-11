import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/job_page_words.dart';
import 'package:learning_pwa/models/taxonomy/taxonomy.dart';
import '../../providers/goal_finder/goal_finder_provider.dart';
import '../../providers/taxonomy_provider.dart';
import '../../providers/verified_destinations_provider.dart';
import '../../widgets/analytics/official_link.dart';
import '../../widgets/pathways/pay_and_demand_card.dart';
import '../../widgets/targets/create_target_dialog.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/taxonomy/cip_detail_sheet.dart';
import '../../widgets/taxonomy/field_hierarchy_tile.dart';
import '../../widgets/taxonomy/pathway_preparation_sheet.dart';
import '../../widgets/error_retry_view.dart';

/// Primary Interactive Taxonomy & Career Pathway Explorer
/// Allows learners to browse and discover:
/// 1. BLS SOC & O*NET Labor Market Occupations & Job Zones
/// 2. NCES CIP 2020 Instructional Programs & Disciplines
/// 3. Catalog Clusters & Internal Canonical Fields
/// 4. Reviewed issuer-name and official-URL destinations (not full courses)
class TaxonomyExplorerScreen extends ConsumerStatefulWidget {
  final int initialTab;
  final String? initialQuery;

  const TaxonomyExplorerScreen({
    super.key,
    this.initialTab = 0,
    this.initialQuery,
  });

  @override
  ConsumerState<TaxonomyExplorerScreen> createState() =>
      _TaxonomyExplorerScreenState();
}

class _TaxonomyExplorerScreenState
    extends ConsumerState<TaxonomyExplorerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _searchController;
  String _searchQuery = '';
  int? _selectedJobZone;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 3),
    );
    _searchController = TextEditingController(text: widget.initialQuery ?? '');
    _searchQuery = widget.initialQuery ?? '';
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSearching = _searchQuery.trim().isNotEmpty;
    // Friendlier job list (FIO-7, learning.goal_finder): plain words in
    // place of SOC, CIP and "Job Zone"; codes in a small details line.
    final plain = ref.watch(goalFinderEnabledProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pathways & Taxonomy'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Column(
            children: [
              // Search Field
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.space4,
                  vertical: 4,
                ),
                child: TextField(
                  key: const Key('taxonomy-search-field'),
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: 'Search credentials, exams, careers, subjects...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(DesignTokens.radiusMd),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),

              // Tab Bar (hidden when actively searching)
              if (!isSearching)
                TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(
                      icon: const Icon(Icons.work_outline, size: 18),
                      text: plain ? JobPageWords.jobsTab : 'Careers & SOC',
                    ),
                    Tab(
                      icon: const Icon(Icons.school_outlined, size: 18),
                      text: plain ? JobPageWords.fieldsTab : 'CIP Programs',
                    ),
                    const Tab(
                      icon: Icon(Icons.category_outlined, size: 18),
                      text: 'Disciplines',
                    ),
                    const Tab(
                      icon: Icon(Icons.verified_outlined, size: 18),
                      text: 'Credentials & exams',
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DesignTokens.space4,
                    vertical: 8,
                  ),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Search Results for "$_searchQuery"',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      body: isSearching
          ? _buildSearchResults(theme, plain: plain)
          : TabBarView(
              controller: _tabController,
              children: [
                _buildOccupationsTab(theme, plain: plain),
                _buildCipTab(theme, plain: plain),
                _buildClustersTab(theme),
                _buildVerifiedDestinationsTab(theme),
              ],
            ),
    );
  }

  // --------------------------------------------------------------------------
  // Tab 1: Occupations & Labor Taxonomy (BLS SOC + O*NET)
  // --------------------------------------------------------------------------

  Widget _buildOccupationsTab(ThemeData theme, {required bool plain}) {
    final occupationsAsync = ref.watch(occupationNodesProvider(null));

    return Column(
      children: [
        // Job Zone Filters
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.space4,
            vertical: 8,
          ),
          child: Row(
            children: [
              FilterChip(
                label: Text(plain ? JobPageWords.anyPreparation : 'All Zones'),
                selected: _selectedJobZone == null,
                onSelected: (val) {
                  if (val) setState(() => _selectedJobZone = null);
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(plain ? JobPageWords.filter(2) : 'Zone 1–2 (Entry/Cert)'),
                selected: _selectedJobZone == 2,
                onSelected: (val) {
                  setState(() => _selectedJobZone = val ? 2 : null);
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(plain ? JobPageWords.filter(3) : 'Zone 3 (Voc/Assoc)'),
                selected: _selectedJobZone == 3,
                onSelected: (val) {
                  setState(() => _selectedJobZone = val ? 3 : null);
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(plain ? JobPageWords.filter(4) : 'Zone 4 (B.S./B.A.)'),
                selected: _selectedJobZone == 4,
                onSelected: (val) {
                  setState(() => _selectedJobZone = val ? 4 : null);
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(plain ? JobPageWords.filter(5) : 'Zone 5 (Grad/Doc)'),
                selected: _selectedJobZone == 5,
                onSelected: (val) {
                  setState(() => _selectedJobZone = val ? 5 : null);
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // List
        Expanded(
          child: occupationsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => ErrorRetryView(
              message: "Couldn't load careers.",
              onRetry: () => ref.invalidate(occupationNodesProvider(null)),
            ),
            data: (allOccupations) {
              var list = allOccupations;
              if (_selectedJobZone != null) {
                if (_selectedJobZone == 2) {
                  // Plain words (FIO-7): a job whose preparation isn't
                  // known is not "a year or less".
                  list = list
                      .where((o) => plain
                          ? (o.jobZone != null && o.jobZone! <= 2)
                          : (o.jobZone ?? 0) <= 2)
                      .toList();
                } else {
                  list = list.where((o) => o.jobZone == _selectedJobZone).toList();
                }
              }

              if (list.isEmpty) {
                return Center(
                  child: Text(
                    plain
                        ? JobPageWords.noJobsMatch
                        : 'No occupations match filter.',
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(DesignTokens.space4),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final occ = list[index];
                  return plain
                      ? _buildPlainOccupationCard(theme, occ)
                      : _buildOccupationCard(theme, occ);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  /// A job in plain words (FIO-7): title, what you'd do, how long it
  /// usually takes to get into, then the codes in a small details line.
  Widget _buildPlainOccupationCard(ThemeData theme, OccupationNode occ) {
    final zone = occ.jobZone;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card(
      key: Key('taxonomy-job-${occ.code}'),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/taxonomy/occupation/${occ.code}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                occ.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              if (zone != null && zone >= 1 && zone <= 5) ...[
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.schedule,
                        size: 16, color: theme.colorScheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        JobPageWords.takes(zone),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (occ.description != null) ...[
                const SizedBox(height: 4),
                Text(
                  occ.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
              // Typical pay and openings (GJ-4, content.pay_and_demand).
              PayAndDemandLines(occupationCode: occ.code),
              const SizedBox(height: 6),
              Text(
                JobPageWords.jobDetails(occ.code, zone),
                style: theme.textTheme.labelSmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOccupationCard(ThemeData theme, OccupationNode occ) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          context.push('/taxonomy/occupation/${occ.code}');
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      occ.code,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  if (occ.isOnetExtension) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'O*NET',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (occ.jobZone != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Zone ${occ.jobZone}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                occ.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              if (occ.description != null) ...[
                const SizedBox(height: 4),
                Text(
                  occ.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              PayAndDemandLines(occupationCode: occ.code),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Tab 2: CIP Educational Programs (NCES CIP 2020)
  // --------------------------------------------------------------------------

  Widget _buildCipTab(ThemeData theme, {required bool plain}) {
    final cipNodesAsync = ref.watch(externalClassificationNodesProvider(null));

    return cipNodesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => ErrorRetryView(
        message: "Couldn't load programs.",
        onRetry: () =>
            ref.invalidate(externalClassificationNodesProvider(null)),
      ),
      data: (nodes) {
        if (nodes.isEmpty) {
          return Center(
            child: Text(
              plain ? JobPageWords.noFieldsListed : 'No CIP programs available.',
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(DesignTokens.space4),
          itemCount: nodes.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final cip = nodes[index];
            final isSeries = cip.levelCode == 'series';
            final isProgram = cip.levelCode == 'program';

            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isSeries
                      ? theme.colorScheme.primary.withValues(alpha: 0.3)
                      : theme.dividerColor.withValues(alpha: 0.5),
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: plain
                    ? Icon(
                        isSeries
                            ? Icons.folder_outlined
                            : Icons.school_outlined,
                        color: isSeries
                            ? theme.colorScheme.primary
                            : theme.colorScheme.secondary,
                      )
                    : Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isSeries
                        ? theme.colorScheme.primary.withValues(alpha: 0.12)
                        : theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    cip.code,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: isSeries
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                title: Text(
                  cip.title,
                  style: TextStyle(
                    fontWeight: isSeries ? FontWeight.bold : FontWeight.w600,
                    fontSize: isSeries ? 15 : 14,
                  ),
                ),
                subtitle: plain
                    ? _plainSubtitle(
                        theme,
                        cip.definition,
                        JobPageWords.fieldDetails(cip.code),
                      )
                    : cip.definition != null
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(
                          cip.definition!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : null,
                trailing: Icon(
                  isProgram ? Icons.chevron_right : Icons.unfold_more,
                  size: 20,
                ),
                onTap: () {
                  CipDetailSheet.show(context, cipNode: cip);
                },
              ),
            );
          },
        );
      },
    );
  }

  // --------------------------------------------------------------------------
  // Tab 3: Catalog Clusters & Disciplines
  // --------------------------------------------------------------------------

  Widget _buildClustersTab(ThemeData theme) {
    final clustersAsync = ref.watch(catalogClustersProvider);

    return clustersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => ErrorRetryView(
        message: "Couldn't load disciplines.",
        onRetry: () => ref.invalidate(catalogClustersProvider),
      ),
      data: (clusters) {
        return ListView.separated(
          padding: const EdgeInsets.all(DesignTokens.space4),
          itemCount: clusters.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final cluster = clusters[index];
            return _buildClusterCard(theme, cluster);
          },
        );
      },
    );
  }

  Widget _buildClusterCard(ThemeData theme, CatalogCluster cluster) {
    final fieldsAsync = ref.watch(canonicalFieldsProvider(cluster.slug));

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              cluster.emoji ?? '🎯',
              style: const TextStyle(fontSize: 20),
            ),
          ),
        ),
        title: Text(
          cluster.title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        subtitle: Text(
          'Catalog category ${cluster.sortOrder}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        children: [
          fieldsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: ErrorRetryView(
                compact: true,
                message: "Couldn't load fields.",
                onRetry: () =>
                    ref.invalidate(canonicalFieldsProvider(cluster.slug)),
              ),
            ),
            data: (fields) {
              if (fields.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('No related fields yet.'),
                );
              }

              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(),
                    const SizedBox(height: 8),
                    Text(
                      'Fields and learning areas',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...fields.map((f) => FieldHierarchyTile(field: f)),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Tab 4: Official issuer-linked credentials and exams
  // --------------------------------------------------------------------------

  Widget _buildVerifiedDestinationsTab(ThemeData theme) {
    final destinationsAsync = ref.watch(verifiedDestinationsProvider);
    return destinationsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => ErrorRetryView(
        message: "Couldn't load reviewed destinations.",
        onRetry: () => ref.invalidate(verifiedDestinationsProvider),
      ),
      data: (destinations) => ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          const Text(
            'Issuer-reviewed credentials and exams',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'These listings verify the issuing organization and its official '
            'website only. Complete license requirements, fees and popularity '
            'have not been verified. Some licenses show selected sourced steps, ' 
            'not a full eligibility decision or Learning App course.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (destinations.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No issuer-reviewed destinations published yet.'),
            ),
          for (final destination in destinations)
            _buildVerifiedDestinationCard(theme, destination),
        ],
      ),
    );
  }

  Widget _buildVerifiedDestinationCard(
      ThemeData theme, VerifiedDestination destination) {
    return Card(
      key: ValueKey('verified-${destination.sourceNamespace}-${destination.sourceKey}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OfficialLinkShown(
            kind: OfficialLinkKind.issuer,
            catalogId: destination.catalogId,
            child: ListTile(
        leading: const Icon(Icons.verified_outlined),
        title: Text(destination.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${destination.issuerName} · ${destination.displayType} · ${destination.jurisdiction}'),
            const SizedBox(height: 4),
            const Text(
              'Issuer link checked · No full eligibility review · Not popularity-ranked',
              style: TextStyle(fontSize: 11),
            ),
            Text(destination.officialUrl.toString(),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall),
          ],
        ),
        isThreeLine: true,
        onTap: () => openOfficialLink(
          context,
          destination.officialUrl,
          kind: OfficialLinkKind.issuer,
          catalogId: destination.catalogId,
          copiedMessage: 'Could not open the issuer site; URL copied instead',
        ),
        trailing: IconButton(
          tooltip: 'Copy official issuer link',
          icon: const Icon(Icons.copy_outlined),
          onPressed: () async {
            await Clipboard.setData(
                ClipboardData(text: destination.officialUrl.toString()));
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Official issuer URL copied')),
            );
          },
        ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  key: Key('destination-prep-${destination.sourceKey}'),
                  onPressed: () => _showPreparationLinks(destination),
                  icon: const Icon(Icons.menu_book_outlined, size: 17),
                  label: const Text('Issuer study links'),
                ),
                if (destination.destinationType == 'professional_license')
                  OutlinedButton.icon(
                    key: Key('destination-pathway-${destination.sourceKey}'),
                    onPressed: () => _showReviewedLicensePathway(destination),
                    icon: const Icon(Icons.account_tree_outlined, size: 17),
                    label: const Text('Regulator steps'),
                  ),
                if (destination.supportedPrivateGoalType != null)
                  FilledButton.tonalIcon(
                    key: Key('destination-goal-${destination.sourceKey}'),
                    onPressed: () => CreateTargetDialog.show(context,
                        initialDestination: destination),
                    icon: const Icon(Icons.flag_outlined, size: 17),
                    label: const Text('Create private goal'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  Future<void> _showReviewedLicensePathway(
      VerifiedDestination destination) async {
    await PathwayPreparationSheet.show(context, destination: destination);
  }

  Future<void> _showPreparationLinks(VerifiedDestination destination) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.65,
          child: Consumer(builder: (context, ref, _) {
            final resources = ref.watch(officialPreparationLinksProvider((
              namespace: destination.sourceNamespace,
              key: destination.sourceKey,
            )));
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Official resources: ${destination.title}',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'External issuer resources only. Availability and pricing '
                    'may change; these are not Learning App courses or '
                    'verified exam eligibility requirements.',
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(child: resources.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator()),
                  error: (_, _) => const ErrorRetryView(
                    message: "Couldn't load issuer resources."),
                  data: (links) => links.isEmpty
                      ? const Center(child: Text(
                          'No reviewed preparation links yet.'))
                      : ListView.builder(
                          itemCount: links.length,
                          itemBuilder: (context, index) {
                            final link = links[index];
                            return OfficialLinkShown(
                              kind: OfficialLinkKind.preparation,
                              catalogId: destination.catalogId,
                              child: ListTile(
                                title: Text(link.title),
                                subtitle: Text(
                                  '${link.publisher} · ${link.resourceTypeLabel}'),
                                trailing: const Icon(Icons.open_in_new),
                                onTap: () => openOfficialLink(
                                  context,
                                  link.resourceUrl,
                                  kind: OfficialLinkKind.preparation,
                                  catalogId: destination.catalogId,
                                  copiedMessage:
                                      'Issuer link could not open; URL copied',
                                ),
                              ),
                            );
                          },
                        ),
                )),
              ],
            );
          }),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Unified Search Results View
  // --------------------------------------------------------------------------

  /// A definition (two lines at most) over a small codes line (FIO-7).
  Widget _plainSubtitle(ThemeData theme, String? text, String details) {
    return Padding(
      padding: const EdgeInsets.only(top: 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (text != null)
            Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          Text(
            details,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(ThemeData theme, {required bool plain}) {
    final searchAsync = ref.watch(taxonomySearchProvider(_searchQuery));
    final reviewed = ref.watch(verifiedDestinationsProvider).asData?.value ?? [];
    final matched = reviewed.where((d) => d.matches(_searchQuery)).take(12).toList();

    return Column(
      children: [
        if (matched.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('Issuer-reviewed credentials and exams',
                    style: theme.textTheme.titleSmall),
                ),
                for (final destination in matched)
                  _buildVerifiedDestinationCard(theme, destination),
              ],
            ),
          ),
        Expanded(child: searchAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => ErrorRetryView(
        message: "Search isn't working right now.",
        onRetry: () => ref.invalidate(taxonomySearchProvider(_searchQuery)),
      ),
      data: (results) {
        if (results.isEmpty && matched.isNotEmpty) {
          return const SizedBox.shrink();
        }
        if (results.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.search_off, size: 48, color: Colors.grey),
                const SizedBox(height: 12),
                Text('No matches found for "$_searchQuery".'),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(DesignTokens.space4),
          itemCount: results.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = results[index];
            final isOcc = item.kind == TaxonomyItemKind.occupation;

            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: plain
                    ? Icon(
                        isOcc ? Icons.work_outline : Icons.school_outlined,
                        color: isOcc
                            ? theme.colorScheme.primary
                            : theme.colorScheme.secondary,
                      )
                    : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isOcc
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.code,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: isOcc
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: plain
                    ? _plainSubtitle(
                        theme,
                        item.description,
                        isOcc
                            ? JobPageWords.jobDetails(item.code, null)
                            : item.kind == TaxonomyItemKind.cipProgram
                            ? JobPageWords.fieldDetails(item.code)
                            : item.code,
                      )
                    : item.description != null
                    ? Text(
                        item.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      )
                    : null,
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () {
                  if (isOcc) {
                    context.push('/taxonomy/occupation/${item.code}');
                  } else if (item.kind == TaxonomyItemKind.cipProgram) {
                    final cipNode = ExternalClassificationNode(
                      id: item.id,
                      sourceReleaseId: 'rel-cip-2020',
                      system: item.system ?? 'cip',
                      version: '2020',
                      code: item.code,
                      levelCode: item.level ?? 'program',
                      title: item.title,
                      definition: item.description,
                    );
                    CipDetailSheet.show(context, cipNode: cipNode);
                  }
                },
              ),
            );
          },
        );
      },
    )),
      ],
    );
  }
}
