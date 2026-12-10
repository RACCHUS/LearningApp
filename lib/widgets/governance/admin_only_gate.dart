import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Asks the server whether the signed-in caller is an admin (`is_admin()`).
/// A guest, a non-admin or a failed check all count as not admin.
Future<bool> serverSaysAdmin() async {
  try {
    return await Supabase.instance.client.rpc('is_admin') == true;
  } catch (_) {
    return false;
  }
}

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
    this.check,
  });

  /// Shown in the app bar while checking and when access is denied.
  final String title;
  final Widget child;

  /// Test seam; defaults to [serverSaysAdmin].
  final Future<bool> Function()? check;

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
      allowed = await (widget.check ?? serverSaysAdmin)();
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
