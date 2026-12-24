import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:choigawon/price_comparison_page.dart';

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
}
