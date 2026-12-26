import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:choigawon/price_comparison_page.dart';
import 'package:choigawon/product_offer.dart';

void main() {
  testWidgets('shows honest empty state when no verified offers exist',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PriceComparisonPage()),
    );

    expect(find.text('실시간 가격 데이터 연결 준비 중'), findsOneWidget);
    expect(find.textContaining('가짜 가격이나 확인되지 않은 최저가'), findsOneWidget);
    expect(find.text('확인된 판매처 0곳'), findsNothing);
  });

  testWidgets('carries the searched product into the comparison screen',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PriceComparisonPage(searchQuery: '갤럭시 버즈3 프로'),
      ),
    );

    expect(find.textContaining('갤럭시 버즈3 프로'), findsOneWidget);
  });

  testWidgets('shows a seller action for a verified offer', (tester) async {
    final offer = ProductOffer(
      id: 'offer-1',
      productName: '테스트 상품',
      mallName: '테스트 판매처',
      price: 10000,
      shippingFee: 2500,
      productUrl: Uri.parse('https://example.com/product'),
      affiliateUrl: Uri.parse('https://example.com/affiliate'),
      fetchedAt: DateTime.utc(2026, 12, 26),
    );

    await tester.pumpWidget(
      MaterialApp(home: PriceComparisonPage(offers: [offer])),
    );

    expect(find.text('확인된 판매처 1곳'), findsOneWidget);
    expect(find.text('12,500원'), findsNothing);
    expect(find.text('12,500원'), findsOneWidget);
    expect(find.text('제휴 링크로 구매하기'), findsOneWidget);
    expect(find.textContaining('수수료를 받을 수 있습니다'), findsOneWidget);
  });

  testWidgets('does not present an unconfirmed shipping fee as free',
      (tester) async {
    final offer = ProductOffer(
      id: 'offer-unknown-shipping',
      productName: '배송비 미확인 상품',
      mallName: '테스트 판매처',
      price: 9000,
      productUrl: Uri.parse('https://example.com/product'),
      fetchedAt: DateTime.utc(2026, 12, 26),
    );

    await tester.pumpWidget(
      MaterialApp(home: PriceComparisonPage(offers: [offer])),
    );

    expect(find.text('총액 계산 불가'), findsOneWidget);
    expect(find.textContaining('배송비 확인 필요'), findsOneWidget);
    expect(find.text('9000원'), findsNothing);
  });
}
