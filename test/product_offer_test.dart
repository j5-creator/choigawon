import 'package:flutter_test/flutter_test.dart';
import 'package:choigawon/product_offer.dart';

void main() {
  final now = DateTime.utc(2026, 12, 24);

  group('ProductOffer', () {
    test('includes shipping fee in comparable total price', () {
      final offer = ProductOffer(
        id: 'a',
        productName: '테스트 상품',
        mallName: '판매처 A',
        price: 10000,
        shippingFee: 2500,
        productUrl: Uri(scheme: 'https', host: 'example.com'),
        fetchedAt: DateTime.utc(2026, 12, 24),
      );

      expect(offer.totalPrice, 12500);
    });

    test('sorts by total price rather than item price', () {
      final offers = [
        ProductOffer(
          id: 'free-shipping',
          productName: '상품',
          mallName: 'A',
          price: 11000,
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
  });
}
