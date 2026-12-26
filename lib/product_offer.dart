/// A verified offer returned by an approved commerce data source.
///
/// Prices must come from the source response. Do not create placeholder prices.
/// A null shipping fee means the source did not confirm the delivery cost.
class ProductOffer {
  const ProductOffer({
    required this.id,
    required this.productName,
    required this.mallName,
    required this.price,
    this.shippingFee,
    required this.productUrl,
    this.imageUrl,
    this.affiliateUrl,
    required this.fetchedAt,
  })  : assert(price >= 0),
        assert(shippingFee == null || shippingFee >= 0);

  final String id;
  final String productName;
  final String mallName;
  final int price;
  final int? shippingFee;
  final Uri productUrl;
  final Uri? imageUrl;
  final Uri? affiliateUrl;
  final DateTime fetchedAt;

  /// Null until the source confirms the delivery cost.
  int? get totalPrice =>
      shippingFee == null ? null : price + shippingFee!;
}

enum OfferSortOrder { lowestTotalPrice, lowestItemPrice, newest }

List<ProductOffer> sortOffers(
  Iterable<ProductOffer> offers,
  OfferSortOrder order,
) {
  final result = offers.toList();
  switch (order) {
    case OfferSortOrder.lowestTotalPrice:
      result.sort((a, b) {
        final aTotal = a.totalPrice;
        final bTotal = b.totalPrice;
        if (aTotal == null && bTotal != null) return 1;
        if (aTotal != null && bTotal == null) return -1;
        if (aTotal != null && bTotal != null) {
          final byTotal = aTotal.compareTo(bTotal);
          if (byTotal != 0) return byTotal;
        }
        return a.fetchedAt.compareTo(b.fetchedAt);
      });
    case OfferSortOrder.lowestItemPrice:
      result.sort((a, b) => a.price.compareTo(b.price));
    case OfferSortOrder.newest:
      result.sort((a, b) => b.fetchedAt.compareTo(a.fetchedAt));
  }
  return result;
}
