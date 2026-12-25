import 'package:flutter/material.dart';
import '../../theme/landesk_theme.dart';

/// Keeps remote input mounted when the rail, keyboard or a panel changes.
class RemoteSessionLayout extends StatefulWidget {
  const RemoteSessionLayout({
    super.key,
    required this.child,
    this.rail,
    this.panel,
    this.overlayRail = false,
  });

  final Widget child;
  final Widget? rail;
  final Widget? panel;
  final bool overlayRail;

  @override
  State<RemoteSessionLayout> createState() => _RemoteSessionLayoutState();
}

class _RemoteSessionLayoutState extends State<RemoteSessionLayout> {
  final _anchors = <Orientation, Alignment>{};
  Offset _start = Offset.zero;
  double _startY = 0;

  Widget _handle(RemoteEdgeControl rail, Orientation orientation, Alignment anchor) {
    final left = anchor.x < 0;
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(builder: (context, bounds) {
      final travel = (bounds.maxHeight - padding.vertical - 64).clamp(1.0, double.infinity);
      final side = left ? padding.left : padding.right;
      final inset = (side - 16).clamp(0.0, double.infinity);
      return Padding(
        padding: EdgeInsets.fromLTRB(left ? inset : 0, padding.top,
            left ? 0 : inset, padding.bottom),
        child: Align(alignment: anchor, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (event) {
            _start = event.globalPosition;
            _startY = anchor.y;
          },
          onPanUpdate: (event) => setState(() {
            _anchors[orientation] = Alignment(anchor.x,
                (_startY + 2 * (event.globalPosition.dy - _start.dy) / travel).clamp(-1.0, 1.0));
          }),
          onPanEnd: (event) {
            final delta = event.globalPosition - _start;
            final inward = left ? delta.dx : -delta.dx;
            if (inward > bounds.maxWidth / 2) {
              setState(() => _anchors[orientation] = Alignment(-anchor.x, (_startY + 2 * delta.dy / travel).clamp(-1.0, 1.0)));
            } else if (inward > 24 && inward > delta.dy.abs()) {
              rail.onPressed();
            }
          },
          child: RemoteEdgeControl(label: rail.label, icon: rail.icon,
              compact: true, onPressed: rail.onPressed, onHold: rail.onHold,
              gripOffset: (left ? -1 : 1) * (14 - side).clamp(0.0, 14.0)),
        )),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    final rail = widget.rail;
    final orientation = MediaQuery.orientationOf(context);
    final anchor = _anchors[orientation] ?? Alignment.centerRight;
    final expanded = rail is RemoteActionRail;
    final left = anchor.x < 0 && expanded;
    final gutter = expanded && !widget.overlayRail ? RemoteActionRail.width : 0.0;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: landscape || left ? gutter : 0,
              right: landscape || !left ? gutter : 0,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                widget.child,
                if (widget.panel != null)
                  Align(alignment: Alignment.centerRight, child: widget.panel),
              ],
            ),
          ),
          if (rail is RemoteEdgeControl && rail.compact)
            _handle(rail, orientation, anchor)
          else if (rail != null)
            Align(
              alignment: left ? Alignment.centerLeft : Alignment.centerRight,
              child: Theme(
                data: LandeskTheme.build(Brightness.dark),
                child: left
                    ? RemoteActionRail(children: rail.children, onCollapse: rail.onCollapse,
                        collapseLabel: rail.collapseLabel, left: true)
                    : rail,
              ),
            ),
        ],
      ),
    );
  }
}

class RemoteActionRail extends StatelessWidget {
  const RemoteActionRail({
    super.key,
    required this.children,
    required this.onCollapse,
    required this.collapseLabel,
    this.left = false,
  });

  static const double width = 72;
  final List<Widget> children;
  final VoidCallback onCollapse;
  final String collapseLabel;
  final bool left;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      left: left,
      right: !left,
      child: SizedBox(
        width: width,
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: collapseLabel,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onCollapse,
              icon: Icon(left ? Icons.chevron_left : Icons.chevron_right),
            ),
          ],
        ),
      ),
    ),
  );
}

class RemoteRailButton extends StatelessWidget {
  const RemoteRailButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.onLongPress,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Semantics(
        selected: selected,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: colors.onSurface,
            backgroundColor: selected ? colors.surfaceContainerHighest : null,
            minimumSize: const Size(64, 64),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: onPressed,
          onLongPress: onLongPress,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RemoteSessionPanel extends StatelessWidget {
  const RemoteSessionPanel({
    super.key,
    required this.title,
    required this.onClose,
    required this.child,
  });

  final String title;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.clamp(0.0, 360.0).toDouble();
      final colors = Theme.of(context).colorScheme;
      return SizedBox(
        width: width,
        child: Material(
          color: colors.surfaceContainerLow,
          child: SafeArea(
            left: false,
            right: false,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: Size(
                  (width - 24).clamp(0.0, width),
                  constraints.maxHeight,
                ),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 16, right: 4, top: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).closeButtonTooltip,
                          onPressed: onClose,
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// A compact edge button for restoring controls or dismissing the keyboard.
class RemoteEdgeControl extends StatelessWidget {
  const RemoteEdgeControl({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.compact = false,
    this.gripOffset = 0,
    this.onHold,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool compact;
  final double gripOffset;
  final VoidCallback? onHold;

  static const _shape = BorderRadius.horizontal(left: Radius.circular(12));

  @override
  Widget build(BuildContext context) => compact
      ? Semantics(label: label, button: true, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          onLongPress: onHold,
          child: SizedBox(width: 44, height: 64,
            child: Center(child: Transform.translate(offset: Offset(gripOffset, 0), child: Container(
              key: const ValueKey('sidebar-grip'),
              width: 4, height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .85),
                borderRadius: BorderRadius.circular(2),
                boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
              ),
            ))),
          ),
        ))
      : SafeArea(
    left: false,
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: _shape,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: IconButton(
            tooltip: label,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(icon),
            onPressed: onPressed,
          ),
        ),
      ),
    ),
  );
}
