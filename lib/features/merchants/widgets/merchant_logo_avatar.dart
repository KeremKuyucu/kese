import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../config/brand_logo_config.dart';
import '../../../core/constants/categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/merchant_normalizer.dart';
import '../../../domain/models/merchant_logo.dart';
import '../merchant_logo_providers.dart';

/// Displays an automatically resolved merchant logo with offline caching,
/// secondary favicon fallback, monogram avatar for named local shops, and
/// category icon fallback for generic expenses.
class MerchantLogoAvatar extends ConsumerWidget {
  const MerchantLogoAvatar({
    super.key,
    required this.description,
    required this.category,
    this.fallbackMeta,
    this.size = 42.0,
    this.borderRadius = 12.0,
    this.domainHint,
    this.logoUrlHint,
    this.isPerson = false,
    this.isTyping = false,
  });

  final String description;
  final String category;

  /// Optional pre-resolved category icon/color metadata used for fallback
  /// (for example from `SubscriptionCategories.resolve`).
  final CategoryMeta? fallbackMeta;
  final double size;
  final double borderRadius;
  final String? domainHint;
  final String? logoUrlHint;

  /// Whether [description] is somebody's name. It is not looked up then.
  final bool isPerson;

  /// Whether [description] is still being typed. It is looked up when it is
  /// complete, so that parts of it are neither sent nor remembered.
  final bool isTyping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isPerson || isTyping) {

      return _buildFallback(context);
    }
    final semantic = context.semanticColors;
    final clientId = ref.watch(brandfetchClientIdProvider);
    final networkEnabled = ref.watch(brandLogoNetworkImagesEnabledProvider);
    final service = ref.watch(merchantLogoServiceProvider);

    final fallback = _buildFallback(context);

    String? primaryUrl = logoUrlHint?.trim();
    if (primaryUrl != null && primaryUrl.isEmpty) {
      primaryUrl = null;
    }
    String? fallbackUrl;

    final sanitizedHintDomain = MerchantNormalizer.sanitizeDomain(domainHint);
    if (sanitizedHintDomain != null) {
      primaryUrl ??= BrandLogoConfig.hasClientId(clientId)
          ? BrandLogoConfig.brandfetchLogoUrl(
              sanitizedHintDomain,
              clientId: clientId,
            )
          : BrandLogoConfig.googleFaviconUrl(sanitizedHintDomain);
      fallbackUrl = BrandLogoConfig.googleFaviconUrl(sanitizedHintDomain);
    }

    if (primaryUrl == null) {
      final syncHit = service.resolveSync(
        description,
        domainHint: domainHint,
      );
      MerchantLogo? resolved = syncHit;
      if (resolved == null) {
        final key = MerchantLookupKey(
          description: description,
          domainHint: domainHint,
        );
        resolved = ref.watch(merchantLogoProvider(key)).value;
      }
      if (resolved != null && !resolved.notFound) {
        primaryUrl = resolved.resolvePrimaryUrl(clientId: clientId);
        fallbackUrl = resolved.resolveFallbackUrl(clientId: clientId);
      }
    }

    if (primaryUrl == null || !networkEnabled) {
      return fallback;
    }

    final Widget secondaryWidget =
        (fallbackUrl != null && fallbackUrl != primaryUrl)
        ? CachedNetworkImage(
            imageUrl: fallbackUrl,
            fit: BoxFit.contain,
            fadeInDuration: const Duration(milliseconds: 120),
            placeholder: (_, _) => fallback,
            errorWidget: (_, _, _) => fallback,
          )
        : fallback;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFC),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: semantic.cardBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(size * 0.12),
        child: CachedNetworkImage(
          imageUrl: primaryUrl,
          fit: BoxFit.contain,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => secondaryWidget,
        ),
      ),
    );
  }

  Widget _buildFallback(BuildContext context) {
    final meta = fallbackMeta ?? ExpenseCategories.fromKey(category);
    final normalized = MerchantNormalizer.normalize(description);

    if (!normalized.isGenericTerm && normalized.initials.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: meta.color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: meta.color.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        // Use CustomPainter (not Text) so tests querying the first Text widget
        // inside ExpenseTile continue to match expense.description.
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: _MonogramPainter(
              initials: normalized.initials,
              color: meta.color,
              fontSize: size * 0.36,
            ),
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: meta.color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(meta.icon, color: meta.color, size: size * 0.5),
    );
  }
}

class _MonogramPainter extends CustomPainter {
  const _MonogramPainter({
    required this.initials,
    required this.color,
    required this.fontSize,
  });

  final String initials;
  final Color color;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: initials,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final offset = Offset(
      (size.width - textPainter.width) / 2,
      (size.height - textPainter.height) / 2,
    );
    textPainter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_MonogramPainter oldDelegate) {
    return oldDelegate.initials != initials ||
        oldDelegate.color != color ||
        oldDelegate.fontSize != fontSize;
  }
}
