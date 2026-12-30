import 'package:material_ui/material_ui.dart';

import '../utils/app_haptics.dart';

/// Names the period on screen, with arrows to the ones next to it.
class PeriodHeader extends StatelessWidget {
  const PeriodHeader({
    super.key,
    required this.label,
    required this.previousTooltip,
    required this.nextTooltip,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final String previousTooltip;
  final String nextTooltip;

  /// `null` when there is nothing to go to.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  static VoidCallback? _withHaptics(VoidCallback? move) => move == null
      ? null
      : () {
          AppHaptics.selection();
          move();
        };

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: previousTooltip,
          onPressed: _withHaptics(onPrevious),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        IconButton(
          tooltip: nextTooltip,
          onPressed: _withHaptics(onNext),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}
