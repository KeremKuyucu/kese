import 'package:material_ui/material_ui.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import 'brand_marks.dart';

/// Size the pictures are drawn at; they shrink on smaller screens.
const Size introArtSize = Size(344, 300);

/// Spending line that runs behind all pages and moves along with the swipe.
class SpendingLinePainter extends CustomPainter {
  SpendingLinePainter({required this.page, required this.line})
    : super(repaint: page);

  final ValueNotifier<double> page;
  final Color line;

  /// Height at every half page, from 0 (bottom) to 1 (top).
  static const List<double> _heights = [
    0.08, 0.16, 0.30, 0.26, 0.44, 0.52, 0.50, 0.56, 0.74, 0.68, 0.80, //
  ];

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(int i) {
      final height = _heights[i.clamp(0, _heights.length - 1)];
      return Offset(
        ((i - 1) / 2 - page.value) * size.width,
        size.height * (1 - height),
      );
    }

    final path = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 0; i < _heights.length - 1; i++) {
      final start = point(i);
      final end = point(i + 1);
      final before = start + (end - point(i - 1)) / 6;
      final after = end - (point(i + 2) - start) / 6;
      path.cubicTo(before.dx, before.dy, after.dx, after.dy, end.dx, end.dy);
    }
    final area = Path.from(path)
      ..lineTo(point(_heights.length - 1).dx, size.height)
      ..lineTo(point(0).dx, size.height)
      ..close();

    final bounds = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(bounds)
      ..drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [line.withValues(alpha: 0.26), line.withValues(alpha: 0)],
          ).createShader(bounds),
      )
      ..drawPath(
        path,
        Paint()
          ..color = line.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(SpendingLinePainter oldDelegate) =>
      oldDelegate.line != line || oldDelegate.page != page;
}

/// Lays [children] out on [introArtSize]. Each one drifts a little further
/// than the page while swiping, by its own [IntroPiece.depth].
class IntroArt extends StatelessWidget {
  const IntroArt({
    super.key,
    required this.index,
    required this.page,
    required this.children,
  });

  final int index;
  final ValueNotifier<double> page;
  final List<IntroPiece> children;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: FittedBox(
        // Pictures keep their own text size.
        child: MediaQuery.withNoTextScaling(
          child: SizedBox.fromSize(
            size: introArtSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final piece in children)
                  Positioned(
                    left: piece.left,
                    top: piece.top,
                    width: piece.width,
                    child: still
                        ? piece.child
                        : ValueListenableBuilder(
                            valueListenable: page,
                            builder: (_, value, child) => Transform.translate(
                              offset: Offset((index - value) * piece.depth, 0),
                              child: child,
                            ),
                            child: piece.child,
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class IntroPiece {
  const IntroPiece({
    required this.left,
    required this.top,
    required this.width,
    required this.depth,
    required this.child,
  });

  final double left;
  final double top;
  final double width;
  final double depth;
  final Widget child;
}

/// A month at a glance: what is left, a purchase and a coming payment.
List<IntroPiece> overviewArt(BuildContext context) {
  final theme = Theme.of(context);
  final semantic = context.semanticColors;
  return [
    IntroPiece(
      left: 8,
      top: 16,
      width: 214,
      depth: 40,
      child: _Panel(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bu ay kalan', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              AppFormatters.wholeCurrency(28280),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: semantic.income,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Gelir ${AppFormatters.wholeCurrency(42000)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.mutedText,
              ),
            ),
          ],
        ),
      ),
    ),
    IntroPiece(
      left: 92,
      top: 150,
      width: 244,
      depth: 110,
      child: _Panel(
        child: _Entry(
          category: 'Market',
          title: 'Haftalık market',
          detail: 'Bugün',
          trailing: _amount(context, 1485),
        ),
      ),
    ),
    IntroPiece(
      left: 20,
      top: 230,
      width: 254,
      depth: 180,
      child: _Panel(
        child: _Entry(
          category: 'Fatura',
          title: 'Telefon faturası',
          detail: '3 gün sonra ödenecek',
          trailing: _amount(context, 520),
        ),
      ),
    ),
  ];
}

/// A statement file turning into sorted records.
List<IntroPiece> statementArt(BuildContext context) {
  final theme = Theme.of(context);
  final semantic = context.semanticColors;
  return [
    IntroPiece(
      left: 30,
      top: 8,
      width: 236,
      depth: 40,
      child: _Panel(
        child: Row(
          children: [
            _IconTile(
              icon: Icons.description_rounded,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Banka ekstresi', style: theme.textTheme.titleSmall),
                  Text(
                    'PDF veya Excel',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    IntroPiece(
      left: 30,
      top: 90,
      width: 300,
      depth: 130,
      child: _Panel(
        child: Column(
          children: [
            for (final (i, (category, title, amount)) in const [
              ('Ulaşım', 'Metro', 35.0),
              ('Yeme-İçme', 'Akşam yemeği', 640.0),
              ('Giyim', 'Spor ayakkabı', 2499.0),
            ].indexed) ...[
              if (i > 0) const SizedBox(height: 14),
              _Entry(
                category: category,
                title: title,
                detail: ExpenseCategories.fromKey(category).label,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _amount(context, amount),
                    const SizedBox(width: 10),
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: semantic.income,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  ];
}

/// The same month of two years, with the reason for the difference.
List<IntroPiece> inflationArt(BuildContext context) {
  final theme = Theme.of(context);
  final semantic = context.semanticColors;
  const before = 2400.0, prices = 760.0, more = 190.0;
  const now = before + prices + more;
  final base = theme.colorScheme.primary.withValues(alpha: 0.75);

  Widget year(String label, double total, List<(double, Color)> parts) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.mutedText,
                  ),
                ),
              ),
              _amount(context, total),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 22,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (amount, color) in parts)
                    Expanded(
                      flex: amount.round(),
                      child: ColoredBox(color: color),
                    ),
                  if (total < now)
                    Expanded(
                      flex: (now - total).round(),
                      child: ColoredBox(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );

  Widget reason(String label, double amount, Color color) => _Panel(
    child: Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
        Text(
          '+${AppFormatters.wholeCurrency(amount)}',
          style: theme.textTheme.titleSmall?.copyWith(
            color: color,
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ],
    ),
  );

  return [
    IntroPiece(
      left: 12,
      top: 8,
      width: 320,
      depth: 40,
      child: _Panel(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Market', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            year('Geçen yıl', before, [(before, base)]),
            const SizedBox(height: 12),
            year('Bu yıl', now, [
              (before, base),
              (prices, semantic.cpi),
              (more, semantic.expense),
            ]),
          ],
        ),
      ),
    ),
    IntroPiece(
      left: 56,
      top: 200,
      width: 276,
      depth: 110,
      child: reason('Fiyat artışı', prices, semantic.cpi),
    ),
    IntroPiece(
      left: 56,
      top: 254,
      width: 276,
      depth: 180,
      child: reason('Daha çok harcama', more, semantic.expense),
    ),
  ];
}

List<IntroPiece> walletArt(BuildContext context) => const [
  IntroPiece(
    left: 72,
    top: 66,
    width: 200,
    depth: 120,
    child: WalletMark(width: 200),
  ),
];

Widget _amount(BuildContext context, double amount) => Text(
  AppFormatters.wholeCurrency(amount),
  style: Theme.of(context).textTheme.titleSmall
      ?.copyWith(fontFeatures: AppTheme.tabularFigures),
);

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.1),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.category,
    required this.title,
    required this.detail,
    required this.trailing,
  });

  final String category;
  final String title;
  final String detail;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = ExpenseCategories.fromKey(category);
    return Row(
      children: [
        _IconTile(icon: meta.icon, color: meta.color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.semanticColors.mutedText,
                ),
              ),
            ],
          ),
        ),
        trailing,
      ],
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Icon(icon, size: 21, color: color),
  );
}
