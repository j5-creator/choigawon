import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:choigawon/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('최저가ON 검색 화면이 표시된다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    expect(find.text('최저가ON'), findsOneWidget);
    expect(find.text('진짜 최저가부터 확인하세요.'), findsOneWidget);
    expect(find.text('상품명 또는 정확한 모델명 검색'), findsOneWidget);
    expect(find.text('최저가ON은 제휴 링크를 통해 구매가 발생하면 일정액의 수수료를 제공받을 수 있습니다.'), findsOneWidget);
  });

  testWidgets('최근 검색어를 저장하고 다시 선택할 수 있다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), '블루투스 이어폰');
    await tester.tap(find.text('실제 가격 조회'));
    await tester.pumpAndSettle();

    expect(find.text('최근 검색'), findsOneWidget);
    expect(find.text('블루투스 이어폰'), findsNWidgets(2));
    expect(find.byType(ActionChip), findsOneWidget);
    expect(find.text('기록 삭제'), findsOneWidget);

    await tester.tap(find.text('기록 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('최근 검색'), findsNothing);
  });


  testWidgets('키보드 검색 액션으로 실제 가격 조회를 실행한다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), '무선 헤드폰');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('실제 가격 검색 서버가 아직 연결되지 않았습니다.'), findsOneWidget);
    expect(find.text('무선 헤드폰'), findsNWidgets(2));
  });


  testWidgets('저장한 실시간 관심상품을 다시 열고 해제할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'live_favorite_offers': [
        jsonEncode({
          'id': 'saved-1',
          'title': 'MODEL-SAVED 무선 헤드폰',
          'model': 'MODEL-SAVED',
          'price': 50000,
          'shipping': 0,
          'totalPrice': 50000,
          'shippingKnown': true,
          'merchant': '테스트 판매처',
          'productUrl': 'https://shop.example/saved-1',
          'affiliateUrl': null,
          'isAffiliateLink': false,
          'source': '테스트 제공처',
          'updatedAt': '2026-12-24T00:00:00Z',
          'imageUrl': null,
        }),
      ],
    });

    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('관심상품'));
    await tester.pumpAndSettle();

    expect(find.text('저장한 실시간 관심상품'), findsOneWidget);
    expect(find.text('MODEL-SAVED 무선 헤드폰'), findsOneWidget);

    final removeFavorite = find.byKey(const ValueKey('live-favorite-saved-1'));
    await tester.ensureVisible(removeFavorite);
    await tester.pumpAndSettle();
    await tester.tap(removeFavorite, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('저장한 실시간 관심상품이 없습니다.'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('live_favorite_offers'), isEmpty);
  });


  testWidgets('가격 조회 Worker 주소를 앱에서 저장할 수 있다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('가격 조회 서버 설정'));
    await tester.pumpAndSettle();

    final endpointField = find.byWidgetPredicate(
      (widget) => widget is TextField &&
          widget.decoration?.labelText == 'HTTPS Worker 주소',
    );
    await tester.enterText(
      endpointField,
      'https://choigawon-api.example.workers.dev',
    );
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('api_base_url'),
      'https://choigawon-api.example.workers.dev',
    );
    expect(find.text('가격 조회 서버 주소를 저장했습니다.'), findsOneWidget);
  });

  testWidgets('상품명 검색으로 결과를 필터링한다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), 'MODEL-B');
    await tester.pumpAndSettle();

    expect(find.text('무선 헤드폰 예시 모델 B'), findsOneWidget);
    expect(find.text('스마트폰 예시 모델 A'), findsNothing);
  });
}
