import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderView;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/services/analytics/product_telemetry.dart';
import 'package:url_launcher/url_launcher.dart';

/// The kind of reviewed page a link leads to.
enum OfficialLinkKind {
  issuer('issuer'),
  regulator('regulator'),
  preparation('preparation'),
  examReference('exam_reference');

  const OfficialLinkKind(this.wireName);
  final String wireName;
}

/// The telemetry, or null without a ProviderScope (isolated widget tests).
ProductTelemetry? _telemetry(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false)
        .read(productTelemetryProvider);
  } catch (_) {
    return null;
  }
}

/// Opens a link from the reviewed catalog, or copies it when it cannot open.
///
/// For opted-in accounts this also records which catalog entry was opened
/// ([catalogId], never the URL). Use it only for official catalog links. Links
/// people add themselves and outside-study resources must not go through here:
/// the privacy notice says they are never recorded.
Future<void> openOfficialLink(
  BuildContext context,
  Uri url, {
  required OfficialLinkKind kind,
  required String catalogId,
  required String copiedMessage,
}) async {
  final telemetry = _telemetry(context);
  try {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw StateError('Link cannot be opened');
    }
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: url.toString()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(copiedMessage)));
    return;
  }
  if (telemetry != null) {
    unawaited(telemetry.officialLinkShown(
        catalogId: catalogId, kind: kind.wireName));
    unawaited(telemetry.track(ProductEventKind.externalResourceClicked, {
      'resource_id': catalogId,
      'provider_category': kind.wireName,
    }));
  }
}

/// Wraps the control that opens an official link, and records that the link was
/// shown: at least half of it on the screen at two checks a second apart.
///
/// Only for what [openOfficialLink] opens, with the same [kind] and
/// [catalogId]. Renders [child] unchanged.
class OfficialLinkShown extends StatefulWidget {
  const OfficialLinkShown({
    super.key,
    required this.kind,
    required this.catalogId,
    required this.child,
  });

  final OfficialLinkKind kind;
  final String catalogId;
  final Widget child;

  @override
  State<OfficialLinkShown> createState() => _OfficialLinkShownState();
}

class _OfficialLinkShownState extends State<OfficialLinkShown> {
  Timer? _timer;
  bool _seen = false;
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(OfficialLinkShown old) {
    super.didUpdateWidget(old);
    if (old.catalogId != widget.catalogId || old.kind != widget.kind) _watch();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _watch() {
    _seen = false;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  void _check() {
    final visible = _visible();
    if (!visible || !_seen) {
      _seen = visible;
      return;
    }
    _timer?.cancel();
    unawaited(_telemetry(context)?.officialLinkShown(
        catalogId: widget.catalogId, kind: widget.kind.wireName));
  }

  bool _visible() {
    final app = WidgetsBinding.instance.lifecycleState;
    if (app == AppLifecycleState.hidden || app == AppLifecycleState.paused) {
      return false;
    }
    // Under another page, or in a tab that is not the one open.
    if (_route?.isCurrent == false ||
        !TickerMode.getValuesNotifier(context).value.enabled) {
      return false;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    // Walk up to the screen, cutting off what each ancestor does not paint.
    var whole = Offset.zero & box.size;
    var shown = whole;
    RenderObject child = box;
    for (var parent = child.parent;
        parent != null && parent is! RenderView;
        child = parent, parent = child.parent) {
      if (!parent.paintsChild(child)) return false;
      final clip = parent.describeApproximatePaintClip(child);
      final move = Matrix4.identity();
      parent.applyPaintTransform(child, move);
      whole = MatrixUtils.transformRect(move, whole);
      shown = MatrixUtils.transformRect(move, shown);
      if (clip != null) shown = shown.intersect(clip);
      if (shown.isEmpty) return false;
    }
    if (child is RenderBox) {
      shown = shown.intersect(Offset.zero & child.size);
    }
    return !shown.isEmpty &&
        shown.width * shown.height >= whole.width * whole.height / 2;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
