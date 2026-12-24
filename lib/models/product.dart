class Product {
  static const Object _unset = Object();

  final int? id;
  final int? groupId;
  final String? sku;
  final String? barcode;
  final String name;
  final int lastCostMinor;
  final int avgCostMinor;
  final int sellPriceMinor;
  final int stockMilli;
  final bool isActive;

  const Product({
    this.id,
    this.groupId,
    this.sku,
    this.barcode,
    required this.name,
    this.lastCostMinor = 0,
    this.avgCostMinor = 0,
    this.sellPriceMinor = 0,
    this.stockMilli = 0,
    this.isActive = true,
  });

  factory Product.fromMap(Map<String, Object?> map) {
    final lastCost = (map['last_cost_minor'] as int?) ?? 0;
    return Product(
      id: map['id'] as int?,
      groupId: map['group_id'] as int?,
      sku: map['sku'] as String?,
      barcode: map['barcode'] as String?,
      name: map['name'] as String,
      lastCostMinor: lastCost,
      avgCostMinor: (map['avg_cost_minor'] as int?) ?? lastCost,
      sellPriceMinor: (map['sell_price_minor'] as int?) ?? 0,
      stockMilli: (map['stock_milli'] as int?) ?? 0,
      isActive: ((map['active'] as int?) ?? 1) == 1,
    );
  }

  Map<String, Object?> toInsertMap() {
    return {
      if (groupId != null) 'group_id': groupId,
      if (sku != null && sku!.trim().isNotEmpty) 'sku': sku!.trim(),
      if (barcode != null && barcode!.trim().isNotEmpty)
        'barcode': barcode!.trim(),
      'name': name.trim(),
      'last_cost_minor': lastCostMinor,
      'avg_cost_minor': avgCostMinor,
      'sell_price_minor': sellPriceMinor,
      'stock_milli': stockMilli,
      'active': isActive ? 1 : 0,
    };
  }

  Map<String, Object?> toUpdateMap() {
    return {
      'group_id': groupId,
      'sku': (sku == null || sku!.trim().isEmpty) ? null : sku!.trim(),
      'barcode':
          (barcode == null || barcode!.trim().isEmpty) ? null : barcode!.trim(),
      'name': name.trim(),
      'sell_price_minor': sellPriceMinor,
      'active': isActive ? 1 : 0,
    };
  }

  Product copyWith({
    int? id,
    Object? groupId = _unset,
    Object? sku = _unset,
    Object? barcode = _unset,
    String? name,
    int? lastCostMinor,
    int? avgCostMinor,
    int? sellPriceMinor,
    int? stockMilli,
    bool? isActive,
  }) {
    return Product(
      id: id ?? this.id,
      groupId: identical(groupId, _unset) ? this.groupId : groupId as int?,
      sku: identical(sku, _unset) ? this.sku : sku as String?,
      barcode: identical(barcode, _unset) ? this.barcode : barcode as String?,
      name: name ?? this.name,
      lastCostMinor: lastCostMinor ?? this.lastCostMinor,
      avgCostMinor: avgCostMinor ?? this.avgCostMinor,
      sellPriceMinor: sellPriceMinor ?? this.sellPriceMinor,
      stockMilli: stockMilli ?? this.stockMilli,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Product && id != null && other.id == id;
  }

  @override
  int get hashCode => id?.hashCode ?? identityHashCode(this);
}
