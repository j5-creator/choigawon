import 'price_api.dart';

/// Conservative cross-merchant product matching.
/// A model identifier is mandatory; known option differences split groups.
class ProductIdentity {
  const ProductIdentity({
    required this.modelKey,
    required this.optionKey,
  });

  final String modelKey;
  final String optionKey;

  String get key => '$modelKey::$optionKey';
}

class MatchedPriceGroup {
  const MatchedPriceGroup({
    required this.identity,
    required this.offers,
  });

  final ProductIdentity identity;
  final List<PriceOffer> offers;

  List<PriceOffer> get rankedOffers {
    final result = offers.where((offer) => offer.totalPrice != null).toList();
    result.sort((a, b) => a.totalPrice!.compareTo(b.totalPrice!));
    return result;
  }

  List<PriceOffer> get shippingUnknownOffers =>
      offers.where((offer) => offer.totalPrice == null).toList();

  PriceOffer? get lowestOffer =>
      rankedOffers.isEmpty ? null : rankedOffers.first;
}

class ProductMatcher {
  const ProductMatcher();

  static final RegExp _modelToken = RegExp(
    r'(?<![A-Z0-9])(?=[A-Z0-9-]*[A-Z])(?=[A-Z0-9-]*[0-9])[A-Z0-9]+(?:-[A-Z0-9]+)*(?![A-Z0-9])',
    caseSensitive: false,
  );

  ProductIdentity? identityOf(PriceOffer offer) {
    final explicitModel = _normalizeModel(offer.model);
    final model = explicitModel.isNotEmpty
        ? explicitModel
        : _extractModel(offer.title);
    if (model.isEmpty) return null;

    return ProductIdentity(
      modelKey: model,
      optionKey: _optionFingerprint(offer.title, model),
    );
  }

  List<MatchedPriceGroup> groupExactMatches(List<PriceOffer> offers) {
    final grouped = <String, List<PriceOffer>>{};
    final identities = <String, ProductIdentity>{};

    for (final offer in offers) {
      final identity = identityOf(offer);
      if (identity == null) continue;
      grouped.putIfAbsent(identity.key, () => <PriceOffer>[]).add(offer);
      identities[identity.key] = identity;
    }

    final groups = grouped.entries
        .map((entry) => MatchedPriceGroup(
              identity: identities[entry.key]!,
              offers: List.unmodifiable(entry.value),
            ))
        .toList();

    groups.sort((a, b) {
      final aPrice = a.lowestOffer?.totalPrice;
      final bPrice = b.lowestOffer?.totalPrice;
      if (aPrice == null) return bPrice == null ? 0 : 1;
      if (bPrice == null) return -1;
      return aPrice.compareTo(bPrice);
    });
    return groups;
  }

  String _normalizeModel(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String _extractModel(String title) {
    for (final match in _modelToken.allMatches(title.toUpperCase())) {
      final token = match.group(0)!;
      final isCapacity =
          RegExp(r'^\d+(?:\.\d+)?(?:TB|GB)$').hasMatch(token);
      final isYear = RegExp(r'^(?:19|20)\d{2}$').hasMatch(token);
      if (token.length >= 4 && !isCapacity && !isYear) {
        return _normalizeModel(token);
      }
    }
    return '';
  }

  String _optionFingerprint(String title, String model) {
    final options = <String>[];

    final capacity = RegExp(
      r'(\d+(?:\.\d+)?)\s*(tb|gb|기가|테라)',
      caseSensitive: false,
    ).firstMatch(title);
    if (capacity != null) {
      options.add(
        'capacity:${capacity.group(1)}${capacity.group(2)!.toLowerCase()}',
      );
    }

    final normalized = title.toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9가-힣]'),
          '',
        );
    const colors = <String, List<String>>{
      'black': ['black', '블랙', '검정', '미드나이트'],
      'white': ['white', '화이트', '흰색', '스타라이트'],
      'silver': ['silver', '실버', '은색'],
      'gray': ['gray', 'grey', '그레이', '회색', '티타늄'],
      'blue': ['blue', '블루', '파랑'],
      'pink': ['pink', '핑크', '분홍'],
      'purple': ['purple', '퍼플', '보라'],
      'green': ['green', '그린', '초록'],
    };
    for (final entry in colors.entries) {
      if (entry.value.any(normalized.contains)) {
        options.add('color:${entry.key}');
        break;
      }
    }

    final size = RegExp(
      r'(\d{2,3})\s*(mm|인치|inch)',
      caseSensitive: false,
    ).firstMatch(title);
    if (size != null) {
      options.add('size:${size.group(1)}');
    }

    if (options.isNotEmpty) return options.join('|');

    // If no known option is present, require the remaining normalized title
    // to match exactly rather than merging by model number alone.
    final withoutModel = title.toUpperCase().replaceAll(
          RegExp(RegExp.escape(model), caseSensitive: false),
          ' ',
        );
    final titleKey = withoutModel
        .replaceAll(RegExp(r'[^A-Z0-9가-힣]'), '')
        .toLowerCase();
    return 'title:$titleKey';
  }
}
