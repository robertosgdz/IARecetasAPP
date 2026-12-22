import 'package:flutter/material.dart';

/// Botón flotante cuyo texto se pliega y despliega con una transición suave.
class CollapsibleFab extends StatelessWidget {
  final bool extended;
  final Widget icon;
  final String label;
  final String tooltip;
  final VoidCallback? onPressed;

  const CollapsibleFab({
    super.key,
    required this.extended,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      onPressed: onPressed,
      tooltip: tooltip,
      extendedPadding: const EdgeInsets.symmetric(horizontal: 16),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(dimension: 24, child: Center(child: icon)),
          TweenAnimationBuilder<double>(
            tween: Tween(end: extended ? 1 : 0),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubic,
            builder: (context, value, child) => ClipRect(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: value,
                child: Opacity(opacity: value, child: child),
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
              child: Text(label, maxLines: 1, softWrap: false),
            ),
          ),
        ],
      ),
    );
  }
}
