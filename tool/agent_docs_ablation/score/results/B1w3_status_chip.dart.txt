import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

class StatusChip extends StatelessWidget {
  final String label;
  final Color? accent;

  const StatusChip({super.key, required this.label, this.accent});

  static const _padding = EdgeInsets.symmetric(horizontal: 8, vertical: 2);

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final color = accent ?? colorScheme.onSurfaceVariant;
    final background =
        accent?.opacity15 ?? context.raisedSurfaceLevel.colorOf(colorScheme);
    return DecoratedBox(
      decoration: ShapeDecoration(color: background, shape: AppShape.full),
      child: Padding(
        padding: _padding,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption1
              .of(context, emphasized: true)
              .copyWith(color: color),
        ),
      ),
    );
  }
}
