import 'package:flutter/material.dart';
import 'package:learning_pwa/services/governance/moderation_service.dart';

enum _Access { checking, allowed, denied }

/// Builds [child] only after the server confirms the caller is an admin.
///
/// Until then, and for everyone else, [child] is not built, so its own data
/// requests (which the server would refuse with a 401 for a guest) never
/// start. The server still re-checks every RPC; this only stops the requests
/// that would be refused.
class AdminOnlyGate extends StatefulWidget {
  const AdminOnlyGate({
    super.key,
    required this.title,
    required this.child,
    this.moderation,
  });

  /// Shown in the app bar while checking and when access is denied.
  final String title;
  final Widget child;

  /// Test seam; defaults to a [ModerationService]. Its `isAdmin()` makes no
  /// server call when nobody is signed in.
  final ModerationService? moderation;

  @override
  State<AdminOnlyGate> createState() => _AdminOnlyGateState();
}

class _AdminOnlyGateState extends State<AdminOnlyGate> {
  _Access _access = _Access.checking;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    var allowed = false;
    try {
      allowed = await (widget.moderation ?? ModerationService()).isAdmin();
    } catch (_) {
      allowed = false;
    }
    if (!mounted) return;
    setState(() => _access = allowed ? _Access.allowed : _Access.denied);
  }

  @override
  Widget build(BuildContext context) {
    switch (_access) {
      case _Access.allowed:
        return widget.child;
      case _Access.checking:
        return Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: const Center(child: CircularProgressIndicator()),
        );
      case _Access.denied:
        return Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: const Center(
            child: Text('Admins only.', key: Key('admin_gate_denied')),
          ),
        );
    }
  }
}
