class Product {
  final int? id;
  final String? sku;
  final String? barcode;
  final String name;
  final int buyPriceMinor;
  final int sellPriceMinor;
  final int stockMilli;
  final bool isActive;

  const Product({
    this.id,
    this.sku,
    this.barcode,
    required this.name,
    this.buyPriceMinor = 0,
    this.sellPriceMinor = 0,
    this.stockMilli = 0,
    this.isActive = true,
  });

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as int?,
      sku: map['sku'] as String?,
      barcode: map['barcode'] as String?,
      name: map['name'] as String,
      buyPriceMinor: (map['buy_price_minor'] as int?) ?? 0,
      sellPriceMinor: (map['sell_price_minor'] as int?) ?? 0,
      stockMilli: (map['stock_milli'] as int?) ?? 0,
      isActive: ((map['active'] as int?) ?? 1) == 1,
    );
  }

  Map<String, Object?> toInsertMap() {
    return {
      if (sku != null && sku!.trim().isNotEmpty) 'sku': sku!.trim(),
      if (barcode != null && barcode!.trim().isNotEmpty) 'barcode': barcode!.trim(),
      'name': name.trim(),
      'buy_price_minor': buyPriceMinor,
      'sell_price_minor': sellPriceMinor,
      'stock_milli': stockMilli,
      'active': isActive ? 1 : 0,
    };
  }

  Product copyWith({
    int? id,
    String? sku,
    String? barcode,
    String? name,
    int? buyPriceMinor,
    int? sellPriceMinor,
    int? stockMilli,
    bool? isActive,
  }) {
    return Product(
      id: id ?? this.id,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      buyPriceMinor: buyPriceMinor ?? this.buyPriceMinor,
      sellPriceMinor: sellPriceMinor ?? this.sellPriceMinor,
      stockMilli: stockMilli ?? this.stockMilli,
      isActive: isActive ?? this.isActive,
    );
  }
}

