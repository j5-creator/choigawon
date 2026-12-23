import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:choigawon/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('API 없이 여러 쇼핑몰 검색 화면을 표시한다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    expect(find.text('최저가ON'), findsOneWidget);
    expect(find.text('상품명 또는 모델명 입력'), findsOneWidget);
    expect(find.text('쇼핑몰별 검색'), findsOneWidget);
    expect(find.text('쿠팡'), findsOneWidget);
    expect(find.text('네이버쇼핑'), findsOneWidget);
    expect(find.text('11번가'), findsOneWidget);
    expect(find.text('G마켓'), findsOneWidget);
    expect(find.text('옥션'), findsOneWidget);
    expect(find.text('SSG.COM'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.text('내 쿠팡 제휴 링크'), findsOneWidget);
    expect(find.text('등록한 쿠팡 제휴 링크 열기'), findsOneWidget);
  });

  testWidgets('검색어 2자 미만이면 쇼핑몰을 열지 않는다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), 'a');
    await tester.tap(find.text('쿠팡'));
    await tester.pumpAndSettle();

    expect(find.text('상품명이나 모델명을 2자 이상 입력해주세요.'), findsOneWidget);
  });

  testWidgets('최근 검색어를 저장하고 다시 선택할 수 있다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), '블루투스 이어폰');
    await tester.tap(find.text('쿠팡'));
    await tester.pumpAndSettle();

    expect(find.text('최근 검색어'), findsOneWidget);
    expect(find.text('블루투스 이어폰'), findsNWidgets(2));
    expect(find.byType(ActionChip), findsOneWidget);
    expect(find.text('전체 삭제'), findsOneWidget);

    await tester.tap(find.text('전체 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('최근 검색어'), findsNothing);
  });

  testWidgets('검색어를 지울 수 있다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), '무선 헤드폰');
    await tester.pumpAndSettle();
    final clearButton = find.widgetWithIcon(IconButton, Icons.close);
    expect(clearButton, findsOneWidget);
    await tester.tap(clearButton);
    await tester.pumpAndSettle();

    expect(find.text('상품명 또는 모델명 입력'), findsOneWidget);
  });
}
