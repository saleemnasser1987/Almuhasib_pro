class SaleItemInput {
  final int productId;
  final String description;
  final int qtyMilli;
  final int unitPriceMinor;

  const SaleItemInput({
    required this.productId,
    required this.description,
    required this.qtyMilli,
    required this.unitPriceMinor,
  });

  int get lineTotalMinor => ((qtyMilli * unitPriceMinor) / 1000).round();
}

class SaleInvoiceDraft {
  final String invoiceNumber;
  final int? customerId;
  final String partyType;
  final int? partyId;
  final String paymentMethod;
  final String? partialPaymentMethod; // 'cash' | 'bank' for credit invoices with partial payment
  final int discountMinor;
  final int paidMinor;
  final List<SaleItemInput> items;

  const SaleInvoiceDraft({
    required this.invoiceNumber,
    this.customerId,
    this.partyType = 'customer',
    this.partyId,
    this.paymentMethod = 'cash',
    this.partialPaymentMethod,
    this.discountMinor = 0,
    required this.paidMinor,
    required this.items,
  });
}

class PostedSaleResult {
  final int saleId;
  final int journalEntryId;
  final int subtotalMinor;
  final int discountMinor;
  final int totalMinor;
  final int paidMinor;

  const PostedSaleResult({
    required this.saleId,
    required this.journalEntryId,
    required this.subtotalMinor,
    required this.discountMinor,
    required this.totalMinor,
    required this.paidMinor,
  });
}
