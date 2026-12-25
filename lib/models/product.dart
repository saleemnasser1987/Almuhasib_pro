class Product {
  static const Object _unset = Object();

  final int? id;
  final int groupId;
  final String? sku;
  final String? barcode;
  final String name;
  final int lastCostMinor;
  final int avgCostMinor;
  final int sellPriceMinor;
  final int sellPrice2Minor;
  final int sellPrice3Minor;
  final int stockMilli;
  final bool isActive;
  final bool isService;
  final String? notes;
  final String? imagePath;

  Product({
    this.id,
    required this.groupId,
    this.sku,
    this.barcode,
    required this.name,
    this.lastCostMinor = 0,
    this.avgCostMinor = 0,
    this.sellPriceMinor = 0,
    this.sellPrice2Minor = 0,
    this.sellPrice3Minor = 0,
    this.stockMilli = 0,
    this.isActive = true,
    this.isService = false,
    this.notes,
    this.imagePath,
  }) {
    if (name.trim().isEmpty) {
      throw ArgumentError('اسم الصنف مطلوب');
    }
    if (groupId <= 0) {
      throw ArgumentError('مجموعة الصنف مطلوبة');
    }
    if (lastCostMinor < 0) {
      throw ArgumentError('آخر تكلفة لا يمكن أن تكون سالبة');
    }
    if (avgCostMinor < 0) {
      throw ArgumentError('متوسط التكلفة لا يمكن أن يكون سالباً');
    }
    if (sellPriceMinor < 0) {
      throw ArgumentError('سعر البيع لا يمكن أن يكون سالباً');
    }
    if (sellPrice2Minor < 0) {
      throw ArgumentError('سعر البيع الثاني لا يمكن أن يكون سالباً');
    }
    if (sellPrice3Minor < 0) {
      throw ArgumentError('سعر البيع الثالث لا يمكن أن يكون سالباً');
    }
    if (stockMilli < 0) {
      throw ArgumentError('رصيد المخزون لا يمكن أن يكون سالباً');
    }
    if (sku != null && sku!.trim().isEmpty) {
      throw ArgumentError('رقم الصنف لا يمكن أن يكون فراغاً');
    }
  }

  factory Product.fromMap(Map<String, Object?> map) {
    final lastCost = _asInt(map['last_cost_minor'], 0);
    final name = (map['name'] as String?)?.trim() ?? '';

    if (name.isEmpty) {
      throw ArgumentError('اسم الصنف مفقود في القاعدة');
    }

    final groupId = _asInt(map['group_id'], 0);
    if (groupId <= 0) {
      throw ArgumentError('مجموعة الصنف مفقودة في القاعدة');
    }

    return Product(
      id: _asIntOrNull(map['id']),
      groupId: groupId,
      sku: _cleanOptionalString(map['sku']),
      barcode: _cleanOptionalString(map['barcode']),
      name: name,
      lastCostMinor: lastCost,
      avgCostMinor: _asInt(map['avg_cost_minor'], lastCost),
      sellPriceMinor: _asInt(map['sell_price_minor'], 0),
      sellPrice2Minor: _asInt(map['sell_price_2_minor'], 0),
      sellPrice3Minor: _asInt(map['sell_price_3_minor'], 0),
      stockMilli: _asInt(map['stock_milli'], 0),
      isActive: _asInt(map['active'], 1) == 1,
      isService: _asInt(map['is_service'], 0) == 1,
      notes: _cleanOptionalString(map['notes']),
      imagePath: _cleanOptionalString(map['image_path']),
    );
  }

  Map<String, Object?> toInsertMap() {
    final cleanSku = _cleanOptionalString(sku);
    final cleanBarcode = _cleanOptionalString(barcode);
    final cleanNotes = _cleanOptionalString(notes);
    final cleanImagePath = _cleanOptionalString(imagePath);

    return {
      'group_id': groupId,
      if (cleanSku != null) 'sku': cleanSku,
      if (cleanBarcode != null) 'barcode': cleanBarcode,
      'name': name.trim(),
      'last_cost_minor': lastCostMinor,
      'avg_cost_minor': avgCostMinor,
      'sell_price_minor': sellPriceMinor,
      'sell_price_2_minor': sellPrice2Minor,
      'sell_price_3_minor': sellPrice3Minor,
      'stock_milli': stockMilli,
      'active': isActive ? 1 : 0,
      'is_service': isService ? 1 : 0,
      if (cleanNotes != null) 'notes': cleanNotes,
      if (cleanImagePath != null) 'image_path': cleanImagePath,
    };
  }

  Map<String, Object?> toUpdateMap() {
    return {
      'barcode': _cleanOptionalString(barcode),
      'name': name.trim(),
      'sell_price_minor': sellPriceMinor,
      'sell_price_2_minor': sellPrice2Minor,
      'sell_price_3_minor': sellPrice3Minor,
      'active': isActive ? 1 : 0,
      'is_service': isService ? 1 : 0,
      'notes': _cleanOptionalString(notes),
      'image_path': _cleanOptionalString(imagePath),
    };
  }

  Product copyWith({
    Object? id = _unset,
    int? groupId,
    Object? sku = _unset,
    Object? barcode = _unset,
    String? name,
    int? lastCostMinor,
    int? avgCostMinor,
    int? sellPriceMinor,
    int? sellPrice2Minor,
    int? sellPrice3Minor,
    int? stockMilli,
    bool? isActive,
    bool? isService,
    Object? notes = _unset,
    Object? imagePath = _unset,
  }) {
    return Product(
      id: identical(id, _unset) ? this.id : id as int?,
      groupId: groupId ?? this.groupId,
      sku: identical(sku, _unset) ? this.sku : _cleanOptionalString(sku),
      barcode: identical(barcode, _unset)
          ? this.barcode
          : _cleanOptionalString(barcode),
      name: name ?? this.name,
      lastCostMinor: lastCostMinor ?? this.lastCostMinor,
      avgCostMinor: avgCostMinor ?? this.avgCostMinor,
      sellPriceMinor: sellPriceMinor ?? this.sellPriceMinor,
      sellPrice2Minor: sellPrice2Minor ?? this.sellPrice2Minor,
      sellPrice3Minor: sellPrice3Minor ?? this.sellPrice3Minor,
      stockMilli: stockMilli ?? this.stockMilli,
      isActive: isActive ?? this.isActive,
      isService: isService ?? this.isService,
      notes: identical(notes, _unset)
          ? this.notes
          : _cleanOptionalString(notes),
      imagePath: identical(imagePath, _unset)
          ? this.imagePath
          : _cleanOptionalString(imagePath),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Product && id != null && other.id == id;
  }

  @override
  int get hashCode => id?.hashCode ?? identityHashCode(this);

  static int _asInt(Object? value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  static int? _asIntOrNull(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static String? _cleanOptionalString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
