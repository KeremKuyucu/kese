import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/app_haptics.dart';

/// Metadata-stripped PNG output from the on-device visual redaction tool.
class RedactedImageResult {
  const RedactedImageResult({
    required this.pngBytes,
    required this.redactedRegionsCount,
  });

  final Uint8List pngBytes;
  final int redactedRegionsCount;
}

/// Full-screen on-device blackout editor that draws solid black rectangles
/// over sensitive fields and re-encodes to PNG (stripping EXIF/XMP/IPTC).
Future<RedactedImageResult?> showImageRedactorDialog(
  BuildContext context,
  Uint8List sourceBytes,
) {
  return Navigator.of(context, rootNavigator: true).push<RedactedImageResult>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ImageRedactorPage(sourceBytes: sourceBytes),
    ),
  );
}

class _ImageRedactorPage extends StatefulWidget {
  const _ImageRedactorPage({required this.sourceBytes});

  final Uint8List sourceBytes;

  @override
  State<_ImageRedactorPage> createState() => _ImageRedactorPageState();
}

class _ImageRedactorPageState extends State<_ImageRedactorPage> {
  ui.Image? _decodedImage;
  String? _loadError;
  bool _exporting = false;

  /// Blackout rectangles stored in normalized `[0..1]` image coordinates.
  final List<Rect> _rects = [];
  Offset? _dragStartNorm;
  Offset? _dragCurrentNorm;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _decodedImage?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromList(widget.sourceBytes, completer.complete);
      final image = await completer.future;
      if (mounted) {
        setState(() => _decodedImage = image);
      } else {
        image.dispose();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _loadError = 'Görsel açılamadı: $error');
      }
    }
  }

  Offset _toNormalized(Offset local, Size size) {
    final x = (local.dx / size.width).clamp(0.0, 1.0);
    final y = (local.dy / size.height).clamp(0.0, 1.0);
    return Offset(x, y);
  }

  Rect? get _activeDragRect {
    final start = _dragStartNorm;
    final current = _dragCurrentNorm;
    if (start == null || current == null) {
      return null;
    }
    return Rect.fromPoints(start, current);
  }

  Future<void> _confirmAndExport() async {
    final image = _decodedImage;
    if (image == null || _exporting) {
      return;
    }
    AppHaptics.medium();
    setState(() => _exporting = true);

    try {
      final width = image.width.toDouble();
      final height = image.height.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));

      canvas.drawImage(image, Offset.zero, Paint());

      final blackPaint = Paint()
        ..color = Colors.black
        ..style = PaintingStyle.fill;
      for (final normRect in _rects) {
        canvas.drawRect(
          Rect.fromLTRB(
            normRect.left * width,
            normRect.top * height,
            normRect.right * width,
            normRect.bottom * height,
          ),
          blackPaint,
        );
      }

      final picture = recorder.endRecording();
      final outputImage = await picture.toImage(image.width, image.height);
      final byteData = await outputImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      outputImage.dispose();

      if (byteData == null) {
        throw StateError('PNG dönüştürme başarısız oldu.');
      }

      if (mounted) {
        Navigator.of(context).pop(
          RedactedImageResult(
            pngBytes: byteData.buffer.asUint8List(),
            redactedRegionsCount: _rects.length,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _exporting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Görsel hazırlanamadı: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final image = _decodedImage;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kişisel Bilgileri Karart'),
        actions: [
          IconButton(
            tooltip: 'Geri Al',
            onPressed: _rects.isEmpty || _exporting
                ? null
                : () {
                    AppHaptics.light();
                    setState(() => _rects.removeLast());
                  },
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Temizle',
            onPressed: _rects.isEmpty || _exporting
                ? null
                : () {
                    AppHaptics.heavy();
                    setState(_rects.clear);
                  },
            icon: const Icon(Icons.layers_clear_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.privacy_tip_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Ad, IBAN, kart no gibi alanları parmağınızla sürükleyip karartın. EXIF verileri otomatik silinir.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: _loadError != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_loadError!, textAlign: TextAlign.center),
                    )
                  : image == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: AspectRatio(
                        aspectRatio: image.width / image.height,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final renderSize = Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );
                            return GestureDetector(
                              onPanStart: (details) {
                                final pos = _toNormalized(
                                  details.localPosition,
                                  renderSize,
                                );
                                setState(() {
                                  _dragStartNorm = pos;
                                  _dragCurrentNorm = pos;
                                });
                              },
                              onPanUpdate: (details) {
                                setState(() {
                                  _dragCurrentNorm = _toNormalized(
                                    details.localPosition,
                                    renderSize,
                                  );
                                });
                              },
                              onPanEnd: (_) {
                                final rect = _activeDragRect;
                                setState(() {
                                  if (rect != null &&
                                      rect.width > 0.015 &&
                                      rect.height > 0.015) {
                                    _rects.add(rect);
                                  }
                                  _dragStartNorm = null;
                                  _dragCurrentNorm = null;
                                });
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: CustomPaint(
                                  painter: _RedactorPainter(
                                    image: image,
                                    rects: _rects,
                                    previewRect: _activeDragRect,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_rects.length} alan karartıldı',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: image == null || _exporting
                        ? null
                        : _confirmAndExport,
                    icon: _exporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(
                      _exporting ? 'Hazırlanıyor...' : 'Onayla & Devam Et',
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

class _RedactorPainter extends CustomPainter {
  _RedactorPainter({
    required this.image,
    required this.rects,
    this.previewRect,
  });

  final ui.Image image;
  final List<Rect> rects;
  final Rect? previewRect;

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dst = Offset.zero & size;
    canvas.drawImageRect(image, src, dst, Paint());

    final fillPaint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;
    for (final norm in rects) {
      canvas.drawRect(
        Rect.fromLTRB(
          norm.left * size.width,
          norm.top * size.height,
          norm.right * size.width,
          norm.bottom * size.height,
        ),
        fillPaint,
      );
    }

    final preview = previewRect;
    if (preview != null) {
      final scaled = Rect.fromLTRB(
        preview.left * size.width,
        preview.top * size.height,
        preview.right * size.width,
        preview.bottom * size.height,
      );
      canvas.drawRect(scaled, fillPaint);
      canvas.drawRect(
        scaled,
        Paint()
          ..color = Colors.white70
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RedactorPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.rects.length != rects.length ||
        oldDelegate.previewRect != previewRect;
  }
}
