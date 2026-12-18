import 'package:flutter/widgets.dart';

import '../data/accent_controller.dart';

/// Repaints the whole app in a newly chosen colour without losing anything:
/// every widget reads the colour through [Accent] (plain getters, so many
/// widgets that used to be const no longer are), and when it changes this
/// marks every element below for rebuild. Nothing is remounted, so open
/// screens, scroll positions and typed text all survive.
class AccentScope extends StatefulWidget {
  const AccentScope({super.key, required this.child, this.controller});

  final Widget child;
  final AccentController? controller;

  @override
  State<AccentScope> createState() => _AccentScopeState();
}

class _AccentScopeState extends State<AccentScope> {
  AccentController get _controller => widget.controller ?? AccentController.instance;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_rebuildAll);
  }

  @override
  void dispose() {
    _controller.removeListener(_rebuildAll);
    super.dispose();
  }

  void _rebuildAll() {
    if (!mounted) return;
    void mark(Element element) {
      element.markNeedsBuild();
      element.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
