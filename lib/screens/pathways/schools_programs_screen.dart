import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/pathways/pathway_texts.dart';
import '../../providers/schools_programs_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/pathways/program_card.dart';

/// Library → Next steps → **Schools & programs** (next steps plan §4.2,
/// NS-5). Search College Scorecard programs by school or field and filter by
/// state and credential. Sorted by school name; nothing is ranked.
class SchoolsProgramsScreen extends ConsumerStatefulWidget {
  const SchoolsProgramsScreen({super.key});

  @override
  ConsumerState<SchoolsProgramsScreen> createState() => _SchoolsProgramsScreenState();
}

class _SchoolsProgramsScreenState extends ConsumerState<SchoolsProgramsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _text = '';
  String? _state;
  int? _credential;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _typed(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _text = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = ref.watch(schoolsProgramsEnabledProvider);
    // One letter is not searched (the server asks for 2).
    final query = ScorecardQuery(text: _text.length >= 2 ? _text : null, state: _state, credential: _credential);
    return Scaffold(
      appBar: AppBar(title: const Text(PathwayTexts.schoolsTitle)),
      body: !enabled
          ? const SizedBox.shrink(key: Key('schools-programs-off'))
          : ListView(
              key: const Key('schools-programs'),
              padding: const EdgeInsets.all(DesignTokens.space4),
              children: [
                Text(PathwayTexts.schoolsIntro, style: theme.textTheme.bodyMedium),
                const SizedBox(height: DesignTokens.space3),
                TextField(
                  key: const Key('schools-programs-search'),
                  controller: _search,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: PathwayTexts.schoolsSearch,
                    prefixIcon: Icon(Icons.search),
                    counterText: '',
                  ),
                  onChanged: _typed,
                  onSubmitted: (v) {
                    _debounce?.cancel();
                    setState(() => _text = v.trim());
                  },
                ),
                const SizedBox(height: DesignTokens.space2),
                ProgramFilters(
                  state: _state,
                  credential: _credential,
                  onChanged: (s, c) => setState(() {
                    _state = s;
                    _credential = c;
                  }),
                ),
                const SizedBox(height: DesignTokens.space3),
                if (!query.ready)
                  Text(PathwayTexts.schoolsNeedSearch, key: const Key('schools-programs-hint'))
                else
                  ProgramList(query: query),
              ],
            ),
    );
  }
}
