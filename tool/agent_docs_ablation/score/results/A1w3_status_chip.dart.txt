import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

class StatusChip extends StatelessWidget {
  final String label;
  final Color? accent;

  const StatusChip({
    super.key,
    required this.label,
    this.accent,
  });

  static const _padding = EdgeInsets.symmetric(horizontal: 8, vertical: 2);

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final accent = this.accent;
    final Color background;
    final Color foreground;
    if (accent != null) {
      background = accent.opacity15;
      foreground = accent;
    } else {
      background = context.raisedSurfaceLevel.colorOf(colorScheme);
      foreground = colorScheme.onSurfaceVariant;
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: AppShape.full,
      ),
      child: Padding(
        padding: _padding,
        child: Text(
          label,
          maxLines: 1,
          style: AppTextStyle.caption1
              .of(context, emphasized: true)
              .copyWith(color: foreground),
        ),
      ),
    );
  }
}
