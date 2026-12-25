class PurchaseItemInput {
  final int productId;
  final String description;
  final int qtyMilli;
  final int unitCostMinor;

  const PurchaseItemInput({
    required this.productId,
    this.description = '',
    required this.qtyMilli,
    required this.unitCostMinor,
  });

  int get lineTotalMinor => qtyMilli * unitCostMinor ~/ 1000;
}

class PurchaseInvoiceInput {
  final String invoiceNumber;
  final String partyType;
  final int? partyId;
  final String paymentMethod;
  final String partialPaymentMethod;
  final int? accountId;
  final int discountMinor;
  final int paidMinor;
  final List<PurchaseItemInput> items;

  const PurchaseInvoiceInput({
    required this.invoiceNumber,
    this.partyType = 'supplier',
    this.partyId,
    this.paymentMethod = 'cash',
    this.partialPaymentMethod = 'cash',
    this.accountId,
    this.discountMinor = 0,
    this.paidMinor = 0,
    required this.items,
  });

  int get subtotalMinor =>
      items.fold<int>(0, (sum, item) => sum + item.lineTotalMinor);

  int get totalMinor => subtotalMinor - discountMinor;

  int get payableMinor => totalMinor - paidMinor;

  void validate() {
    if (items.isEmpty) {
      throw ArgumentError('الفاتورة يجب أن تحتوي على صنف واحد على الأقل');
    }
    if (!const {'supplier', 'customer', 'employee'}.contains(partyType)) {
      throw ArgumentError('نوع الطرف غير صالح: $partyType');
    }
    if (!const {'cash', 'credit', 'bank'}.contains(paymentMethod)) {
      throw ArgumentError('طريقة الدفع غير صالحة: $paymentMethod');
    }
    if (!const {'cash', 'bank'}.contains(partialPaymentMethod)) {
      throw ArgumentError(
        'طريقة الدفعة الجزئية غير صالحة: $partialPaymentMethod',
      );
    }
    if (discountMinor < 0) {
      throw ArgumentError('الخصم لا يمكن أن يكون سالباً');
    }
    if (discountMinor > subtotalMinor) {
      throw ArgumentError('الخصم أكبر من إجمالي الفاتورة');
    }
    if (paidMinor < 0 || paidMinor > totalMinor) {
      throw ArgumentError('المبلغ المدفوع غير صالح');
    }
    final effectiveMethod =
        paymentMethod == 'credit' ? partialPaymentMethod : paymentMethod;
    if (paidMinor > 0 &&
        (effectiveMethod == 'cash' || effectiveMethod == 'bank') &&
        accountId == null) {
      throw ArgumentError('لازم تختار البنك أو الصندوق لحفظ الفاتورة');
    }
    for (final item in items) {
      if (item.qtyMilli <= 0) {
        throw ArgumentError('كمية الصنف يجب أن تكون أكبر من صفر');
      }
      if (item.unitCostMinor < 0) {
        throw ArgumentError('تكلفة الوحدة لا يمكن أن تكون سالبة');
      }
    }
    if (paymentMethod == 'credit' && partyId == null) {
      throw StateError('الشراء الآجل يتطلب تحديد طرف');
    }
    if (paidMinor < totalMinor && partyId == null) {
      throw StateError('الرصيد المتبقي يتطلب تحديد طرف');
    }
    if ((paymentMethod == 'cash' || paymentMethod == 'bank') &&
        paidMinor != totalMinor) {
      throw StateError('الفاتورة النقدية أو البنكية تتطلب سداد كامل المبلغ');
    }
  }
}
