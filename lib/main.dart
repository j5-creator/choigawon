import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/price_api.dart';
import 'services/product_matcher.dart';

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
          scaffoldBackgroundColor: const Color(0xFFF6F7FB),
        ),
        home: const PriceSearchPage(),
      );
}

class Offer {
  const Offer(this.store, this.price, this.shipping);
  final String store;
  final int price;
  final int shipping;
  int get total => price + shipping;
}

class Product {
  const Product(this.id, this.name, this.model, this.offers);
  final String id;
  final String name;
  final String model;
  final List<Offer> offers;
  int get lowest => offers.map((e) => e.total).reduce((a, b) => a < b ? a : b);
}

// UI 테스트용 데이터. 실제 판매 가격이나 실제 최저가가 아닙니다.
const products = <Product>[
  Product('phone-a', '스마트폰 예시 모델 A', 'MODEL-A-256', [
    Offer('예시 판매처 1', 1090000, 0),
    Offer('예시 판매처 2', 1060000, 3000),
    Offer('예시 판매처 3', 1110000, 0),
  ]),
  Product('headphone-b', '무선 헤드폰 예시 모델 B', 'MODEL-B', [
    Offer('예시 판매처 1', 279000, 0),
    Offer('예시 판매처 2', 269000, 3000),
  ]),
  Product('watch-c', '스마트워치 예시 모델 C', 'MODEL-C-44', [
    Offer('예시 판매처 1', 349000, 2500),
    Offer('예시 판매처 2', 359000, 0),
  ]),
];

class PriceSearchPage extends StatefulWidget {
  const PriceSearchPage({super.key});

  @override
  State<PriceSearchPage> createState() => _PriceSearchPageState();
}

class _PriceSearchPageState extends State<PriceSearchPage> {
  final search = TextEditingController();
  final priceApi = PriceApi();
  Set<String> favorites = {};
  List<PriceOffer> favoriteOffers = [];
  List<String> recentSearches = [];
  bool favoritesOnly = false;
  bool loaded = false;
  String apiBaseUrl = '';
  bool liveLoading = false;
  bool liveSearchCompleted = false;
  List<PriceOffer> liveOffers = [];
  String? liveError;

  @override
  void initState() {
    super.initState();
    loadFavorites();
  }

  Future<void> loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      favorites = (prefs.getStringList('favorite_ids') ?? []).toSet();
      favoriteOffers = (prefs.getStringList('live_favorite_offers') ?? [])
          .map((value) {
            try {
              return PriceOffer.fromJson(jsonDecode(value) as Map<String, dynamic>);
            } catch (_) {
              return null;
            }
          })
          .whereType<PriceOffer>()
          .toList();
      recentSearches = prefs.getStringList('recent_searches') ?? [];
      apiBaseUrl = prefs.getString('api_base_url') ??
          const String.fromEnvironment('API_BASE_URL');
      if (apiBaseUrl.isNotEmpty) priceApi.setBaseUrl(apiBaseUrl);
      loaded = true;
    });
  }

  Future<void> openApiSettings() async {
    final controller = TextEditingController(text: apiBaseUrl);
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('가격 조회 서버 설정'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'HTTPS Worker 주소',
              hintText: 'https://your-worker.workers.dev',
              helperText: 'API 주소만 입력하세요. 비밀키는 입력하지 마세요.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () async {
                final value = controller.text.trim();
                try {
                  priceApi.setBaseUrl(value);
                } on FormatException catch (error) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(error.message)),
                  );
                  return;
                }
                final prefs = await SharedPreferences.getInstance();
                if (value.isEmpty) {
                  await prefs.remove('api_base_url');
                } else {
                  await prefs.setString('api_base_url', value);
                }
                if (!mounted) return;
                setState(() => apiBaseUrl = value);
                Navigator.of(dialogContext).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(value.isEmpty
                      ? '가격 조회 서버 설정을 초기화했습니다.'
                      : '가격 조회 서버 주소를 저장했습니다.')),
                );
              },
              child: const Text('저장'),
            ),
          ],
        ),
      );
    } finally {
      // Keep the controller alive while the dialog's reverse transition
      // finishes, because its TextField remains mounted during the animation.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      controller.dispose();
    }
  }

  Future<void> searchLivePrices() async {
    final query = search.text.trim();
    if (query.length < 2) {
      setState(() => liveError = '상품명 또는 모델명을 2자 이상 입력해주세요.');
      return;
    }
    await rememberSearch(query);
    if (!mounted) return;
    setState(() {
      liveLoading = true;
      liveSearchCompleted = false;
      liveError = null;
      liveOffers = [];
    });
    try {
      final results = await priceApi.search(query);
      if (!mounted) return;
      setState(() {
        liveOffers = results;
        liveSearchCompleted = true;
      });
    } on PriceSearchException catch (e) {
      if (!mounted) return;
      setState(() {
        liveError = e.message;
        liveSearchCompleted = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        liveError = '가격 조회 중 오류가 발생했습니다.';
        liveSearchCompleted = true;
      });
    } finally {
      if (mounted) setState(() => liveLoading = false);
    }
  }

  Future<void> rememberSearch(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return;
    final next = [
      normalized,
      ...recentSearches.where(
        (item) => item.toLowerCase() != normalized.toLowerCase(),
      ),
    ].take(5).toList();
    setState(() => recentSearches = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('recent_searches', next);
  }

  Future<void> clearRecentSearches() async {
    setState(() => recentSearches = []);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('recent_searches');
  }

  void searchFromHistory(String query) {
    search.text = query;
    searchLivePrices();
  }

  Future<void> toggleLiveFavorite(PriceOffer offer) async {
    final next = List<PriceOffer>.from(favoriteOffers);
    final existing = next.indexWhere((item) => item.id == offer.id);
    if (existing >= 0) {
      next.removeAt(existing);
    } else {
      next.add(offer);
    }
    setState(() => favoriteOffers = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'live_favorite_offers',
      next.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  Future<void> toggleFavorite(String id) async {
    final next = Set<String>.from(favorites);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    setState(() => favorites = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('favorite_ids', next.toList());
  }

  String won(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '${buffer.toString()}원';
  }

  List<Product> get visibleProducts {
    final q = search.text.trim().toLowerCase();
    final result = products.where((p) {
      final match = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.model.toLowerCase().contains(q);
      return match && (!favoritesOnly || favorites.contains(p.id));
    }).toList();
    result.sort((a, b) => a.lowest.compareTo(b.lowest));
    return result;
  }

  @override
  void dispose() {
    search.dispose();
    priceApi.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = visibleProducts;
    final offersToShow = favoritesOnly ? favoriteOffers : liveOffers;
    final matchedLiveGroups = const ProductMatcher().groupExactMatches(offersToShow);
    final unmatchedLiveCount = offersToShow.length -
        matchedLiveGroups.fold<int>(0, (sum, group) => sum + group.offers.length);
    return Scaffold(
      appBar: AppBar(
        title: const Text('최저가ON', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: '가격 조회 서버 설정',
            onPressed: openApiSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          TextButton.icon(
            onPressed: () => setState(() => favoritesOnly = !favoritesOnly),
            icon: Icon(favoritesOnly ? Icons.favorite : Icons.favorite_border),
            label: Text(favoritesOnly ? '전체 보기' : '관심상품'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('살까 말까 고민될 땐,', style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 4),
                  const Text('진짜 최저가부터 확인하세요.',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: search,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) {
                      if (!liveLoading) searchLivePrices();
                    },
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: '상품명 또는 정확한 모델명 검색',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                search.clear();
                                setState(() {
                                  liveOffers = [];
                                  liveError = null;
                                  liveSearchCompleted = false;
                                });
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
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Text('최근 검색',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        TextButton(
                          onPressed: clearRecentSearches,
                          style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero),
                          child: const Text('기록 삭제',
                              style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: recentSearches.map((query) => ActionChip(
                        label: Text(query,
                            style: const TextStyle(fontSize: 11)),
                        onPressed: liveLoading
                            ? null
                            : () => searchFromHistory(query),
                      )).toList(),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF0FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF2457E6), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '아래 예시 가격은 화면 테스트용이며 실제 판매 가격이 아닙니다.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                '최저가ON은 제휴 링크를 통해 구매가 발생하면 일정액의 수수료를 제공받을 수 있습니다.',
                style: TextStyle(fontSize: 10, color: Colors.black54),
                textAlign: TextAlign.center,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: liveLoading ? null : searchLivePrices,
                  icon: liveLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_download_outlined),
                  label: Text(liveLoading ? '실제 가격 조회 중...' : '실제 가격 조회'),
                ),
              ),
            ),
            if (liveError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text(liveError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12)),
              ),
            if (liveSearchCompleted && liveOffers.isEmpty && liveError == null)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  '검색 결과가 없습니다. 모델명이나 상품명을 바꿔 다시 검색해보세요.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ),
            if (offersToShow.isNotEmpty || favoritesOnly)
              Expanded(
                flex: 2,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  children: [
                    Text(favoritesOnly ? '저장한 실시간 관심상품' : '쿠팡 파트너스 검색 결과',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const Text(
                      '모델번호와 옵션이 확인되는 상품만 같은 그룹으로 묶습니다. 배송비 미확인 상품은 최저가 순위에서 제외됩니다.',
                      style: TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    if (matchedLiveGroups.isEmpty)
                      Card(
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: Text(favoritesOnly
                              ? '저장한 실시간 관심상품이 없습니다.'
                              : '정확한 모델번호를 확인할 수 있는 상품이 없습니다. 유사 상품을 임의로 묶지 않았습니다.'),
                        ),
                      ),
                    ...matchedLiveGroups.map((group) {
                      final ranked = group.rankedOffers;
                      final unknownShipping = group.shippingUnknownOffers;
                      return Card(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '모델 ${group.identity.modelKey}',
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  if (ranked.isNotEmpty)
                                    Text(
                                      '최저 ${won(ranked.first.totalPrice!)}',
                                      style: const TextStyle(
                                        color: Color(0xFF2457E6),
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ...ranked.map((offer) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: offer.imageUrl == null
                                    ? const SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: Icon(Icons.shopping_bag_outlined),
                                      )
                                    : ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          offer.imageUrl.toString(),
                                          width: 52,
                                          height: 52,
                                          fit: BoxFit.contain,
                                          errorBuilder: (_, __, ___) => const SizedBox(
                                            width: 52,
                                            height: 52,
                                            child: Icon(Icons.image_not_supported_outlined),
                                          ),
                                        ),
                                      ),
                                title: Text(offer.title,
                                    maxLines: 2, overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                  '${offer.merchant} · 상품 ${won(offer.price)} + 배송 ${won(offer.shipping!)}\n'
                                  '${offer.source} · ${offer.updatedAt.toLocal().toString().substring(0, 16)}\n'
                                  '${offer.isAffiliateLink ? '제휴 추적 링크' : '일반 링크 · 수익 추적 안 됨'}',
                                  style: const TextStyle(fontSize: 10),
                                ),
                                trailing: SizedBox(
                                  width: 112,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          won(offer.totalPrice!),
                                          textAlign: TextAlign.end,
                                          style: const TextStyle(fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      IconButton(
                                        key: ValueKey('live-favorite-${offer.id}'),
                                        tooltip: favoriteOffers.any((item) => item.id == offer.id)
                                            ? '관심상품 해제' : '관심상품 저장',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => toggleLiveFavorite(offer),
                                        icon: Icon(
                                          favoriteOffers.any((item) => item.id == offer.id)
                                              ? Icons.favorite : Icons.favorite_border,
                                          color: favoriteOffers.any((item) => item.id == offer.id)
                                              ? Colors.red : Colors.black45,
                                          size: 20,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                onTap: () async {
                                  final destination = offer.affiliateUrl ?? offer.productUrl;
                                  final launched = await launchUrl(
                                    destination,
                                    mode: LaunchMode.externalApplication,
                                  );
                                  if (!launched && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('상품 페이지를 열 수 없습니다.')),
                                    );
                                  }
                                },
                              )),
                              if (unknownShipping.isNotEmpty) ...[
                                const Divider(),
                                const Text('배송비 확인 필요 · 최저가 순위 제외',
                                    style: TextStyle(
                                      color: Colors.orange,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    )),
                                ...unknownShipping.map((offer) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: offer.imageUrl == null
                                      ? const SizedBox(
                                          width: 52,
                                          height: 52,
                                          child: Icon(Icons.shopping_bag_outlined),
                                        )
                                      : ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: Image.network(
                                            offer.imageUrl.toString(),
                                            width: 52,
                                            height: 52,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, __, ___) => const SizedBox(
                                              width: 52,
                                              height: 52,
                                              child: Icon(Icons.image_not_supported_outlined),
                                            ),
                                          ),
                                        ),
                                  title: Text(offer.title,
                                      maxLines: 2, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                    '${offer.merchant} · 상품 ${won(offer.price)}\n'
                                    '${offer.source} · ${offer.updatedAt.toLocal().toString().substring(0, 16)}',
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  trailing: SizedBox(
                                    width: 104,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Expanded(
                                          child: Text('총액 미확인',
                                              textAlign: TextAlign.end,
                                              style: TextStyle(fontSize: 10, color: Colors.orange)),
                                        ),
                                        IconButton(
                                          key: ValueKey('live-favorite-${offer.id}'),
                                          tooltip: favoriteOffers.any((item) => item.id == offer.id)
                                              ? '관심상품 해제' : '관심상품 저장',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => toggleLiveFavorite(offer),
                                          icon: Icon(
                                            favoriteOffers.any((item) => item.id == offer.id)
                                                ? Icons.favorite : Icons.favorite_border,
                                            color: favoriteOffers.any((item) => item.id == offer.id)
                                                ? Colors.red : Colors.black45,
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  onTap: () async {
                                    final destination = offer.affiliateUrl ?? offer.productUrl;
                                    await launchUrl(destination,
                                        mode: LaunchMode.externalApplication);
                                  },
                                )),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                    if (unmatchedLiveCount > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          '모델 식별 불가 상품 $unmatchedLiveCount개는 오매칭 방지를 위해 가격 비교에서 제외했습니다.',
                          style: const TextStyle(fontSize: 11, color: Colors.black54),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              flex: 3,
              child: !loaded
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? const Center(child: Text('검색 결과가 없습니다.'))
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final p = items[index];
                            final sorted = [...p.offers]
                              ..sort((a, b) => a.total.compareTo(b.total));
                            final best = sorted.first;
                            final favorite = favorites.contains(p.id);
                            return Card(
                              color: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: const BorderSide(color: Color(0xFFE8EAF0)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(p.name,
                                                  style: const TextStyle(
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 16)),
                                              const SizedBox(height: 4),
                                              Text(p.model,
                                                  style: const TextStyle(
                                                      color: Colors.black54, fontSize: 12)),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () => toggleFavorite(p.id),
                                          icon: Icon(
                                            favorite ? Icons.favorite : Icons.favorite_border,
                                            color: favorite ? Colors.red : Colors.black45,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 24),
                                    const Text('배송비 포함 최저 실구매가 (예시)',
                                        style: TextStyle(color: Colors.black54, fontSize: 12)),
                                    const SizedBox(height: 4),
                                    Text(won(p.lowest),
                                        style: const TextStyle(
                                            color: Color(0xFF2457E6),
                                            fontSize: 24,
                                            fontWeight: FontWeight.w900)),
                                    const SizedBox(height: 8),
                                    Text(
                                      '예시 최저가 · ${best.store} · 상품 ${won(best.price)} + 배송 ${won(best.shipping)}',
                                      style: const TextStyle(fontSize: 11)),
                                    const SizedBox(height: 12),
                                    Text('예시 판매처 ${p.offers.length}곳',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700, fontSize: 12)),
                                    const SizedBox(height: 6),
                                    ...sorted.map((o) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: Row(
                                        children: [
                                          Expanded(child: Text(o.store,
                                              style: const TextStyle(fontSize: 12))),
                                          Text(
                                            '${won(o.price)} + 배송 ${won(o.shipping)} = ${won(o.total)}',
                                            style: const TextStyle(
                                                fontSize: 11, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    )),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
