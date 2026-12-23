import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:choigawon/services/price_api.dart';

void main() {
  Map<String, dynamic> offer({
    int price = 100000,
    int? shipping = 3000,
    int? totalPrice = 103000,
    bool shippingKnown = true,
    String productUrl = 'https://shop.example/product/1',
  }) => {
        'id': 'item-1',
        'title': '테스트 상품',
        'model': 'MODEL-1',
        'price': price,
        'shipping': shipping,
        'totalPrice': totalPrice,
        'shippingKnown': shippingKnown,
        'merchant': '테스트 판매처',
        'productUrl': productUrl,
        'source': '테스트 제공처',
        'updatedAt': '2026-12-24T00:00:00Z',
        'imageUrl': 'https://thumbnail.coupangcdn.com/test.jpg',
      };


  test('관심상품 저장용 직렬화 후 가격 정보가 보존된다', () {
    final original = PriceOffer.fromJson(offer());
    final restored = PriceOffer.fromJson(original.toJson());
    expect(restored.id, original.id);
    expect(restored.price, original.price);
    expect(restored.shipping, original.shipping);
    expect(restored.totalPrice, original.totalPrice);
    expect(restored.productUrl, original.productUrl);
    expect(restored.updatedAt, original.updatedAt);
  });



  test('최저가ON Worker health 응답을 정상 연결로 판정한다', () async {
    final api = PriceApi(
      baseUrl: '',
      client: MockClient((request) async {
        expect(request.url.toString(), 'https://api.example.workers.dev/health');
        return http.Response(
          '{"status":"ok","service":"choigawon-api","version":7,"providerConfigured":true}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      api.checkHealth(baseUrl: 'https://api.example.workers.dev'),
      completes,
    );
    api.close();
  });

  test('다른 서비스의 health 응답은 정상 연결로 인정하지 않는다', () async {
    final api = PriceApi(
      baseUrl: '',
      client: MockClient((_) async => http.Response(
        '{"status":"ok","service":"other-api"}',
        200,
      )),
    );
    await expectLater(
      api.checkHealth(baseUrl: 'https://api.example.workers.dev'),
      throwsA(isA<PriceSearchException>()),
    );
    api.close();
  });

  test('설정하지 않은 서버 주소에서는 실제 조회를 시도하지 않는다', () async {
    final api = PriceApi(baseUrl: '');
    await expectLater(
      api.search('wireless headphones'),
      throwsA(isA<PriceSearchException>()),
    );
    api.close();
  });

  test('HTTPS Worker 주소를 설정할 수 있다', () {
    final api = PriceApi(baseUrl: '');
    api.setBaseUrl('https://choigawon-api.example.workers.dev');
    expect(api.isConfigured, isTrue);
    api.close();
  });

  test('HTTP 또는 호스트가 없는 API 주소는 거부한다', () {
    final api = PriceApi(baseUrl: '');
    expect(() => api.setBaseUrl('http://example.com'), throwsFormatException);
    expect(() => api.setBaseUrl('https:///missing-host'), throwsFormatException);
    expect(api.isConfigured, isFalse);
    api.close();
  });

  test('허용된 쿠팡 CDN 이미지 주소를 읽는다', () {
    final item = PriceOffer.fromJson(offer());
    expect(item.imageUrl?.host, 'thumbnail.coupangcdn.com');
  });

  test('외부 이미지 호스트는 표시하지 않는다', () {
    final data = offer()..['imageUrl'] = 'https://coupangcdn.com.attacker.example/fake.jpg';
    final item = PriceOffer.fromJson(data);
    expect(item.imageUrl, isNull);
  });

  test('배송비 포함 합계가 일치하는 상품을 읽는다', () {
    final item = PriceOffer.fromJson(offer());
    expect(item.totalPrice, 103000);
    expect(item.shippingKnown, isTrue);
    expect(item.productUrl.scheme, 'https');
  });

  test('배송비 합계가 틀리면 거부한다', () {
    expect(
      () => PriceOffer.fromJson(offer(totalPrice: 100000)),
      throwsFormatException,
    );
  });

  test('배송비를 모르면 총액을 계산하지 않는다', () {
    final item = PriceOffer.fromJson(
      offer(shipping: null, totalPrice: null, shippingKnown: false),
    );
    expect(item.shipping, isNull);
    expect(item.totalPrice, isNull);
    expect(item.shippingKnown, isFalse);
  });

  test('배송비 미확인인데 임의의 총액이 있으면 거부한다', () {
    expect(
      () => PriceOffer.fromJson(
        offer(shipping: null, totalPrice: 100000, shippingKnown: false),
      ),
      throwsFormatException,
    );
  });

  test('HTTP 상품 링크는 거부한다', () {
    expect(
      () => PriceOffer.fromJson(offer(productUrl: 'http://shop.example/1')),
      throwsFormatException,
    );
  });
  test('health check distinguishes a live server from missing provider credentials', () async {
    final api = PriceApi(
      baseUrl: '',
      client: MockClient((_) async => http.Response(
        '{"status":"ok","service":"choigawon-api","version":7,"providerConfigured":false}',
        200,
      )),
    );
    await expectLater(
      api.checkHealth(baseUrl: 'https://api.example.workers.dev'),
      throwsA(isA<PriceSearchException>().having(
        (error) => error.message,
        'message',
        contains('상품검색 제휴 데이터 제공처'),
      )),
    );
    api.close();
  });

}
