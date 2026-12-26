import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'product_offer.dart';

/// Price comparison UI. Offers must be supplied by an approved, live data source.
/// The page deliberately starts empty rather than showing fabricated prices.
class PriceComparisonPage extends StatefulWidget {
  const PriceComparisonPage({
    super.key,
    this.offers = const <ProductOffer>[],
    this.searchQuery = '',
  });

  final List<ProductOffer> offers;
  final String searchQuery;

  @override
  State<PriceComparisonPage> createState() => _PriceComparisonPageState();
}

class _PriceComparisonPageState extends State<PriceComparisonPage> {
  OfferSortOrder sortOrder = OfferSortOrder.lowestTotalPrice;

  List<ProductOffer> get sortedOffers => sortOffers(widget.offers, sortOrder);

  String get sortLabel => switch (sortOrder) {
        OfferSortOrder.lowestTotalPrice => '배송비 포함 최저가',
        OfferSortOrder.lowestItemPrice => '상품 가격순',
        OfferSortOrder.newest => '최신 등록순',
      };

  Future<void> openOffer(ProductOffer offer) async {
    final destination = offer.affiliateUrl ?? offer.productUrl;
    try {
      final opened = await launchUrl(
        destination,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('판매처 링크를 열 수 없습니다.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('판매처 링크를 열 수 없습니다.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final offers = sortedOffers;
    return Scaffold(
      appBar: AppBar(title: const Text('가격 비교')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.searchQuery.isNotEmpty) ...[
            Text(
              '"${widget.searchQuery}" 검색 결과',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              const Text('정렬 기준', style: TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              DropdownButton<OfferSortOrder>(
                value: sortOrder,
                items: const [
                  DropdownMenuItem(
                    value: OfferSortOrder.lowestTotalPrice,
                    child: Text('배송비 포함 최저가'),
                  ),
                  DropdownMenuItem(
                    value: OfferSortOrder.lowestItemPrice,
                    child: Text('상품 가격순'),
                  ),
                  DropdownMenuItem(
                    value: OfferSortOrder.newest,
                    child: Text('최신 등록순'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => sortOrder = value);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (offers.isEmpty)
            _EmptyComparisonState(sortLabel: sortLabel)
          else ...[
            Text(
              '확인된 판매처 ${offers.map((offer) => offer.mallName).toSet().length}곳',
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
            const SizedBox(height: 10),
            for (final offer in offers)
              _OfferCard(offer: offer, onOpen: () => openOffer(offer)),
          ],
        ],
      ),
    );
  }
}

class _EmptyComparisonState extends StatelessWidget {
  const _EmptyComparisonState({required this.sortLabel});

  final String sortLabel;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE5E9F2)),
        ),
        child: const Column(
          children: [
            Icon(Icons.price_check, size: 46, color: Color(0xFF2457E6)),
            SizedBox(height: 12),
            Text(
              '실시간 가격 데이터 연결 준비 중',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            SizedBox(height: 8),
            Text(
              '현재는 승인된 상품 데이터 API가 연결되지 않아 가격을 표시하지 않습니다. 데이터 제공처의 이용 조건과 제휴 승인을 확인한 뒤 실제 상품 가격과 배송비를 불러올 예정입니다.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, height: 1.55),
            ),
            SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.verified_user_outlined, size: 17, color: Colors.green),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '가짜 가격이나 확인되지 않은 최저가는 표시하지 않습니다.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.onOpen});

  final ProductOffer offer;
  final VoidCallback onOpen;

  String _won(int value) {
    final digits = value.toString();
    final formatted = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        formatted.write(',');
      }
      formatted.write(digits[i]);
    }
    return '${formatted.toString()}원';
  }

  @override
  Widget build(BuildContext context) {
    final totalPrice = offer.totalPrice;
    final shippingLabel =
        offer.shippingFee == null ? '배송비 확인 필요' : '배송비 ${_won(offer.shippingFee!)}';

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5E9F2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (offer.imageUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.network(
                  offer.imageUrl.toString(),
                  width: 76,
                  height: 76,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    width: 76,
                    height: 76,
                    child: Icon(Icons.image_not_supported_outlined),
                  ),
                ),
              )
            else
              const SizedBox(
                width: 76,
                height: 76,
                child: Icon(Icons.shopping_bag_outlined, size: 34),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(offer.productName,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  Text(offer.mallName,
                      style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  const SizedBox(height: 7),
                  Text(
                    totalPrice == null ? '총액 계산 불가' : _won(totalPrice),
                    style: TextStyle(
                      color: totalPrice == null
                          ? Colors.black54
                          : const Color(0xFF2457E6),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '상품 ${_won(offer.price)} · $shippingLabel',
                    style: const TextStyle(color: Colors.black54, fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onOpen,
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text(offer.affiliateUrl == null
                          ? '판매처에서 보기'
                          : '제휴 링크로 구매하기'),
                    ),
                  ),
                  if (offer.affiliateUrl != null)
                    const Text(
                      '제휴 링크를 통한 구매 시 수수료를 받을 수 있습니다.',
                      style: TextStyle(color: Colors.black54, fontSize: 10),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
