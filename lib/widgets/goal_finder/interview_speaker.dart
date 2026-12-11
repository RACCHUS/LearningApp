import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_speaker.dart';

/// The speaker in Help me figure it out's app bar (figure-it-out plan §3.2,
/// FIO-5), in the same place as the pictures path's: it reads what is on the
/// screen aloud, the question and its answers, for people who read a little.
///
/// It never speaks by itself: readers share this screen, and browsers block
/// sound before a tap anyway. While it talks it turns into Stop, and leaving
/// the screen stops it. It is the pictures path's own speaker
/// ([PicturePathSpeaker]), not a copy.
class InterviewSpeaker extends ConsumerStatefulWidget {
  const InterviewSpeaker({super.key, required this.readFrom});

  /// Wraps what is read: the question or plan card under the app bar.
  final GlobalKey readFrom;

  /// The speaker's tooltip and accessible name.
  static const String tooltip = 'Read this aloud';

  @override
  ConsumerState<InterviewSpeaker> createState() => _InterviewSpeakerState();
}

class _InterviewSpeakerState extends ConsumerState<InterviewSpeaker> {
  late final PreReaderNotifier _voice = ref.read(preReaderProvider.notifier);
  bool _spoke = false;

  @override
  void dispose() {
    if (_spoke) _voice.stop();
    super.dispose();
  }

  void _read() {
    final root = widget.readFrom.currentContext;
    if (root is! Element) return;
    final text = readAloudText(root);
    if (text.isEmpty) return;
    _spoke = true;
    _voice.speak(text);
  }

  @override
  Widget build(BuildContext context) => PicturePathSpeaker(
    key: const Key('figure-speaker'),
    hearTooltip: InterviewSpeaker.tooltip,
    onHearAgain: _read,
  );
}

/// What a screen says, in reading order: each answer by its spoken label
/// (the label a screen reader gets, from the question map) and every other
/// visible line as written, joined into sentences.
///
/// Lists that scroll inside the screen (the states) are left out: the
/// question already says what to pick. Pictures and emoji are not read.
String readAloudText(Element root) {
  final parts = <String>[];

  void add(String? text) {
    if (text == null) return;
    final t = text
        .replaceAll('→', '')
        .replaceAll('←', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (!RegExp(r'[A-Za-z0-9]').hasMatch(t)) return;
    if (parts.isNotEmpty && parts.last == t) return;
    parts.add(t);
  }

  void visit(Element e) {
    final w = e.widget;
    if (w is Scrollable) return;
    if (w is Offstage && w.offstage) return;
    if (w is Visibility && !w.visible) return;
    if (w is Semantics) {
      final label = w.properties.label;
      if (label != null &&
          label.isNotEmpty &&
          (w.properties.button == true || w.excludeSemantics)) {
        add(label);
        return;
      }
    }
    if (w is Text) {
      add(w.data ?? w.textSpan?.toPlainText());
      return;
    }
    if (w is RichText) {
      add(w.text.toPlainText());
      return;
    }
    e.visitChildren(visit);
  }

  root.visitChildren(visit);
  return [
    for (final p in parts) RegExp(r'[.?!:…]$').hasMatch(p) ? p : '$p.',
  ].join(' ');
}
