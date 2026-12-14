import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/features/electro_garage.dart';

void main() {
  test('prices match electrogarage.az', () {
    final prices = {for (final p in egProducts) p.id: p.price};
    expect(prices, {
      'tc-max': 7500,
      'tc-wanderer': 6500,
      'ts-street-hunter': 6500,
      'tc': 3900,
      'tsx': 3900,
    });
  });

  test('every product image and the logo exist', () {
    for (final f in [egLogo, for (final p in egProducts) ...p.images]) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
  });

  test('sorting', () {
    expect(sortedEgProducts('cheap').first.price, 3900);
    expect(sortedEgProducts('exp').first.id, 'tc-max');
    expect(sortedEgProducts('pop').map((p) => p.id), egProducts.map((p) => p.id));
  });

  test('spec labels and values are translated in all languages', () {
    for (final lang in ['az', 'ru', 'en']) {
      final l = L10n(lang);
      for (final p in egProducts) {
        for (final (key, value) in p.specs) {
          expect(l.t(key), isNot(key), reason: '$lang/$key');
          expect(value(l), isNot(contains('{')), reason: '$lang/$key');
        }
      }
    }
  });

  test('WhatsApp link goes to the shop with the product named', () {
    final u = egWhatsAppUri(const L10n('az'), egProducts.first);
    expect(u.host, 'wa.me');
    expect(u.path, '/${EgContacts.whatsapp}');
    expect(u.queryParameters['text'], contains('Super Soco TC MAX'));
  });
}
