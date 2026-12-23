import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class PriceOffer {
  const PriceOffer({
    required this.id,
    required this.title,
    required this.model,
    required this.price,
    required this.shipping,
    required this.totalPrice,
    required this.merchant,
    required this.productUrl,
    required this.affiliateUrl,
    required this.isAffiliateLink,
    required this.source,
    required this.updatedAt,
    required this.shippingKnown,
    required this.imageUrl,
  });

  final String id;
  final String title;
  final String model;
  final int price;
  final int? shipping;
  final int? totalPrice;
  final String merchant;
  final Uri productUrl;
  final Uri? affiliateUrl;
  final bool isAffiliateLink;
  final String source;
  final DateTime updatedAt;
  final bool shippingKnown;
  final Uri? imageUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'model': model,
        'price': price,
        'shipping': shipping,
        'totalPrice': totalPrice,
        'shippingKnown': shippingKnown,
        'merchant': merchant,
        'productUrl': productUrl.toString(),
        'affiliateUrl': affiliateUrl?.toString(),
        'isAffiliateLink': isAffiliateLink,
        'source': source,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'imageUrl': imageUrl?.toString(),
      };

  factory PriceOffer.fromJson(Map<String, dynamic> json) {
    final productUrl = Uri.parse(json['productUrl'] as String);
    if (productUrl.scheme != 'https') {
      throw const FormatException('상품 링크는 HTTPS여야 합니다.');
    }
    final affiliateValue = json['affiliateUrl'] as String?;
    Uri? affiliateUrl;
    if (affiliateValue != null) {
      affiliateUrl = Uri.parse(affiliateValue);
      if (affiliateUrl.scheme != 'https' ||
          !const {'link.coupang.com', 'link.adpick.co.kr'}
              .contains(affiliateUrl.host.toLowerCase())) {
        throw const FormatException('제휴 링크 주소가 올바르지 않습니다.');
      }
    }
    final imageValue = json['imageUrl'] as String?;
    Uri? imageUrl;
    if (imageValue != null) {
      final candidate = Uri.tryParse(imageValue);
      const allowedImageDomains = {
        'coupangcdn.com', 'adpick.co.kr', '11st.co.kr',
        'gmarket.co.kr', 'auction.co.kr', 'ssg.com',
        'lotteon.com', 'wemakeprice.com', 'tmon.co.kr',
        'interpark.com', 'naver.com',
      };
      final host = candidate?.host.toLowerCase() ?? '';
      final trustedImageHost = allowedImageDomains.any(
        (domain) => host == domain || host.endsWith('.$domain'),
      );
      if (candidate != null && candidate.scheme == 'https' &&
          trustedImageHost) {
        imageUrl = candidate;
      }
    }
    final isAffiliateLink = json['isAffiliateLink'] == true;
    if (isAffiliateLink != (affiliateUrl != null)) {
      throw const FormatException('제휴 링크 상태가 올바르지 않습니다.');
    }
    final price = json['price'] as int;
    final shipping = json['shipping'] as int?;
    final total = json['totalPrice'] as int?;
    final shippingKnown = json['shippingKnown'] == true;
    if (price < 0 ||
        (shipping != null && shipping < 0) ||
        (shippingKnown && (shipping == null || total != price + shipping)) ||
        (!shippingKnown && (shipping != null || total != null))) {
      throw const FormatException('상품 가격 또는 배송비 정보가 올바르지 않습니다.');
    }
    return PriceOffer(
      id: json['id'] as String,
      title: json['title'] as String,
      model: (json['model'] as String?) ?? '',
      price: price,
      shipping: shipping,
      totalPrice: total,
      merchant: (json['merchant'] as String?) ?? '',
      productUrl: productUrl,
      affiliateUrl: affiliateUrl,
      isAffiliateLink: isAffiliateLink,
      source: (json['source'] as String?) ?? '',
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      shippingKnown: shippingKnown,
      imageUrl: imageUrl,
    );
  }
}

class PriceSearchException implements Exception {
  const PriceSearchException(this.message);
  final String message;

  @override
  String toString() => message;
}

class PriceApi {
  PriceApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = (baseUrl ?? const String.fromEnvironment('API_BASE_URL')).trim();

  final http.Client _client;
  String _baseUrl;

  bool get isConfigured {
    final uri = Uri.tryParse(_baseUrl);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  void setBaseUrl(String value) {
    final normalized = value.trim();
    if (normalized.isNotEmpty) {
      final uri = Uri.tryParse(normalized);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const FormatException('API 주소는 올바른 HTTPS 주소여야 합니다.');
      }
    }
    _baseUrl = normalized;
  }

  Future<void> checkHealth({String? baseUrl}) async {
    final candidate = (baseUrl ?? _baseUrl).trim();
    final uri = Uri.tryParse(candidate);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('API 주소는 올바른 HTTPS 주소여야 합니다.');
    }

    late final http.Response response;
    try {
      response = await _client
          .get(uri.resolve('/health'), headers: {'accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const PriceSearchException('서버 연결 확인 시간이 초과됐습니다.');
    } on http.ClientException {
      throw const PriceSearchException('서버에 연결할 수 없습니다. 주소와 네트워크를 확인해주세요.');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const PriceSearchException('서버 상태 응답을 읽을 수 없습니다.');
    }

    if (response.statusCode != 200 ||
        body['status'] != 'ok' ||
        body['service'] != 'choigawon-api') {
      throw const PriceSearchException('최저가ON 가격 서버가 정상 응답하지 않습니다.');
    }
    if (body['providerConfigured'] != true) {
      throw const PriceSearchException(
        '서버 연결은 됐지만 상품검색 제휴 데이터 제공처가 등록되지 않았습니다.',
      );
    }
  }

  Future<List<PriceOffer>> search(String query) async {
    if (!isConfigured) {
      throw const PriceSearchException('실제 가격 검색 서버가 아직 연결되지 않았습니다.');
    }
    final uri = Uri.parse(_baseUrl).resolve('/v1/search').replace(
      queryParameters: {'q': query.trim()},
    );
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const PriceSearchException('가격 조회 시간이 초과됐습니다. 잠시 후 다시 시도해주세요.');
    } on http.ClientException {
      throw const PriceSearchException('가격 서버에 연결할 수 없습니다. 네트워크 상태를 확인해주세요.');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const PriceSearchException('가격 서버 응답을 읽을 수 없습니다.');
    }

    if (response.statusCode == 503 &&
        body['error'] == 'provider_not_configured') {
      throw PriceSearchException(
        (body['message'] as String?) ?? '상품 데이터 제공처가 연결되지 않았습니다.',
      );
    }
    if (response.statusCode != 200) {
      throw PriceSearchException(
        (body['message'] as String?) ?? '가격 검색에 실패했습니다. 잠시 후 다시 시도해주세요.',
      );
    }

    final rawItems = body['items'] as List<dynamic>;
    final offers = rawItems
        .map((item) => PriceOffer.fromJson(item as Map<String, dynamic>))
        .toList()
      ..sort((a, b) {
        if (a.totalPrice == null) return b.totalPrice == null ? 0 : 1;
        if (b.totalPrice == null) return -1;
        return a.totalPrice!.compareTo(b.totalPrice!);
      });
    return offers;
  }

  void close() => _client.close();
}
