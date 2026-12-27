import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../subscription_link_providers.dart';

/// Lets the user confirm which past card charges belong to a subscription.
Future<void> showSubscriptionLinkSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const SubscriptionLinkSheet(),
  );
}

class SubscriptionLinkSheet extends ConsumerStatefulWidget {
  const SubscriptionLinkSheet({super.key});

  @override
  ConsumerState<SubscriptionLinkSheet> createState() =>
      _SubscriptionLinkSheetState();
}

class _SubscriptionLinkSheetState extends ConsumerState<SubscriptionLinkSheet> {
  late final List<SubscriptionLinkSuggestion> _suggestions;
  final Set<String> _rejected = {};
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    _suggestions = ref.read(subscriptionLinkSuggestionsProvider);
  }

  Future<void> _save() async {
    AppHaptics.medium();
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    final accepted = [
      for (final item in _suggestions)
        if (!_rejected.contains(item.expense.id)) item,
    ];
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    ref.read(dismissedLinksProvider.notifier).dismiss(_rejected);
    try {
      await ref.read(subscriptionLinkerProvider).link(accepted);
    } catch (error) {
      debugPrint('Harcamalar eşleştirilemedi: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
      return;
    }
    // The sheet may have been closed meanwhile, or be sliding away. A pop would
    // then close the page below it.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      navigator.pop();
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          accepted.isEmpty
              ? 'Öneriler gizlendi.'
              : '${accepted.length} harcama aboneliklerle eşleştirildi.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final acceptedCount = _suggestions.length - _rejected.length;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Abonelik Eşleştir',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                'İşaretini kaldırdıkların bir daha önerilmez.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.mutedText,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _suggestions.length,
                itemBuilder: (context, index) {
                  final item = _suggestions[index];
                  final id = item.expense.id;
                  return CheckboxListTile(
                    value: !_rejected.contains(id),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (value) {
                      AppHaptics.selection();
                      setState(() {
                        if (value ?? false) {
                          _rejected.remove(id);
                        } else {
                          _rejected.add(id);
                        }
                      });
                    },
                    title: Text(
                      item.expense.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${AppFormatters.fullDate(item.expense.date)} → ${item.subscription.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    secondary: Text(
                      AppFormatters.currency(
                        item.expense.amount,
                        currency: item.expense.currency,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_saveFailed)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  'Harcamalar eşleştirilemedi. Tekrar dene.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.expense,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),

              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  acceptedCount == 0
                      ? 'Bunları bir daha önerme'
                      : '$acceptedCount harcamayı eşleştir',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
