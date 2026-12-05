import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.accent});

  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final foreground = accent ?? colorScheme.onSurfaceVariant;
    final background =
        accent?.opacity15 ?? context.raisedSurfaceLevel.colorOf(colorScheme);
    return DecoratedBox(
      decoration: ShapeDecoration(color: background, shape: AppShape.full),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
