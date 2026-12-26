import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/category_guesser.dart';
import '../statement_draft.dart';
import 'category_picker.dart';

typedef DraftEdit = ({
  String name,
  String category,
  String? group,
  bool applyToAll,
});

/// Lets the user say what a name on the statement really is.
///
/// [siblingCount] is the number of other records with the same bank name.
Future<DraftEdit?> showDraftEditSheet(
  BuildContext context, {
  required StatementDraft draft,
  required int siblingCount,
}) {
  return showModalBottomSheet<DraftEdit>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _DraftEditSheet(draft: draft, siblingCount: siblingCount),
  );
}

class _DraftEditSheet extends StatefulWidget {
  const _DraftEditSheet({required this.draft, required this.siblingCount});

  final StatementDraft draft;
  final int siblingCount;

  @override
  State<_DraftEditSheet> createState() => _DraftEditSheetState();
}

class _DraftEditSheetState extends State<_DraftEditSheet> {
  late final _name = TextEditingController(text: widget.draft.description);
  late String _category = widget.draft.category;

  /// Empty when there is none; `null` after a category change, until the user
  /// picks one, so that the name decides.
  late String? _group = widget.draft.subcategory ?? '';

  String? get _shownGroup {
    if (_group == '' || widget.draft.isIncome) return null;
    return _group ??
        guessGroup(_category, widget.draft.bankDescription ?? _name.text);
  }

  bool _applyToAll = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    AppHaptics.selection();
    Navigator.of(context).pop((
      name: name,
      category: _category,
      group: _shownGroup,
      applyToAll: _applyToAll && widget.siblingCount > 0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = widget.draft;
    final bankText = draft.bankDescription;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('İşlemi Düzenle', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Ad',
                helperText: bankText == null ? null : 'Ekstrede: $bankText',
                helperMaxLines: 2,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            Text('Kategori', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            CategoryPicker(
              categories: draft.isIncome
                  ? IncomeCategories.all
                  : ExpenseCategories.all,
              category: _category,
              group: _shownGroup,
              onChanged: (category, group) => setState(() {
                _category = category;
                _group = group;
              }),
            ),
            if (widget.siblingCount > 0) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Aynı addaki ${widget.siblingCount} işleme de uygula',
                ),
                value: _applyToAll,
                onChanged: (value) {
                  AppHaptics.selection();
                  setState(() => _applyToAll = value);
                },
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Kaydedince sonraki ekstrelerde hatırlanır.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.semanticColors.mutedText,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _submit, child: const Text('Uygula')),
          ],
        ),
      ),
    );
  }
}
