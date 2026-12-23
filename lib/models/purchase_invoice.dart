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
  final int? supplierId;
  final String partyType;
  final int? partyId;
  final String paymentMethod;
  final int discountMinor;
  final int paidMinor;
  final List<PurchaseItemInput> items;
  const PurchaseInvoiceInput({
    required this.invoiceNumber,
    this.supplierId,
    this.partyType = 'supplier',
    this.partyId,
    this.paymentMethod = 'cash',
    this.discountMinor = 0,
    this.paidMinor = 0,
    required this.items,
  });
}
