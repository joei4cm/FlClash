import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

/// Compact status pill with continuous corners and optional accent color.
class StatusChip extends StatelessWidget {
  final String label;
  final Color? accent;

  const StatusChip({super.key, required this.label, this.accent});

  static const _padding = EdgeInsets.symmetric(horizontal: 8, vertical: 2);

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final color = accent ?? colorScheme.primary;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color.opacity15,
        shape: AppShape.full,
      ),
      child: Padding(
        padding: _padding,
        child: Text(
          label,
          maxLines: 1,
          style: AppTextStyle.caption1
              .of(context, emphasized: true)
              .copyWith(color: color),
        ),
      ),
    );
  }
}
