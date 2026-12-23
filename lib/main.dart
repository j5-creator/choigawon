import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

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

class Shop {
  const Shop({
    required this.name,
    required this.description,
    required this.icon,
    required this.host,
    required this.path,
    this.queryKey = 'q',
  });

  final String name;
  final String description;
  final IconData icon;
  final String host;
  final String path;
  final String queryKey;

  Uri searchUri(String query) => Uri.https(
        host,
        path,
        {queryKey: query},
      );
}

const shops = <Shop>[
  Shop(
    name: '쿠팡',
    description: '쿠팡 상품 검색',
    icon: Icons.local_shipping_outlined,
    host: 'www.coupang.com',
    path: '/np/search',
  ),
  Shop(
    name: '네이버쇼핑',
    description: '가격비교·쇼핑 검색',
    icon: Icons.shopping_bag_outlined,
    host: 'search.shopping.naver.com',
    path: '/search/all',
    queryKey: 'query',
  ),
  Shop(
    name: '11번가',
    description: '11번가 상품 검색',
    icon: Icons.storefront_outlined,
    host: 'search.11st.co.kr',
    path: '/Search.tmall',
    queryKey: 'kwd',
  ),
  Shop(
    name: 'G마켓',
    description: 'G마켓 상품 검색',
    icon: Icons.shopping_cart_outlined,
    host: 'browse.gmarket.co.kr',
    path: '/search',
    queryKey: 'keyword',
  ),
  Shop(
    name: '옥션',
    description: '옥션 상품 검색',
    icon: Icons.sell_outlined,
    host: 'browse.auction.co.kr',
    path: '/search',
    queryKey: 'keyword',
  ),
  Shop(
    name: 'SSG.COM',
    description: 'SSG 상품 검색',
    icon: Icons.shopping_basket_outlined,
    host: 'www.ssg.com',
    path: '/search.ssg',
    queryKey: 'query',
  ),
];

class PriceSearchPage extends StatefulWidget {
  const PriceSearchPage({super.key});

  @override
  State<PriceSearchPage> createState() => _PriceSearchPageState();
}

class _PriceSearchPageState extends State<PriceSearchPage> {
  static const String coupangAffiliateUrl =
      'https://link.coupang.com/a/jI7Oxgkr12';

  final search = TextEditingController();
  List<String> recentSearches = [];
  bool loaded = false;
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
      recentSearches = prefs.getStringList('recent_searches') ?? [];
      loaded = true;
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
    await prefs.setStringList('recent_searches', next);
  }

  Future<void> clearRecentSearches() async {
    setState(() => recentSearches = []);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('recent_searches');
  }

  Future<void> openShop(Shop shop) async {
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
    final uri = shop.searchUri(query);
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('쇼핑몰 검색 페이지를 열 수 없습니다.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('쇼핑몰 검색 페이지를 열 수 없습니다.')),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> openMyCoupangLink() async {
    final uri = Uri.parse(coupangAffiliateUrl);
    try {
      final opened = await launchUrl(
        uri,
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
                    '검색 한 번으로 쇼핑몰 이동',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(height: 7),
                  Text(
                    '같은 상품을 여러 쇼핑몰에서 직접 확인하고\n가격과 배송비를 비교해보세요.',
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
              onSubmitted: (_) {
                if (search.text.trim().length >= 2) openShop(shops.first);
              },
              decoration: InputDecoration(
                hintText: '상품명 또는 모델명 입력',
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
            if (recentSearches.isNotEmpty) ...[
              const SizedBox(height: 12),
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
            const Text(
              '쇼핑몰별 검색',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 5),
            const Text(
              '원하는 쇼핑몰을 누르면 입력한 상품명으로 검색합니다.',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: shops.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.85,
              ),
              itemBuilder: (context, index) {
                final shop = shops[index];
                return Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: opening ? null : () => openShop(shop),
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF3FF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(shop.icon, color: const Color(0xFF2457E6)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shop.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  shop.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.black54,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.open_in_new, size: 15),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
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
                '안내: 이 버전은 외부 API 없이 쇼핑몰 검색 페이지를 여는 방식입니다. 앱 안에서 실시간 가격을 수집하거나 자동 최저가 순위를 계산하지 않습니다. 제휴 수수료는 각 제휴 링크를 통해 구매한 경우에만 해당 제휴사의 정책에 따라 발생합니다.',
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
