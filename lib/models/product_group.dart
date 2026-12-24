class ProductGroup {
  final int? id;
  final String code;
  final String name;
  final int nextItemSeq;
  final bool isActive;

  const ProductGroup({
    this.id,
    required this.code,
    required this.name,
    this.nextItemSeq = 0,
    this.isActive = true,
  });

  factory ProductGroup.fromMap(Map<String, Object?> map) {
    return ProductGroup(
      id: map['id'] as int?,
      code: map['code'] as String,
      name: map['name'] as String,
      nextItemSeq: (map['next_item_seq'] as int?) ?? 0,
      isActive: ((map['active'] as int?) ?? 1) == 1,
    );
  }

  Map<String, Object?> toInsertMap() {
    return {
      'code': code.trim(),
      'name': name.trim(),
      'next_item_seq': nextItemSeq,
      'active': isActive ? 1 : 0,
    };
  }

  ProductGroup copyWith({
    int? id,
    String? code,
    String? name,
    int? nextItemSeq,
    bool? isActive,
  }) {
    return ProductGroup(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      nextItemSeq: nextItemSeq ?? this.nextItemSeq,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProductGroup && id != null && other.id == id;
  }

  @override
  int get hashCode => id?.hashCode ?? identityHashCode(this);
}
