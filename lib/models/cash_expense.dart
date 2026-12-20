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
    final dir = (map['direction'] as String) == 'in'
        ? CashDirection.inFlow
        : CashDirection.outFlow;
    return CashTransactionRecord(
      id: map['id'] as int,
      direction: dir,
      amountMinor: (map['amount_minor'] as int?) ?? 0,
      saleId: map['sale_id'] as int?,
      purchaseId: map['purchase_id'] as int?,
      expenseId: map['expense_id'] as int?,
      description: map['description'] as String?,
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}
