import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/br_format.dart';

/// Filtros da aba Financeiro da ficha.
enum InvoiceFilter {
  all('Todas'),
  paid('Pagas'),
  withoutNote('Sem nota'),
  overdue('Em atraso'),
  upcoming('A vencer'),
  canceled('Canceladas');

  final String label;
  const InvoiceFilter(this.label);
}

DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

bool isInvoiceOverdue(Invoice invoice, {DateTime? now}) =>
    invoice.status == 'overdue' ||
    invoice.status == 'pending' &&
        _day(invoice.dueDate).isBefore(_day(now ?? DateTime.now()));

/// Pagas, Em atraso, A vencer ou Canceladas; null para situações fora delas.
InvoiceFilter? invoiceSituation(Invoice invoice, {DateTime? now}) {
  if (invoice.status == 'paid') return InvoiceFilter.paid;
  if (invoice.status == 'canceled') return InvoiceFilter.canceled;
  if (isInvoiceOverdue(invoice, now: now)) return InvoiceFilter.overdue;
  if (invoice.status == 'pending') return InvoiceFilter.upcoming;
  return null;
}

/// Nota da cobrança: a que vale (emitida ou em andamento) ou, sem ela, a
/// última recusada.
FiscalDocument? noteFor(Invoice invoice, List<FiscalDocument>? notes) {
  FiscalDocument? rejected;
  for (final note in notes ?? const <FiscalDocument>[]) {
    if (!note.invoiceIds.contains(invoice.id)) continue;
    if (note.active &&
        (note.status == FiscalDocumentStatus.issued ||
            note.status == FiscalDocumentStatus.processing)) {
      return note;
    }
    if (rejected == null && note.status == FiscalDocumentStatus.rejected) {
      rejected = note;
    }
  }
  return rejected;
}

bool hasValidNote(Invoice invoice, List<FiscalDocument>? notes) {
  final status = noteFor(invoice, notes)?.status;
  return status == FiscalDocumentStatus.issued ||
      status == FiscalDocumentStatus.processing;
}

bool matchesInvoiceFilter(
        Invoice invoice, InvoiceFilter filter, List<FiscalDocument>? notes,
        {DateTime? now}) =>
    switch (filter) {
      InvoiceFilter.all => true,
      InvoiceFilter.withoutNote => notes != null &&
          invoice.status == 'paid' &&
          invoice.value > 0 &&
          !hasValidNote(invoice, notes),
      _ => invoiceSituation(invoice, now: now) == filter,
    };

const invoiceMethodLabels = {
  'pix': 'Pix',
  'boleto': 'Boleto',
  'credit_card': 'Cartão de crédito',
  'bank_transfer': 'Transferência',
  'cash': 'Dinheiro',
  'card_machine': 'Maquininha',
  'negotiation': 'Negociação',
  'other': 'Outro',
};

String invoiceMethodLabel(Invoice invoice) {
  final manual = invoice.manualPayment;
  if (manual?.enabled == true) {
    final method = invoiceMethodLabels[manual?.method] ?? '';
    return method.isEmpty ? 'Baixa manual' : 'Baixa manual ($method)';
  }
  return invoiceMethodLabels[invoice.paymentMethod] ??
      invoice.paymentMethod ??
      '';
}

/// "Dezembro/2026" na mensalidade; o resto leva o nome da cobrança.
String invoiceTitle(Invoice invoice) => invoiceCategory(invoice) == 'tuition'
    ? invoiceCompetence(invoice).longLabel
    : invoiceReferenceLabel(invoice);

/// "Paga em 08/12 · Pix", "Venceu em 10/11", "Vence em 10/01".
String invoiceDetail(Invoice invoice, {DateTime? now}) {
  switch (invoiceSituation(invoice, now: now)) {
    case InvoiceFilter.paid:
      final paidAt = invoice.effectivePaidAt;
      return [
        paidAt == null ? 'Paga' : 'Paga em ${formatShortDay(paidAt.toLocal())}',
        invoiceMethodLabel(invoice),
      ].where((part) => part.isNotEmpty).join(' · ');
    case InvoiceFilter.canceled:
      return 'Cancelada';
    case InvoiceFilter.overdue:
      return 'Venceu em ${formatDay(invoice.dueDate)}';
    case InvoiceFilter.upcoming:
      return 'Vence em ${formatDay(invoice.dueDate)}';
    default:
      return 'Em andamento';
  }
}

/// Recusadas no topo; depois, da competência mais nova para a mais antiga.
List<FiscalDocument> sortNotes(List<FiscalDocument> notes) => [...notes]..sort(
    (a, b) {
      int rank(FiscalDocument note) =>
          note.status == FiscalDocumentStatus.rejected ? 0 : 1;
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      final byMonth = b.competence.compareTo(a.competence);
      if (byMonth != 0) return byMonth;
      return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
    },
  );
