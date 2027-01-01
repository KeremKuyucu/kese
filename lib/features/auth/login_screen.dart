import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/app_haptics.dart';
import '../privacy/privacy_sheet.dart';
import 'auth_providers.dart';
import 'widgets/brand_marks.dart';
import 'widgets/intro_art.dart';

typedef _IntroPage = ({
  String title,
  String text,
  List<IntroPiece> Function(BuildContext context) art,
});

const List<_IntroPage> _pages = [
  (
    title: 'Paran nereye gidiyor,\nartık belli',
    text:
        'Harcamalarını, gelirlerini, aboneliklerini ve bütçelerini '
        'tek yerde takip et.',
    art: overviewArt,
  ),
  (
    title: 'Ekstreni seç, Kese okusun',
    text:
        'İş Bankası, Enpara ve Papara hareketlerini kategorilere ayırır. '
        'Dosyan telefonunda okunur, hiçbir yere gönderilmez.',
    art: statementArt,
  ),
  (
    title: 'Zam mı geldi,\nçok mu harcadın?',
    text:
        'Geçmiş harcamalarını bugünün parasıyla karşılaştırır, '
        'farkın nereden geldiğini gösterir.',
    art: inflationArt,
  ),
  (
    title: 'Kese\'ye hoş geldin',
    text:
        'Google hesabınla giriş yap, kayıtların yedeklensin. Telefonunu '
        'değiştirsen de kaybolmaz, internet yokken de çalışır.',
    art: walletArt,
  ),
];

/// Short introduction that ends with signing in. Once its end was reached,
/// it opens at the sign-in page; the others stay a swipe away.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  static const String introSeenKey = 'intro_seen';

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static final int _last = _pages.length - 1;

  late final int _first;
  late final PageController _controller;
  late final ValueNotifier<double> _position;
  late int _page;

  @override
  void initState() {
    super.initState();
    final seen = ref
        .read(sharedPreferencesProvider)
        ?.getBool(LoginScreen.introSeenKey);
    _first = (seen ?? false) ? _last : 0;
    _page = _first;
    _position = ValueNotifier(_first.toDouble());
    _controller = PageController(
      initialPage: _first,
    )..addListener(() => _position.value = _controller.page ?? _position.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    _position.dispose();
    super.dispose();
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    if (page == _last) {
      ref
          .read(sharedPreferencesProvider)
          ?.setBool(LoginScreen.introSeenKey, true);
    }
  }

  void _goTo(int page) {
    AppHaptics.light();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
      return;
    }
    _controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: _page == 0 || _page == _first,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _goTo(_page - 1);
        },
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // The text comes first; the picture takes what is left.
                      final textHeight = MediaQuery.textScalerOf(context)
                          .scale(220);
                      final artHeight = math.max(
                        150.0,
                        math.min(
                          constraints.maxHeight - textHeight,
                          constraints.maxHeight * 0.68,
                        ),
                      );
                      return Stack(
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 0,
                            height: artHeight,
                            child: CustomPaint(
                              painter: SpendingLinePainter(
                                page: _position,
                                line: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          PageView.builder(
                            controller: _controller,
                            onPageChanged: _onPageChanged,
                            itemCount: _pages.length,
                            itemBuilder: (context, index) => _IntroPageView(
                              page: _pages[index],
                              artHeight: artHeight,
                              art: IntroArt(
                                index: index,
                                page: _position,
                                children: _pages[index].art(context),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                _BottomBar(
                  position: _position,
                  onNext: _page < _last ? () => _goTo(_page + 1) : null,
                  onSkip: () => _goTo(_last),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IntroPageView extends StatelessWidget {
  const _IntroPageView({
    required this.page,
    required this.artHeight,
    required this.art,
  });

  final _IntroPage page;
  final double artHeight;
  final Widget art;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: Column(
        children: [
          SizedBox(
            height: artHeight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Center(child: art),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      page.title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    page.text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: context.semanticColors.mutedText,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Page dots and buttons. The main button keeps its place on every page.
class _BottomBar extends ConsumerWidget {
  const _BottomBar({
    required this.position,
    required this.onNext,
    required this.onSkip,
  });

  final ValueNotifier<double> position;

  /// Null on the sign-in page.
  final VoidCallback? onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = context.semanticColors;
    final auth = ref.watch(authControllerProvider);
    final isSignIn = onNext == null;
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isSignIn && auth.errorMessage != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    auth.errorMessage!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: semantic.expense,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _PageDots(position: position),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: auth.isLoading
                    ? null
                    : onNext ??
                          () {
                            AppHaptics.light();
                            ref
                                .read(authControllerProvider.notifier)
                                .signInWithGoogle();
                          },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  // Google's button is white or near black, never tinted.
                  backgroundColor: isSignIn
                      ? (isDark ? Colors.white : const Color(0xFF131314))
                      : (isDark ? scheme.primaryContainer : scheme.primary),
                  foregroundColor: isSignIn
                      ? (isDark ? const Color(0xFF1F1F1F) : Colors.white)
                      : (isDark ? scheme.onPrimaryContainer : scheme.onPrimary),
                  textStyle: theme.textTheme.titleMedium,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (auth.isLoading)
                      const Padding(
                        padding: EdgeInsets.only(right: 12),
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      )
                    else if (isSignIn)
                      const Padding(
                        padding: EdgeInsets.only(right: 12),
                        child: GoogleMark(),
                      ),
                    Flexible(
                      child: Text(
                        !isSignIn
                            ? 'Devam'
                            : auth.isLoading
                            ? 'Google açılıyor...'
                            : 'Google ile Giriş Yap',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: isSignIn
                      ? () => showPrivacySheet(context)
                      : onSkip,
                  style: TextButton.styleFrom(
                    foregroundColor: semantic.mutedText,
                    minimumSize: const Size(88, 48),
                  ),
                  child: Text(isSignIn ? 'Gizlilik' : 'Atla'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.position});

  final ValueNotifier<double> position;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: ValueListenableBuilder(
        valueListenable: position,
        builder: (_, value, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _pages.length; i++)
              () {
                final near = math.max(0.0, 1 - (value - i).abs());
                return Container(
                  width: 8 + 16 * near,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: Color.lerp(
                      scheme.outlineVariant,
                      scheme.primary,
                      near,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }(),
          ],
        ),
      ),
    );
  }
}
