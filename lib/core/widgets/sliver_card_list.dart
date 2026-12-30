import 'package:material_ui/material_ui.dart';

/// A [Card] of divided rows that only builds the rows on screen.
class SliverCardList extends StatelessWidget {
  const SliverCardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  static const _radius = Radius.circular(20);

  @override
  Widget build(BuildContext context) {
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: const BorderRadius.all(_radius),
      ),
      sliver: SliverList.builder(
        itemCount: itemCount,
        itemBuilder: (context, index) => Material(
          type: MaterialType.transparency,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.vertical(
            top: index == 0 ? _radius : Radius.zero,
            bottom: index == itemCount - 1 ? _radius : Radius.zero,
          ),
          child: Column(
            children: [
              if (index > 0) const Divider(height: 1),
              itemBuilder(context, index),
            ],
          ),
        ),
      ),
    );
  }
}
