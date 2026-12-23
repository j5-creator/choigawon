import 'package:flutter_test/flutter_test.dart';
import 'package:choigawon/services/price_api.dart';

void main() {
  Map<String, dynamic> offer({
    int price = 100000,
    int shipping = 3000,
    int totalPrice = 103000,
    String productUrl = 'https://shop.example/product/1',
  }) => {
        'id': 'item-1',
        'title': '테스트 상품',
        'model': 'MODEL-1',
        'price': price,
        'shipping': shipping,
        'totalPrice': totalPrice,
        'merchant': '테스트 판매처',
        'productUrl': productUrl,
        'source': '테스트 제공처',
        'updatedAt': '2026-12-24T00:00:00Z',
      };

  test('배송비 포함 합계가 일치하는 상품을 읽는다', () {
    final item = PriceOffer.fromJson(offer());
    expect(item.totalPrice, 103000);
    expect(item.productUrl.scheme, 'https');
  });

  test('배송비 합계가 틀리면 거부한다', () {
    expect(
      () => PriceOffer.fromJson(offer(totalPrice: 100000)),
      throwsFormatException,
    );
  });

  test('HTTP 상품 링크는 거부한다', () {
    expect(
      () => PriceOffer.fromJson(offer(productUrl: 'http://shop.example/1')),
      throwsFormatException,
    );
  });
}
