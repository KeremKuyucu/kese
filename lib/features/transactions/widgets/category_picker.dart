import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';

/// Main category chips, followed by the groups of the selected one.
class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.categories,
    required this.category,
    required this.group,
    required this.onChanged,
  });

  final List<CategoryMeta> categories;
  final String category;
  final String? group;

  /// The group is `null` after a category change and empty when the user
  /// cleared it.
  final void Function(String category, String? group) onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = categories.where((c) => c.key == category).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final meta in categories)
              ChoiceChip(
                selected: meta.key == category,
                avatar: Icon(meta.icon, size: 16, color: meta.color),
                label: Text(meta.label),
                onSelected: (_) {
                  AppHaptics.selection();
                  if (meta.key != category) onChanged(meta.key, null);
                },
              ),
          ],
        ),
        if (selected != null && selected.groups.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            '${selected.label} grubu (opsiyonel)',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: context.semanticColors.mutedText,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in selected.groups)
                ChoiceChip(
                  selected: name == group,
                  label: Text(name),
                  onSelected: (value) {
                    AppHaptics.selection();
                    onChanged(category, value ? name : '');
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
