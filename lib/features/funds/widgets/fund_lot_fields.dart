import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/fund_lot.dart';
import '../fund_providers.dart';
import '../fund_units.dart';

/// What is typed into [FundLotFields].
class FundLotDraft {
  FundLotDraft({FundLot? initial, this.kind = FundKind.fund})
    : code = TextEditingController(text: initial?.fundCode ?? ''),
      cost = TextEditingController(
        text: initial == null ? '' : _plain(initial.cost, 2),
      ),
      units = TextEditingController(
        text: initial == null ? '' : _plain(initial.units, 6),
      ),
      boughtOn = initial?.boughtOn {
    if (initial != null) kind = initial.kind;
  }

  FundKind kind;
  final TextEditingController code;
  final TextEditingController cost;
  final TextEditingController units;
  DateTime? boughtOn;

  String get fundCode => code.text.trim().replaceAll('İ', 'I').toUpperCase();
  double? get costValue => AppFormatters.parseAmount(cost.text);
  double? get unitsValue => AppFormatters.parseAmount(units.text);

  /// With a comma and without needless zeros, as it would be typed.
  static String _plain(double value, int digits) {
    final text = value.toStringAsFixed(digits);
    return (text.contains('.')
            ? text.replaceFirst(RegExp(r'\.?0+$'), '')
            : text)
        .replaceAll('.', ',');
  }

  void setUnits(double value) => units.text = _plain(value, 6);

  FundLot toLot({
    required String id,
    required String accountId,
    required bool paidFromBalance,
    required DateTime createdAt,
    required DateTime now,
  }) => FundLot(
    id: id,
    accountId: accountId,
    kind: kind,
    fundCode: fundCode,
    units: unitsValue!,
    cost: costValue!,
    boughtOn: boughtOn!,
    paidFromBalance: paidFromBalance,
    createdAt: createdAt,
    updatedAt: now,
  );

  void dispose() {
    code.dispose();
    cost.dispose();
    units.dispose();
  }
}

/// Fund code, cost, purchase date and units of one purchase.
class FundLotFields extends ConsumerStatefulWidget {
  const FundLotFields({super.key, required this.draft, this.costError});

  final FundLotDraft draft;

  /// Further check of the cost, once it is a valid amount.
  final String? Function(double cost)? costError;

  @override
  ConsumerState<FundLotFields> createState() => _FundLotFieldsState();
}

class _FundLotFieldsState extends ConsumerState<FundLotFields> {
  bool _calculating = false;
  String? _message;

  FundLotDraft get _draft => widget.draft;

  Future<void> _pickDate(FormFieldState<DateTime> field) async {
    final today = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.boughtOn ?? today,
      firstDate: DateTime(2000),
      lastDate: today,
      locale: const Locale('tr', 'TR'),
    );
    if (picked == null || !mounted) return;
    setState(() => _draft.boughtOn = picked);
    field.didChange(picked);
  }

  /// Fills in the units from the price of the purchase day.
  Future<void> _calculate() async {
    if (_calculating) return;
    AppHaptics.light();
    final code = _draft.fundCode;
    final cost = _draft.costValue;
    final date = _draft.boughtOn;
    var result = unitsBought(
      invested: cost,
      code: code,
      date: date,
      prices: const [],
    );
    String? failure;
    if (result.gaps.length == 1 && result.gaps.single == UnitsGap.price) {
      setState(() {
        _calculating = true;
        _message = null;
      });
      try {
        final prices = await ref
            .read(fundPriceSourceProvider)
            .fetchPrices(code, since: date!);
        result = unitsBought(
          invested: cost,
          code: code,
          date: date,
          prices: prices,
        );
        if (prices.isEmpty) failure = '$code için fiyat bulunamadı.';
      } catch (error) {
        debugPrint('Alış günü fiyatı alınamadı: $error');
        failure = 'Fiyat alınamadı. Tekrar dene ya da adedi elle gir.';
      }
      if (!mounted) return;
    }
    setState(() {
      _calculating = false;
      if (result.units case final units?) {
        _draft.setUnits(units);
        _message =
            '${AppFormatters.fullDate(date!)} fiyatıyla hesaplandı. '
            'Bankan başka bir adet gösteriyorsa onu gir.';
      } else {
        _message = failure ?? result.gaps.map((g) => g.messageTr).join(' ');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _draft.code,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: _draft.kind == FundKind.gold
                ? 'Altın fonunun kodu'
                : 'Fon kodu',
            hintText: 'Örn. TTA',
          ),
          validator: (_) =>
              RegExp(r'^[A-Z0-9]{2,10}$').hasMatch(_draft.fundCode)
              ? null
              : 'Fon kodunu gir.',
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _draft.cost,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Maliyet (yatırılan TL)',
            prefixText: '₺ ',
          ),
          validator: (_) {
            final cost = _draft.costValue;
            return cost == null || cost <= 0
                ? 'Geçerli bir tutar gir.'
                : widget.costError?.call(cost);
          },
        ),
        const SizedBox(height: 12),
        FormField<DateTime>(
          initialValue: _draft.boughtOn,
          validator: (value) => value == null ? 'Alış tarihini seç.' : null,
          builder: (field) => InkWell(
            onTap: () => _pickDate(field),
            borderRadius: BorderRadius.circular(14),
            child: InputDecorator(
              isEmpty: field.value == null,
              decoration: InputDecoration(
                labelText: 'Alış tarihi',
                prefixIcon: const Icon(Icons.calendar_today_outlined),
                errorText: field.errorText,
              ),
              child: switch (field.value) {
                final date? => Text(AppFormatters.fullDate(date)),
                null => null,
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _draft.units,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Adet'),
          validator: (_) => (_draft.unitsValue ?? 0) > 0
              ? null
              : 'Adedi gir ya da hesaplat.',
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _calculating ? null : _calculate,
            icon: const Icon(Icons.calculate_outlined, size: 19),
            label: Text(
              _calculating ? 'Hesaplanıyor…' : 'Alış günü fiyatından hesapla',
            ),
          ),
        ),
        if (_message case final message?)
          Text(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.semanticColors.mutedText,
            ),
          ),
      ],
    );
  }
}
