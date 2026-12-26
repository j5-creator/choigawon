import 'package:flutter/material.dart';
import 'price_comparison_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ChoiGaWonApp());
}

class ChoiGaWonApp extends StatelessWidget {
  const ChoiGaWonApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '최저가ON',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2457E6)),
          scaffoldBackgroundColor: const Color(0xFFF5F7FC),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF5F7FC),
            surfaceTintColor: Colors.transparent,
          ),
        ),
        home: const PriceSearchPage(),
      );
}

class ShoppingSearchWebViewPage extends StatefulWidget {
  const ShoppingSearchWebViewPage({super.key, required this.initialUri});

  final Uri initialUri;

  @override
  State<ShoppingSearchWebViewPage> createState() =>
      _ShoppingSearchWebViewPageState();
}

class _ShoppingSearchWebViewPageState
    extends State<ShoppingSearchWebViewPage> {
  late final WebViewController controller;
  int progress = 0;
  bool hasError = false;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (mounted) setState(() => progress = value);
          },
          onPageStarted: (_) {
            if (mounted) setState(() => hasError = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => hasError = true);
            }
          },
        ),
      )
      ..loadRequest(widget.initialUri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('상품 검색 결과'),
        actions: [
          IconButton(
            tooltip: '새로고침',
            onPressed: () {
              setState(() => hasError = false);
              controller.reload();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: progress / 100),
              )
            : null,
      ),
      body: hasError
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.wifi_off, size: 42),
                    const SizedBox(height: 12),
                    const Text(
                      '검색 결과를 불러오지 못했습니다.\n인터넷 연결을 확인한 뒤 다시 시도해 주세요.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () {
                        setState(() => hasError = false);
                        controller.reload();
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('다시 시도'),
                    ),
                  ],
                ),
              ),
            )
          : WebViewWidget(controller: controller),
    );
  }
}

class PriceSearchPage extends StatefulWidget {
  const PriceSearchPage({super.key});

  @override
  State<PriceSearchPage> createState() => _PriceSearchPageState();
}

class _PriceSearchPageState extends State<PriceSearchPage> {
  static const String coupangAffiliateUrl =
      'https://link.coupang.com/a/jI7Oxgkr12';
  static const String recentSearchKey = 'recent_searches';

  final search = TextEditingController();
  List<String> recentSearches = [];
  bool opening = false;

  @override
  void initState() {
    super.initState();
    loadRecentSearches();
  }

  Future<void> loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      recentSearches = prefs.getStringList(recentSearchKey) ?? [];
    });
  }

  Future<void> rememberSearch(String query) async {
    final value = query.trim();
    if (value.isEmpty) return;
    final next = [
      value,
      ...recentSearches.where(
        (item) => item.toLowerCase() != value.toLowerCase(),
      ),
    ].take(7).toList();
    setState(() => recentSearches = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(recentSearchKey, next);
  }

  Future<void> clearRecentSearches() async {
    setState(() => recentSearches = []);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(recentSearchKey);
  }

  Future<void> openIntegratedSearch() async {
    final query = search.text.trim();
    if (query.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('상품명이나 모델명을 2자 이상 입력해주세요.')),
      );
      return;
    }
    if (opening) return;

    setState(() => opening = true);
    await rememberSearch(query);
    final uri = Uri.https(
      'search.shopping.naver.com',
      '/search/all',
      {'query': query},
    );

    try {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ShoppingSearchWebViewPage(initialUri: uri),
        ),
      );
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> openMyCoupangLink() async {
    try {
      final opened = await launchUrl(
        Uri.parse(coupangAffiliateUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('제휴 링크를 열 수 없습니다.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('제휴 링크를 열 수 없습니다.')),
        );
      }
    }
  }

  void searchFromHistory(String query) {
    search.text = query;
    setState(() {});
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '최저가ON',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: '가격 비교',
            icon: const Icon(Icons.price_change_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PriceComparisonPage(searchQuery: search.text.trim()),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2457E6), Color(0xFF5384FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '검색 한 번으로 가격 비교',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(height: 7),
                  Text(
                    '상품명이나 모델명을 입력하면\n여러 판매처의 상품을 통합해서 확인할 수 있어요.',
                    style: TextStyle(
                      color: Colors.white,
                      height: 1.45,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => openIntegratedSearch(),
              decoration: InputDecoration(
                hintText: '어떤 상품을 찾으세요?',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close),
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: opening ? null : openIntegratedSearch,
                icon: opening
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.search),
                label: const Text(
                  '통합검색',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2457E6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (recentSearches.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  const Text(
                    '최근 검색어',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: clearRecentSearches,
                    child: const Text('전체 삭제'),
                  ),
                ],
              ),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: recentSearches
                    .map(
                      (query) => ActionChip(
                        label: Text(query),
                        onPressed: () => searchFromHistory(query),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 22),
            Card(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFFE7EAF2)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.link, color: Color(0xFF2457E6)),
                        SizedBox(width: 8),
                        Text(
                          '내 쿠팡 제휴 링크',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      '등록된 쿠팡 제휴 링크를 엽니다. 이 링크는 현재 검색어에 맞춰 자동으로 바뀌는 상품별 링크가 아닙니다.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7E8),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFFE2B3)),
                      ),
                      child: const Text(
                        '파트너스 활동 안내: 이 링크를 통해 구매하면 이에 따른 일정액의 수수료를 제공받을 수 있습니다.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF704600),
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: openMyCoupangLink,
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('등록한 쿠팡 제휴 링크 열기'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '안내: 통합검색은 네이버쇼핑 검색 페이지에서 여러 판매처의 상품을 확인하는 방식입니다. 앱 자체가 실시간 가격 데이터를 수집하거나 모든 쇼핑몰의 가격을 직접 비교·정렬하지는 않습니다. 검색 결과의 가격순 정렬 기능을 이용해 주세요. 제휴 수수료는 쿠팡 제휴 링크를 통해 구매한 경우에만 해당 정책에 따라 발생합니다.',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.black54,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
