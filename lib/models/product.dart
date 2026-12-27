class Product {
  final String id;
  final String name;
  final String? barcode;
  final String? sku;
  final double sellingPrice;
  final double stockQuantity;
  final String? unitType;
  final String? unitLabel;
  final double? costPrice;
  final String? category;
  final bool isActive;
  final String? imageUrl;
  final double? wholesalePrice;
  final double? discountedPrice;

  Product({
    required this.id,
    required this.name,
    this.barcode,
    this.sku,
    required this.sellingPrice,
    required this.stockQuantity,
    this.unitType,
    this.unitLabel,
    this.costPrice,
    this.category,
    this.isActive = true,
    this.imageUrl,
    this.wholesalePrice,
    this.discountedPrice,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      barcode: map['barcode'],
      sku: map['sku'],
      sellingPrice: _parseDouble(map['selling_price']),
      stockQuantity: _parseDouble(map['stock_quantity']),
      unitType: map['unit_type'],
      unitLabel: map['unit_label'],
      costPrice: map['cost_price'] != null ? _parseDouble(map['cost_price']) : null,
      category: map['category'],
      isActive: map['is_active'] ?? true,
      imageUrl: map['image_url'],
      wholesalePrice: map['wholesale_price'] != null ? _parseDouble(map['wholesale_price']) : null,
      discountedPrice: map['discounted_price'] != null ? _parseDouble(map['discounted_price']) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'barcode': barcode,
      'sku': sku,
      'selling_price': sellingPrice,
      'stock_quantity': stockQuantity,
      'unit_type': unitType,
      'unit_label': unitLabel,
      'cost_price': costPrice,
      'category': category,
      'is_active': isActive,
      'image_url': imageUrl,
      'wholesale_price': wholesalePrice,
      'discounted_price': discountedPrice,
    };
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }
}

class SearchResult {
  final List<Product> products;
  final String source; // 'api' or 'cache'
  final String? error;

  SearchResult({required this.products, required this.source, this.error});
}

class CartItem {
  /// Price tiers a cart line can be sold at. 'retail' maps to the
  /// product's selling_price; 'wholesale'/'discounted' only exist when the
  /// product carries those optional prices. The server resolves the
  /// authoritative price from this value at checkout.
  static const priceTypeRetail = 'retail';
  static const priceTypeWholesale = 'wholesale';
  static const priceTypeDiscounted = 'discounted';

  static String labelFor(String priceType) {
    switch (priceType) {
      case priceTypeWholesale:
        return 'Wholesale';
      case priceTypeDiscounted:
        return 'Discounted';
      default:
        return 'Retail';
    }
  }

  final Product product;
  int quantity;
  double discount;
  String priceType;

  CartItem({
    required this.product,
    this.quantity = 1,
    this.discount = 0,
    this.priceType = priceTypeRetail,
  });

  /// Tiers that have a price on this product — retail is always available,
  /// wholesale/discounted only when the product defines them.
  List<String> get availablePriceTypes {
    final tiers = <String>[priceTypeRetail];
    if (product.wholesalePrice != null) tiers.add(priceTypeWholesale);
    if (product.discountedPrice != null) tiers.add(priceTypeDiscounted);
    return tiers;
  }

  bool get hasMultiplePriceTypes => availablePriceTypes.length > 1;

  /// Price for a tier — falls back to the retail selling price when the
  /// tier's price isn't set (e.g. a stale priceType restored from a parked
  /// cart after the tier price was removed server-side).
  double priceFor(String type) {
    switch (type) {
      case priceTypeWholesale:
        return product.wholesalePrice ?? product.sellingPrice;
      case priceTypeDiscounted:
        return product.discountedPrice ?? product.sellingPrice;
      default:
        return product.sellingPrice;
    }
  }

  double get unitPrice => priceFor(priceType);
  double get lineTotal => (unitPrice * quantity) - discount;
  String get name => product.name;
  String? get barcode => product.barcode;
  String get productId => product.id;

  Map<String, dynamic> toCheckoutJson() {
    return {
      'product_id': product.id,
      'product_name': product.name,
      'quantity': quantity,
      'unit_price': unitPrice,
      'discount': discount,
      'price_type': priceType,
    };
  }
}
