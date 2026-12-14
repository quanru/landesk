import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'virtual_key_style.dart';

/// A right click at the current remote pointer, outside canvas gesture handling.
class VirtualRightMouseButton extends StatefulWidget {
  const VirtualRightMouseButton({super.key, required this.onTap,
    required this.editing, this.position, this.opacity = .68, this.embeddedCorners, this.onPosition,
    this.onPositionEnd});
  final Future<void> Function() onTap;
  final bool editing;
  final Offset? position;
  final ValueChanged<Offset>? onPosition;
  final double opacity;
  final BorderRadius? embeddedCorners;
  final VoidCallback? onPositionEnd;

  @override
  State<VirtualRightMouseButton> createState() => _VirtualRightMouseButtonState();
}

class _VirtualRightMouseButtonState extends State<VirtualRightMouseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final size = MediaQuery.sizeOf(context).shortestSide < 600 ? 48.0 : 64.0;
    final width = math.max(1.0, bounds.maxWidth - size);
    final height = math.max(1.0, bounds.maxHeight - size);
    final left = widget.embeddedCorners != null ? 0.0 : widget.position == null
        ? math.max(0.0, width * .98 - 3 * (size + 10)) : widget.position!.dx * width;
    final top = widget.embeddedCorners != null ? 0.0 : (widget.position?.dy ?? .83) * height;
    final label = Localizations.localeOf(context).languageCode == 'zh' ? '右键' : 'Right';
    return Stack(children: [Positioned(left: left, top: top,
      child: Semantics(label: 'Right mouse button', button: true, excludeSemantics: true,
        child: GestureDetector(
          onPanUpdate: widget.editing ? (event) => widget.onPosition?.call(Offset(
            ((left + event.delta.dx) / width).clamp(0.0, 1.0),
            ((top + event.delta.dy) / height).clamp(0.0, 1.0))) : null,
          onPanEnd: widget.editing ? (_) => widget.onPositionEnd?.call() : null,
          onTapDown: widget.editing ? null : (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.editing ? null : () async {
            try { await widget.onTap(); } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(content: Text('Could not send remote shortcut')));
              }
            }
          },
          child: AnimatedContainer(duration: const Duration(milliseconds: 80),
            width: widget.embeddedCorners != null ? bounds.maxWidth : size, height: size,
            alignment: Alignment.center,
            decoration: virtualKeyStyle(_pressed, corners: widget.embeddedCorners, opacity: widget.opacity),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: virtualKeyLabel))),
        )),
    )]);
  });
}
