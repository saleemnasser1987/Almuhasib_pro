class InsufficientStockException implements Exception {
  final String message;
  final int? productId;
  final int? requestedMilli;
  final int? availableMilli;

  const InsufficientStockException([
    this.message = 'المخزون غير كافٍ',
    this.productId,
    this.requestedMilli,
    this.availableMilli,
  ]);

  @override
  String toString() => 'InsufficientStockException: $message';
}

class SaleItemInput {
  final int productId;
  final String description;
  final int qtyMilli; // الكمية بالملي - 1000 = 1
  final int unitPriceMinor; // سعر الوحدة بالهللة / فلس
  const SaleItemInput({
    required this.productId,
    this.description = '',
    required this.qtyMilli,
    required this.unitPriceMinor,
  });

  int get lineTotalMinor => qtyMilli * unitPriceMinor ~/ 1000;
}

class SaleInvoiceInput {
  final String invoiceNumber;
  final int? customerId;
  final String partyType;
  final int? partyId;
  final String paymentMethod; // cash | credit | bank
  final int discountMinor;
  final int paidMinor;
  final List<SaleItemInput> items;
  const SaleInvoiceInput({
    required this.invoiceNumber,
    this.customerId,
    this.partyType = 'customer',
    this.partyId,
    this.paymentMethod = 'cash',
    this.discountMinor = 0,
    this.paidMinor = 0,
    required this.items,
  });
}
