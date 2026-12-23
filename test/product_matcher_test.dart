import 'package:flutter_test/flutter_test.dart';
import 'package:choigawon/services/price_api.dart';
import 'package:choigawon/services/product_matcher.dart';

PriceOffer offer({
  required String id,
  required String title,
  String model = '',
  int price = 100000,
  int? shipping = 0,
  int? total,
}) {
  return PriceOffer(
    id: id,
    title: title,
    model: model,
    price: price,
    shipping: shipping,
    totalPrice: total ?? (shipping == null ? null : price + shipping),
    merchant: '판매처',
    productUrl: Uri.parse('https://www.coupang.com/item/$id'),
    affiliateUrl: null,
    isAffiliateLink: false,
    source: 'test',
    updatedAt: DateTime.utc(2026, 12, 24),
    shippingKnown: shipping != null,
    imageUrl: null,
  );
}

void main() {
  const matcher = ProductMatcher();

  test('groups offers with same exact model and recognized same options', () {
    final offers = [
      offer(id: 'a', title: '브랜드 헤드폰 WH-1000XM6 블랙', model: 'WH-1000XM6', price: 300000),
      offer(id: 'b', title: 'WH1000XM6 Black 정품', model: 'WH1000XM6', price: 280000),
    ];

    final groups = matcher.groupExactMatches(offers);
    expect(groups, hasLength(1));
    expect(groups.single.offers, hasLength(2));
    expect(groups.single.lowestOffer!.id, 'b');
  });

  test('does not mix different model numbers', () {
    final offers = [
      offer(id: 'a', title: '헤드폰 WH-1000XM5', model: 'WH-1000XM5'),
      offer(id: 'b', title: '헤드폰 WH-1000XM6', model: 'WH-1000XM6'),
    ];

    expect(matcher.groupExactMatches(offers), hasLength(2));
  });

  test('does not mix recognized different colors or capacities', () {
    final offers = [
      offer(id: 'a', title: 'Phone SM-S999 256GB 블랙'),
      offer(id: 'b', title: 'Phone SM-S999 512GB 블랙'),
      offer(id: 'c', title: 'Phone SM-S999 256GB 화이트'),
    ];

    expect(matcher.groupExactMatches(offers), hasLength(3));
  });

  test('unknown model cannot be matched by similar marketing title', () {
    final offers = [
      offer(id: 'a', title: '프리미엄 무선 헤드폰 최신형'),
      offer(id: 'b', title: '프리미엄 무선 헤드폰 최신형 할인'),
    ];

    expect(matcher.groupExactMatches(offers), isEmpty);
  });

  test('unknown shipping is never ranked as a confirmed lowest price', () {
    final offers = [
      offer(id: 'a', title: 'Headphone WH-1000XM6', model: 'WH-1000XM6',
          price: 90000, shipping: null, total: null),
      offer(id: 'b', title: 'Headphone WH-1000XM6', model: 'WH-1000XM6',
          price: 95000, shipping: 0, total: 95000),
    ];

    final group = matcher.groupExactMatches(offers).single;
    expect(group.lowestOffer!.id, 'b');
    expect(group.shippingUnknownOffers.single.id, 'a');
  });
}
