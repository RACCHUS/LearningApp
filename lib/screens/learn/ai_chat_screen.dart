import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/ai_chat_answer.dart';
import 'package:learning_pwa/providers/goal_finder/ai_chat_provider.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/goal_finder/ai_chat_plan_card.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';

/// Ask an AI chat about this (figure-it-out plan §9, FIO-12), at
/// `/figure-it-out/ai-chat`: the fixed prompt to copy, links to three AI
/// chats, and **Bring back what you found**, which reads the pasted
/// answer's fixed headings into a card marked "not checked". Adults only.
///
/// LearningApp calls no AI and sends nothing: the topic and answers arrive
/// in the URL fragment (never sent to a server), the learner copies the
/// words themselves, and the pasted answer is kept on this device until
/// they delete it. Behind `learning.ai_chat_handoff` and
/// `learning.goal_finder`; never on a child's profile.
class AiChatScreen extends ConsumerStatefulWidget {
  const AiChatScreen({super.key, this.topic, this.level, this.state});

  /// What to ask about; the learner can change it.
  final String? topic;

  /// The learner's own Step 3 answer and state, as shown in the interview.
  final String? level;
  final String? state;

  static const title = 'Ask an AI chat';
  static const offText = 'This is not available right now.';

  static String route({String? topic, String? level, String? state}) => Uri(
    path: '/figure-it-out/ai-chat',
    queryParameters: {
      if (topic != null && topic.trim().isNotEmpty)
        'topic': AiChatPrompt.cleanTopic(topic),
      if (level != null && level.isNotEmpty) 'level': level,
      if (state != null && state.isNotEmpty) 'state': state,
    },
  ).toString();

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  late final TextEditingController _topic;
  final _paste = TextEditingController();
  final _cardKey = GlobalKey();
  bool? _adult;
  AiChatAnswer? _answer;
  String? _pasteError;

  /// The topic the shown answer is kept under.
  String _keptTopic = '';

  @override
  void initState() {
    super.initState();
    _topic = TextEditingController(text: AiChatPrompt.cleanTopic(widget.topic));
    _load();
  }

  Future<void> _load() async {
    final store = ref.read(aiChatAnswerStoreProvider);
    final adult = await store.adultConfirmed();
    final kept = await store.get(_topic.text);
    if (!mounted) return;
    setState(() {
      _adult = adult;
      if (kept != null) {
        _paste.text = kept.text;
        _answer = AiChatAnswer.read(kept.text);
        _keptTopic = _topic.text;
      }
    });
  }

  @override
  void dispose() {
    _topic.dispose();
    _paste.dispose();
    super.dispose();
  }

  String get _prompt => AiChatPrompt.build(
    topic: _topic.text,
    level: widget.level,
    state: widget.state,
  );

  Future<void> _copy() async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = true;
    try {
      await Clipboard.setData(ClipboardData(text: _prompt));
    } catch (_) {
      ok = false;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Copied. Paste them into the AI chat.'
                : "Couldn't copy. Open \"See the words\" and copy them "
                      'yourself.',
          ),
        ),
      );
  }

  Future<void> _open(String url) async {
    try {
      await ref.read(handOffLauncherProvider)(Uri.parse(url));
    } catch (_) {}
  }

  Future<void> _read() async {
    final text = _paste.text.trim();
    if (text.isEmpty) {
      setState(() => _pasteError = "Paste the chat's answer first.");
      return;
    }
    final answer = AiChatAnswer.read(text);
    if (answer.isEmpty) {
      setState(() {
        _answer = null;
        _pasteError =
            "We couldn't find the six headings in this. Copy the words "
            'again, ask the chat to keep the headings, then paste its whole '
            'answer.';
      });
      return;
    }
    final topic = _topic.text.trim();
    setState(() {
      _pasteError = null;
      _answer = answer;
      _keptTopic = topic;
    });
    // Show the card, which is below the paste box.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _cardKey.currentContext;
      if (card != null && card.mounted) {
        Scrollable.ensureVisible(
          card,
          duration: const Duration(milliseconds: 300),
        );
      }
    });
    try {
      await ref.read(aiChatAnswerStoreProvider).keep(topic, text);
    } catch (_) {}
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(aiChatAnswerStoreProvider).delete(_keptTopic);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _answer = null;
      _paste.clear();
    });
    messenger.showSnackBar(
      const SnackBar(content: Text('Deleted from this device.')),
    );
  }

  Future<void> _confirmAdult() async {
    try {
      await ref.read(aiChatAnswerStoreProvider).confirmAdult();
    } catch (_) {}
    if (mounted) setState(() => _adult = true);
  }

  void _leave() =>
      context.canPop() ? context.pop() : context.go('/figure-it-out');

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(aiChatHandOffEnabledProvider);
    final List<Widget> body;
    if (!on) {
      body = [
        const Text(AiChatScreen.offText, key: Key('ai-chat-off')),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => context.go('/library'),
            child: const Text('Browse Library →'),
          ),
        ),
      ];
    } else if (_adult == null) {
      body = const [Center(child: CircularProgressIndicator())];
    } else if (_adult == false) {
      body = [_AdultCheck(onYes: _confirmAdult, onNo: _leave)];
    } else {
      body = _steps(context);
    }
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(key: const Key('ai-chat-back'), onPressed: _leave),
        title: const Text(AiChatScreen.title),
        actions: const [HelpAction()],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: body,
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _steps(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final answer = _answer;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(
        top: DesignTokens.space4,
        bottom: DesignTokens.space2,
      ),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return [
      Text(
        "For anything we don't cover yet, or to find out more. Copy these "
        'words into an AI chat, then bring back what it says if you like. We '
        'never send anything to the AI chat: you copy and paste it yourself.',
        key: const Key('ai-chat-intro'),
      ),
      heading('1. Copy these words'),
      TextField(
        key: const Key('ai-chat-topic'),
        controller: _topic,
        maxLength: AiChatPrompt.maxTopic,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          labelText: 'What do you want to learn about?',
        ),
        onChanged: (_) => setState(() {}),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          key: const Key('ai-chat-copy'),
          onPressed: _copy,
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Copy the words'),
        ),
      ),
      ExpansionTile(
        key: const Key('ai-chat-see-words'),
        tilePadding: EdgeInsets.zero,
        title: const Text('See the words'),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SelectableText(
              _prompt,
              key: const Key('ai-chat-prompt'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
      heading('2. Open an AI chat and paste them in'),
      Wrap(
        spacing: DesignTokens.space2,
        runSpacing: DesignTokens.space2,
        children: [
          for (final chat in AiChatPrompt.chats)
            OutlinedButton.icon(
              key: Key('ai-chat-open-${chat.name.toLowerCase()}'),
              onPressed: () => _open(chat.url),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(chat.name),
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: DesignTokens.space1),
        child: Text(
          'Opens in a new tab. This page waits for you here. Or use any '
          'other AI chat you like. Each has its own rules, including age '
          'limits. Never paste passwords or ID numbers into it.',
          style: muted,
        ),
      ),
      heading('3. Bring back what you found (if you like)'),
      TextField(
        key: const Key('ai-chat-paste'),
        controller: _paste,
        minLines: 4,
        maxLines: 10,
        maxLength: AiChatAnswer.maxPaste,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          hintText: "Paste the chat's whole answer here",
          errorText: _pasteError,
          errorMaxLines: 4,
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          key: const Key('ai-chat-read'),
          onPressed: _read,
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Read the answer'),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: DesignTokens.space1),
        child: Text(
          'What you paste is kept on this device only, until you delete it. '
          'Nothing is sent unless you suggest a source to us.',
          key: const Key('ai-chat-privacy'),
          style: muted,
        ),
      ),
      if (answer != null) ...[
        const SizedBox(height: DesignTokens.space4),
        AiChatPlanCard(
          key: _cardKey,
          answer: answer,
          topic: _keptTopic,
          onDelete: _delete,
        ),
      ],
    ];
  }
}

/// "AI chats are for grown-ups": shown once on this device per account.
class _AdultCheck extends StatelessWidget {
  const _AdultCheck({required this.onYes, required this.onNo});

  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('ai-chat-adult'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AI chats are for grown-ups',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: DesignTokens.space2),
            const Text(
              'ChatGPT, Gemini and Claude are for people 18 or older.',
            ),
            const SizedBox(height: DesignTokens.space3),
            Wrap(
              spacing: DesignTokens.space2,
              runSpacing: DesignTokens.space2,
              children: [
                FilledButton(
                  key: const Key('ai-chat-adult-yes'),
                  onPressed: onYes,
                  child: const Text("I'm 18 or older"),
                ),
                TextButton(
                  key: const Key('ai-chat-adult-no'),
                  onPressed: onNo,
                  child: const Text('Go back'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
