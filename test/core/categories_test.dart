import 'package:flutter_finance_tracker/core/constants/categories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('ExpenseCategories', () {
    test('Yeme-İçme uses balanced warm pastel coral-orange tone', () {
      final meta = ExpenseCategories.fromKey('Yeme-İçme');
      expect(meta.color, const Color(0xFFFF8A65));
      expect(meta.icon, Icons.restaurant_rounded);
    });
  });

  group('SubscriptionCategories.resolve', () {
    test('resolves Spotify when category is other', () {
      final meta = SubscriptionCategories.resolve(
        category: 'other',
        serviceName: 'Spotify',
      );
      expect(meta.key, 'Medya & Eğlence');
      expect(meta.icon, Icons.music_note_rounded);
      expect(meta.color, const Color(0xFF1DB954));
    });

    test('resolves Amazon Prime when category is Diğer', () {
      final meta = SubscriptionCategories.resolve(
        category: 'Diğer',
        serviceName: 'Amazon Prime',
      );
      expect(meta.key, 'Medya & Eğlence');
      expect(meta.icon, Icons.play_circle_outline_rounded);
    });

    test('resolves Google AI Pro when category is other', () {
      final meta = SubscriptionCategories.resolve(
        category: 'other',
        serviceName: 'Google AI Pro',
      );
      expect(meta.key, 'Yapay Zeka (AI)');
      expect(meta.icon, Icons.smart_toy_rounded);
    });

    test('falls back to Diğer for unknown category and service', () {
      final meta = SubscriptionCategories.resolve(
        category: 'other',
        serviceName: 'Bilinmeyen Servis XYZ',
      );
      expect(meta.key, 'other');
      expect(meta.label, 'Diğer');
    });
  });
}
