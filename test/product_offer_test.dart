import 'package:flutter_test/flutter_test.dart';
import 'package:choigawon/product_offer.dart';

void main() {
  final now = DateTime.utc(2026, 12, 24);

  group('ProductOffer', () {
    test('includes a confirmed shipping fee in comparable total price', () {
      final offer = ProductOffer(
        id: 'a',
        productName: '테스트 상품',
        mallName: '판매처 A',
        price: 10000,
        shippingFee: 2500,
        productUrl: Uri(scheme: 'https', host: 'example.com'),
        fetchedAt: now,
      );

      expect(offer.totalPrice, 12500);
    });

    test('keeps total price unknown when shipping fee is not supplied', () {
      final offer = ProductOffer(
        id: 'unknown-shipping',
        productName: '테스트 상품',
        mallName: '판매처 A',
        price: 9000,
        productUrl: Uri(scheme: 'https', host: 'example.com'),
        fetchedAt: now,
      );

      expect(offer.shippingFee, isNull);
      expect(offer.totalPrice, isNull);
    });

    test('sorts by total price rather than item price', () {
      final offers = [
        ProductOffer(
          id: 'free-shipping',
          productName: '상품',
          mallName: 'A',
          price: 11000,
          shippingFee: 0,
          productUrl: Uri(scheme: 'https', host: 'a.example'),
          fetchedAt: now,
        ),
        ProductOffer(
          id: 'shipping',
          productName: '상품',
          mallName: 'B',
          price: 9000,
          shippingFee: 3000,
          productUrl: Uri(scheme: 'https', host: 'b.example'),
          fetchedAt: now,
        ),
      ];

      final sorted = sortOffers(offers, OfferSortOrder.lowestTotalPrice);
      expect(sorted.map((offer) => offer.id).toList(),
          ['free-shipping', 'shipping']);
    });

    test('puts offers with unconfirmed shipping after confirmed totals', () {
      final offers = [
        ProductOffer(
          id: 'unknown',
          productName: '상품',
          mallName: 'A',
          price: 1000,
          productUrl: Uri(scheme: 'https', host: 'a.example'),
          fetchedAt: now,
        ),
        ProductOffer(
          id: 'confirmed',
          productName: '상품',
          mallName: 'B',
          price: 1200,
          shippingFee: 0,
          productUrl: Uri(scheme: 'https', host: 'b.example'),
          fetchedAt: now,
        ),
      ];

      final sorted = sortOffers(offers, OfferSortOrder.lowestTotalPrice);
      expect(sorted.map((offer) => offer.id).toList(),
          ['confirmed', 'unknown']);
    });
  });
}
