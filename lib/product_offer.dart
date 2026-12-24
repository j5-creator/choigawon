/// A verified offer returned by an approved commerce data source.
///
/// Prices must come from the source response. Do not create placeholder prices.
class ProductOffer {
  const ProductOffer({
    required this.id,
    required this.productName,
    required this.mallName,
    required this.price,
    this.shippingFee = 0,
    required this.productUrl,
    this.imageUrl,
    this.affiliateUrl,
    required this.fetchedAt,
  })  : assert(price >= 0),
        assert(shippingFee >= 0);

  final String id;
  final String productName;
  final String mallName;
  final int price;
  final int shippingFee;
  final Uri productUrl;
  final Uri? imageUrl;
  final Uri? affiliateUrl;
  final DateTime fetchedAt;

  /// Comparable checkout amount before optional coupons or membership discounts.
  int get totalPrice => price + shippingFee;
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
        final byTotal = a.totalPrice.compareTo(b.totalPrice);
        return byTotal != 0 ? byTotal : a.fetchedAt.compareTo(b.fetchedAt);
      });
    case OfferSortOrder.lowestItemPrice:
      result.sort((a, b) => a.price.compareTo(b.price));
    case OfferSortOrder.newest:
      result.sort((a, b) => b.fetchedAt.compareTo(a.fetchedAt));
  }
  return result;
}
