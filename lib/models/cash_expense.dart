enum CashDirection { inFlow, outFlow }

class CashTransactionRecord {
  final int id;
  final CashDirection direction;
  final int amountMinor;
  final int? saleId;
  final int? purchaseId;
  final int? expenseId;
  final String? description;
  final String createdAt;

  const CashTransactionRecord({
    required this.id,
    required this.direction,
    required this.amountMinor,
    this.saleId,
    this.purchaseId,
    this.expenseId,
    this.description,
    required this.createdAt,
  });

  factory CashTransactionRecord.fromMap(Map<String, Object?> map) {
    final rawDir = (map['direction'] as String?) ?? 'out';
    final dir = rawDir == 'in' ? CashDirection.inFlow : CashDirection.outFlow;
    return CashTransactionRecord(
      id: (map['id'] as num?)?.toInt() ?? 0,
      direction: dir,
      amountMinor: (map['amount_minor'] as num?)?.toInt() ?? 0,
      saleId: (map['sale_id'] as num?)?.toInt(),
      purchaseId: (map['purchase_id'] as num?)?.toInt(),
      expenseId: (map['expense_id'] as num?)?.toInt(),
      description: map['description'] as String?,
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}
