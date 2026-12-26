import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:choigawon/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('단일 통합검색 화면과 제휴 링크를 표시한다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();
    expect(find.text('최저가ON'), findsOneWidget);
    expect(find.text('어떤 상품을 찾으세요?'), findsOneWidget);
    expect(find.text('통합검색'), findsOneWidget);
    expect(find.text('쇼핑몰별 검색'), findsNothing);
    expect(find.text('쿠팡'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.text('내 쿠팡 제휴 링크'), findsOneWidget);
    expect(find.text('등록한 쿠팡 제휴 링크 열기'), findsOneWidget);
    expect(find.textContaining('일정액의 수수료를 제공받을 수 있습니다.'), findsOneWidget);
  });

  testWidgets('검색어 2자 미만이면 통합검색을 실행하지 않는다', (tester) async {
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'a');
    await tester.tap(find.text('통합검색'));
    await tester.pumpAndSettle();
    expect(find.text('상품명이나 모델명을 2자 이상 입력해주세요.'), findsOneWidget);
  });

  testWidgets('최근 검색어를 표시하고 다시 선택 및 삭제할 수 있다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'recent_searches': ['블루투스 이어폰'],
    });
    await tester.pumpWidget(const ChoiGaWonApp());
    await tester.pumpAndSettle();
    expect(find.text('최근 검색어'), findsOneWidget);
    expect(find.text('블루투스 이어폰'), findsOneWidget);
    expect(find.byType(ActionChip), findsOneWidget);
    await tester.tap(find.byType(ActionChip));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '블루투스 이어폰');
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
    expect(find.text('어떤 상품을 찾으세요?'), findsOneWidget);
  });
}
