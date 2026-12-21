class PurchaseItemInput {
  final int productId;
  final String description;
  final int qtyMilli;
  final int unitCostMinor;

  const PurchaseItemInput({
    required this.productId,
    required this.description,
    required this.qtyMilli,
    required this.unitCostMinor,
  });

  int get lineTotalMinor => ((qtyMilli * unitCostMinor) / 1000).round();
}

class PurchaseInvoiceDraft {
  final String invoiceNumber;
  final int? supplierId;
  final String partyType;
  final int? partyId;
  final String paymentMethod;
  final String? partialPaymentMethod; // 'cash' | 'bank' for credit invoices with partial payment
  final int discountMinor;
  final int paidMinor;
  final List<PurchaseItemInput> items;

  const PurchaseInvoiceDraft({
    required this.invoiceNumber,
    this.supplierId,
    this.partyType = 'supplier',
    this.partyId,
    this.paymentMethod = 'cash',
    this.partialPaymentMethod,
    this.discountMinor = 0,
    required this.paidMinor,
    required this.items,
  });
}

class PostedPurchaseResult {
  final int purchaseId;
  final int journalEntryId;
  final int subtotalMinor;
  final int discountMinor;
  final int totalMinor;
  final int paidMinor;

  const PostedPurchaseResult({
    required this.purchaseId,
    required this.journalEntryId,
    required this.subtotalMinor,
    required this.discountMinor,
    required this.totalMinor,
    required this.paidMinor,
  });
}
