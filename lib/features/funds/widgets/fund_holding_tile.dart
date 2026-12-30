import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/fund_lot.dart';
import '../../accounts/account_balances.dart';
import 'fund_lot_form_sheet.dart';

/// Profit with its sign and percentage, e.g. `+₺120,00 (%3,1)`.
class FundGainText extends StatelessWidget {
  const FundGainText({super.key, required this.gain, this.prefix = ''});

  final ({double amount, double percent}) gain;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final amount = AppFormatters.currency(gain.amount);
    final isZero = amount == AppFormatters.currency(0);
    final sign = gain.amount > 0 && !isZero ? '+' : '';
    final percent = gain.percent.abs().toStringAsFixed(1).replaceAll('.', ',');
    return Text(
      '$prefix$sign$amount (%$percent)',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: isZero
            ? semantic.mutedText
            : gain.amount < 0
            ? semantic.expense
            : semantic.income,
        fontFeatures: AppTheme.tabularFigures,
      ),
    );
  }
}

/// All purchases of one fund in one account.
class FundHoldingTile extends StatelessWidget {
  const FundHoldingTile({
    super.key,
    required this.account,
    required this.holdings,
  });

  final AccountBalance account;

  /// Never empty, and all of the same fund.
  final List<FundHolding> holdings;

  static String _units(double units) => '${AppFormatters.units(units)} adet';

  Future<void> _open(BuildContext context) async {
    AppHaptics.light();
    var lot = holdings.first.lot;
    if (holdings.length > 1) {
      final chosen = await showModalBottomSheet<FundLot>(
        context: context,
        useRootNavigator: true,
        builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${lot.fundCode} Alışları',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                for (final FundHolding(:lot) in holdings)
                  ListTile(
                    title: Text(AppFormatters.fullDate(lot.boughtOn)),
                    subtitle: Text(_units(lot.units)),
                    trailing: Text(AppFormatters.currency(lot.cost)),
                    onTap: () => Navigator.of(sheetContext).pop(lot),
                  ),
              ],
            ),
          ),
        ),
      );
      if (chosen == null || !context.mounted) return;
      lot = chosen;
    }
    await showFundLotFormSheet(context, account: account, initial: lot);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final lot = holdings.first.lot;
    final price = holdings.first.price;
    final units = holdings.fold<double>(0, (sum, h) => sum + h.lot.units);
    final value = holdings.fold<double>(0, (sum, h) => sum + h.value);
    final gain = gainOf(holdings);

    return ListTile(
      dense: true,
      onTap: () => _open(context),
      leading: Icon(
        lot.kind == FundKind.gold
            ? Icons.workspace_premium_outlined
            : Icons.show_chart_rounded,
        size: 20,
        color: semantic.mutedText,
      ),
      title: Text('${lot.fundCode} • ${_units(units)}'),
      subtitle: Text(
        price == null
            ? 'Fiyat bekleniyor, maliyet gösteriliyor'
            : '${AppFormatters.fullDate(price.date)} fiyatı '
                  '₺${price.price.toStringAsFixed(6).replaceAll('.', ',')}',
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            AppFormatters.currency(value),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          if (gain != null) FundGainText(gain: gain),
        ],
      ),
    );
  }
}
