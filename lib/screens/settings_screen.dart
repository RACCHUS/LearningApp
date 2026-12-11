import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/widgets/people/child_profile_note.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/models/daily_plan.dart';
import 'package:learning_pwa/models/settings_model.dart';
import 'package:learning_pwa/providers/daily_plan_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/widgets/goal_finder/ask_us_to_add_this.dart';
import 'package:learning_pwa/widgets/content/freshness_report_back.dart';
import 'package:learning_pwa/providers/theme_provider.dart';
import 'package:learning_pwa/screens/settings/audio_settings_screen.dart';
import 'package:learning_pwa/widgets/error_retry_view.dart';
import 'package:learning_pwa/widgets/settings/theme_mode_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:learning_pwa/providers/daily_goal_provider.dart';
import 'package:learning_pwa/utils/constants.dart';
import 'package:learning_pwa/utils/pwa_install_utils.dart';
import 'package:learning_pwa/providers/scratchpad_provider.dart';
import 'package:learning_pwa/providers/account_deletion_provider.dart';
import 'package:learning_pwa/providers/outside_assistant_provider.dart';
import 'package:learning_pwa/widgets/support/support_link_tile.dart';
import 'package:learning_pwa/widgets/resume/resume_device_actions.dart';
import 'package:learning_pwa/config/brand_config.dart';
import 'package:learning_pwa/providers/auth_provider.dart';

const String _dailyGoalKey = 'dailyGoalMinutes';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late SettingsModel _settings;
  bool _loading = true;
  Object? _loadError;
  int _dailyGoalMinutes = StudyConstants.defaultStudyGoalMinutes;
  bool _dailyGoalSet = false;
  bool _canInstallPwa = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('settings');
      if (!mounted) return;
      setState(() {
        _settings = raw != null
            ? SettingsModel.fromRawJson(raw)
            : SettingsModel.defaultSettings();
        final storedGoal = prefs.getInt(_dailyGoalKey);
        _dailyGoalMinutes = storedGoal ?? StudyConstants.defaultStudyGoalMinutes;
        _dailyGoalSet = storedGoal != null;
        _loading = false;
      });
      await _refreshPwaInstallState();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  Future<void> _refreshPwaInstallState() async {
    if (!kIsWeb) return;
    final canInstall = await canInstallPwa();
    if (!mounted) return;
    setState(() {
      _canInstallPwa = canInstall;
    });
  }

  Future<void> _installPwaNow() async {
    if (!kIsWeb) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Install is only available on web/PWA.')),
      );
      return;
    }

    final accepted = await promptPwaInstall();
    if (!mounted) return;

    await _refreshPwaInstallState();
    if (!mounted || !context.mounted) return;

    if (accepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Install prompt accepted.')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Install prompt was not available/accepted. You can also use your browser menu (Install app).',
          ),
        ),
      );
    }
  }

  Future<void> _dismissPwaPrompt() async {
    await dismissPwaInstallPrompt();
    await _refreshPwaInstallState();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Install prompt hidden for now.')),
    );
  }

  Future<void> _enablePwaPromptAgain() async {
    await resetPwaInstallPromptPreference();
    await _refreshPwaInstallState();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Install prompt can be shown again when available.')),
    );
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('settings', _settings.toRawJson());
  }

  void _setThemeMode(ThemeMode mode) {
    setState(() {
      _settings.darkMode = mode == ThemeMode.dark;
    });
    ref.read(themeModeProvider.notifier).setTheme(mode);
    _saveSettings();
  }

  Future<void> _setDailyGoalMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_dailyGoalKey, minutes);
    if (!mounted) return;
    setState(() {
      _dailyGoalMinutes = minutes;
      _dailyGoalSet = true;
    });
    ref.invalidate(dailyGoalMinutesProvider);
    ref.invalidate(dailyGoalProgressProvider);
  }

  Future<void> _setDailyGoalLater() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dailyGoalKey);
    if (!mounted) return;
    setState(() {
      _dailyGoalMinutes = StudyConstants.defaultStudyGoalMinutes;
      _dailyGoalSet = false;
    });
    ref.invalidate(dailyGoalMinutesProvider);
    ref.invalidate(dailyGoalProgressProvider);
  }

  Future<void> _showCustomGoalDialog() async {
    final controller = TextEditingController(
      text: _dailyGoalMinutes.toString(),
    );

    final customGoal = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Custom Daily Goal'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Minutes per day',
            hintText: '1-720',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < 1 || value > 720) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Enter a valid goal between 1 and 720 minutes.',
                    ),
                  ),
                );
                return;
              }
              Navigator.of(context).pop(value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (customGoal != null) {
      await _setDailyGoalMinutes(customGoal);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isChild = ref.watch(isChildProfileProvider);
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ErrorRetryView(
          message: 'Couldn\'t load your settings.',
          error: _loadError,
          showDetails: kDebugMode,
          onRetry: _loadSettings,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // A child's profile: who it is and the way back to a parent.
            const ChildProfileNote(),
            // Reminders are scheduled on the server and delivered by web
            // push; the old local notification times never fired. Never for
            // a child's profile (plan CP-1 §3).
            if (!isChild) ...[
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Study reminders'),
                subtitle: const Text('Optional notifications at times you choose'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () => context.push('/settings/reminders'),
              ),
              const Divider(height: 32),
            ],

            // Audio Settings Navigation
            ListTile(
              leading: const Icon(Icons.volume_up),
              title: const Text('Audio Settings'),
              subtitle: const Text('Voice and speech preferences'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const AudioSettingsScreen(),
                  ),
                );
              },
            ),

            // Reset Center Navigation
            ListTile(
              leading: const Icon(Icons.restart_alt, color: Colors.orange),
              title: const Text('Reset Center'),
              subtitle: const Text('Reset progress and manage reverts'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => context.push('/settings/reset'),
            ),

            if (!isChild)
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Optional Product Analytics Privacy'),
              subtitle: const Text(
                'Off by default; review consent, export and erasure'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => context.push('/settings/privacy/analytics'),
            ),

            ListTile(
              leading: const Icon(Icons.emoji_events_outlined),
              title: const Text('Motivation'),
              subtitle: const Text('XP, levels, streaks and celebrations'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => context.push('/settings/motivation'),
            ),

            // FR-6: what happened to facts this learner said looked out of date.
            if (ref.watch(contentFreshnessReportsEnabledProvider))
              ListTile(
                key: const Key('settings-content-reports'),
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Things you reported'),
                subtitle: const Text('What happened to facts you said looked out of date'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () => context.push(freshnessReportsRoute),
              ),

            // FIO-6: what happened to things a signed-in learner asked us to add.
            if (ref.watch(goalFinderRequestsEnabledProvider) &&
                ref.watch(goalRequestHearsBackProvider))
              ListTile(
                key: const Key('settings-asked-for'),
                leading: const Icon(Icons.add_comment_outlined),
                title: const Text('Things you asked for'),
                subtitle: const Text('What happened to things you asked us to add'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () => context.push(goalRequestsRoute),
              ),

            ListTile(
              leading: const Icon(Icons.shield_outlined, color: Colors.blue),
              title: const Text('Trust & Safety Console'),
              subtitle: const Text('Review reports and moderation queue (ECO-00B)'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => context.push('/moderation'),
            ),

            ListTile(
              leading: const Icon(Icons.insights, color: Colors.teal),
              title: const Text('Cost & Observability'),
              subtitle: const Text('System health, AI token quotas & provider spend (ECO-00C)'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => context.push('/observability'),
            ),

            const Divider(height: 32),

            ListTile(
              title: const Text('Daily Study Goal'),
              subtitle: Text(
                _dailyGoalSet
                    ? '$_dailyGoalMinutes minutes per day'
                    : 'Set later (currently using default ${StudyConstants.defaultStudyGoalMinutes} minutes)',
              ),
              trailing: TextButton(
                onPressed: _showCustomGoalDialog,
                child: const Text('Custom'),
              ),
            ),
            Slider(
              value: _dailyGoalMinutes.clamp(5, 180).toDouble(),
              min: 5,
              max: 180,
              divisions: 35,
              label: '$_dailyGoalMinutes min',
              onChanged: (value) {
                setState(() {
                  _dailyGoalMinutes = value.round();
                  _dailyGoalSet = true;
                });
              },
              onChangeEnd: (value) async {
                await _setDailyGoalMinutes(value.round());
              },
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _setDailyGoalLater,
                icon: const Icon(Icons.schedule),
                label: const Text('Set later / use default'),
              ),
            ),

            const Divider(height: 32),

            ListTile(
              title: const Text('Review Emphasis'),
              subtitle: Text(
                _settings.reviewEmphasis == ReviewEmphasis.balanced
                    ? 'Balanced: Spaces reviews and new lessons together'
                    : _settings.reviewEmphasis == ReviewEmphasis.prioritiseReviews
                        ? 'Prioritise Reviews: Clears due reviews before new lessons'
                        : 'Prioritise New Material: Focuses on forward lesson progress',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: SegmentedButton<ReviewEmphasis>(
                segments: const [
                  ButtonSegment(
                    value: ReviewEmphasis.balanced,
                    label: Text('Balanced'),
                    icon: Icon(Icons.balance),
                  ),
                  ButtonSegment(
                    value: ReviewEmphasis.prioritiseReviews,
                    label: Text('Reviews'),
                    icon: Icon(Icons.replay),
                  ),
                  ButtonSegment(
                    value: ReviewEmphasis.prioritiseNew,
                    label: Text('New Lessons'),
                    icon: Icon(Icons.arrow_forward),
                  ),
                ],
                selected: {_settings.reviewEmphasis},
                onSelectionChanged: (newSelection) async {
                  final val = newSelection.first;
                  setState(() {
                    _settings.reviewEmphasis = val;
                  });
                  await ref.read(reviewEmphasisProvider.notifier).setEmphasis(val);
                  await _saveSettings();
                },
              ),
            ),

            const Divider(height: 32),

            ListTile(
              leading: const Icon(Icons.download_for_offline),
              title: const Text('Install App (PWA)'),
              subtitle: Text(
                kIsWeb
                    ? (_canInstallPwa
                        ? 'Install is available for this browser/device.'
                        : 'Install prompt is currently unavailable or dismissed.')
                    : 'Install is only available on web/PWA.',
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: kIsWeb ? _installPwaNow : null,
                  icon: const Icon(Icons.download),
                  label: const Text('Install Now'),
                ),
                OutlinedButton.icon(
                  onPressed: kIsWeb ? _dismissPwaPrompt : null,
                  icon: const Icon(Icons.visibility_off),
                  label: const Text('Hide Prompt'),
                ),
                TextButton.icon(
                  onPressed: kIsWeb ? _enablePwaPromptAgain : null,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Enable Prompt Again'),
                ),
              ],
            ),

            const Divider(height: 32),

            ThemeModeSelector(
              value: ref.watch(themeModeProvider),
              onChanged: _setThemeMode,
            ),

            const Divider(height: 32),

            // Study Batch Size
            ListTile(
              title: const Text('Cards per Study Session'),
              subtitle: Text(
                _settings.studyBatchSize == 0
                    ? 'Unlimited'
                    : '${_settings.studyBatchSize} cards',
              ),
              trailing: SizedBox(
                width: 200,
                child: Slider(
                  value: _settings.studyBatchSize.toDouble(),
                  min: 0,
                  max: 50,
                  divisions: 10,
                  label: _settings.studyBatchSize == 0
                      ? 'Unlimited'
                      : '${_settings.studyBatchSize}',
                  onChanged: (value) {
                    setState(() {
                      _settings.studyBatchSize = value.toInt();
                    });
                    _saveSettings();
                  },
                ),
              ),
            ),

            // Recall Before Reveal
            SwitchListTile(
              title: const Text('Recall Before Reveal'),
              subtitle: const Text(
                'Prompt active memory retrieval before displaying definitions and answers',
              ),
              value: _settings.recallBeforeReveal,
              onChanged: (value) {
                setState(() {
                  _settings.recallBeforeReveal = value;
                });
                _saveSettings();
              },
            ),

            // Opt-in scratchpad under questions (learning.scratchpad).
            if (ref.watch(scratchpadFeatureEnabledProvider))
              SwitchListTile(
                key: const Key('settings-scratchpad'),
                title: const Text('Scratchpad under questions'),
                subtitle: const Text(
                  'Adds a collapsed drawing area below each question for '
                  'working things out. Nothing is saved.',
                ),
                value: ref.watch(scratchpadPreferenceProvider),
                onChanged: (value) =>
                    ref.read(scratchpadPreferenceProvider.notifier).set(value),
              ),

            // Registered accounts only, while outside assistants can be
            // connected (MKT-205).
            if (ref.watch(outsideAssistantsEnabledProvider) == true)
              if (ref.watch(authProvider) case AuthSuccess(
                :final user,
              ) when !user.isAnonymous) ...[
                const Divider(height: 32),
                ListTile(
                  key: const Key('settings-connected-assistants'),
                  leading: const Icon(Icons.link_outlined),
                  title: const Text('Connected assistants'),
                  subtitle: const Text(
                    'Outside AI assistants that can read a summary of your '
                    'study',
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: () => context.push('/settings/connected-assistants'),
                ),
              ],

            // Only someone with an account, guests included
            // (account.self_service_deletion).
            // A parent deletes a child's profile from their own account.
            if (ref.watch(accountDeletionEnabledProvider) &&
                !isChild &&
                ref.watch(authProvider) is AuthSuccess) ...[
              const Divider(height: 32),
              ListTile(
                key: const Key('settings-delete-account'),
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Delete my account'),
                subtitle: const Text(
                  'See what is deleted and what is kept first',
                ),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () => context.push('/settings/delete-account'),
              ),
            ],

            // A résumé saved in this browser can always be deleted here,
            // even with learning.resume_builder off (NS-3).
            const ResumeSettingsTile(),

            // Nothing unless support.donations is on and a payment page is
            // set (MKT-103).
            const SupportLinkTile(),

            // The licences of the open-source code in the app, from the
            // build's NOTICES (Flutter, the pdf package, fonts and others).
            const Divider(height: 32),
            ListTile(
              key: const Key('settings-licences'),
              leading: const Icon(Icons.gavel_outlined),
              title: const Text('Open-source licences'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => showLicensePage(
                context: context,
                applicationName: BrandConfig.appName,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
