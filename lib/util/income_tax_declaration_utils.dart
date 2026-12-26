import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:intl/intl.dart';

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

List<Invoice> sortInvoicesForIncomeTax(List<Invoice> invoices) {
  final sorted = List<Invoice>.from(invoices);
  sorted.sort((a, b) {
    final dueComparison = a.dueDate.compareTo(b.dueDate);
    if (dueComparison != 0) return dueComparison;

    final paidAtA = a.effectivePaidAt;
    final paidAtB = b.effectivePaidAt;
    if (paidAtA != null && paidAtB != null) {
      return paidAtA.compareTo(paidAtB);
    }

    return a.description.compareTo(b.description);
  });
  return sorted;
}

String formatIncomeTaxCompetence(DateTime dueDate) {
  return DateFormat('MM/yyyy').format(dueDate);
}

String formatIncomeTaxDueDate(DateTime dueDate) {
  return DateFormat('dd/MM/yyyy').format(dueDate);
}

String formatIncomeTaxPaidDate(DateTime? paidAt) {
  if (paidAt == null) return 'Nao informado';
  return DateFormat('dd/MM/yyyy').format(paidAt);
}

List<String> buildIncomeTaxCompetenceLabels(List<Invoice> invoices) {
  final sorted = sortInvoicesForIncomeTax(invoices);
  final labels = <String>[];
  final seen = <String>{};

  for (final invoice in sorted) {
    final label = formatIncomeTaxCompetence(invoice.dueDate);
    if (seen.add(label)) {
      labels.add(label);
    }
  }

  return labels;
}

String _joinWithConjunction(List<String> values) {
  if (values.isEmpty) return '';
  if (values.length == 1) return values.first;
  if (values.length == 2) return '${values[0]} e ${values[1]}';
  return '${values.sublist(0, values.length - 1).join(', ')} e ${values.last}';
}

String buildIncomeTaxPeriodDescription(List<Invoice> invoices) {
  final labels = buildIncomeTaxCompetenceLabels(invoices);
  if (labels.isEmpty) return 'ao periodo selecionado';
  if (labels.length == 1) {
    return 'à competência ${labels.first}';
  }
  return 'às competências ${_joinWithConjunction(labels)}';
}

String buildIncomeTaxCompetenceSummary(List<Invoice> invoices) {
  final labels = buildIncomeTaxCompetenceLabels(invoices);
  if (labels.isEmpty) return 'Nenhuma competencia selecionada';
  return _joinWithConjunction(labels);
}

int calculateIncomeTaxTotalCents(List<Invoice> invoices) {
  return invoices.fold<int>(0, (sum, invoice) => sum + invoice.value);
}

double calculateIncomeTaxTotalAmount(List<Invoice> invoices) {
  return calculateIncomeTaxTotalCents(invoices) / 100.0;
}

bool isIncomeTaxSelectableInvoice(Invoice invoice) {
  return invoice.status == 'paid';
}

bool isIncomeTaxBlockingInvoice(Invoice invoice, DateTime referenceDate) {
  if (invoice.isCompensationHold) return false;

  final today = _dayOnly(referenceDate);
  final dueDate = _dayOnly(invoice.dueDate);

  if (invoice.status == 'overdue') return true;
  if (invoice.status == 'pending' && dueDate.isBefore(today)) return true;
  return false;
}

bool isIncomeTaxFutureInvoice(Invoice invoice, DateTime referenceDate) {
  final today = _dayOnly(referenceDate);
  final dueDate = _dayOnly(invoice.dueDate);

  return invoice.status == 'pending' && !dueDate.isBefore(today);
}

String incomeTaxInvoiceStatusLabel(Invoice invoice, DateTime referenceDate) {
  if (invoice.status == 'paid') return 'Pago';
  if (invoice.status == 'canceled') return 'Cancelado';
  if (invoice.isCompensationHold) return 'Em compensação';
  if (isIncomeTaxBlockingInvoice(invoice, referenceDate)) return 'Em atraso';
  if (isIncomeTaxFutureInvoice(invoice, referenceDate)) {
    final dueDate = _dayOnly(invoice.dueDate);
    final today = _dayOnly(referenceDate);
    if (dueDate.isAtSameMomentAs(today)) return 'Vence hoje';
    return 'A vencer';
  }
  return invoice.status.toUpperCase();
}

String buildIncomeTaxPaymentChannelLabel(Invoice invoice) {
  if (isIncomeTaxManualInvoice(invoice)) {
    final method = (invoice.paymentMethod ?? '').trim();
    return method.isEmpty
        ? 'Pago antes do sistema'
        : 'Pago antes do sistema • $method';
  }
  final parts = <String>[];
  if ((invoice.paymentMethod ?? '').trim().isNotEmpty) {
    parts.add(invoice.paymentMethod!.trim().toUpperCase());
  }
  if ((invoice.gateway ?? '').trim().isNotEmpty) {
    parts.add(invoice.gateway!.trim().toUpperCase());
  }

  if (parts.isEmpty) return 'Canal nao informado';
  return parts.join(' • ');
}

// ------------------------------------------------ meses antes do sistema

/// Prefixo dos meses pagos antes de a escola usar o sistema. Eles não existem
/// no financeiro: entram só na declaração, informados pela gestão.
const String incomeTaxManualPrefix = 'manual:';

/// Só o que é despesa com educação entra na declaração.
const Map<String, String> incomeTaxManualCategories = {
  'tuition': 'Mensalidade',
  'enrollment': 'Matrícula',
};

const List<String> _monthNames = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

bool isIncomeTaxManualInvoice(Invoice invoice) =>
    invoice.id.startsWith(incomeTaxManualPrefix);

bool hasIncomeTaxManualInvoices(List<Invoice> invoices) =>
    invoices.any(isIncomeTaxManualInvoice);

/// Monta a mensalidade "de papel" que vai para a declaração e para o PDF.
Invoice buildIncomeTaxManualInvoice(FiscalManualItem item) {
  final year = int.parse(item.competence.substring(0, 4));
  final month = int.parse(item.competence.substring(5, 7));
  final category = incomeTaxManualCategories[item.category] ??
      FiscalManualItem.categories[item.category] ??
      'Mensalidade';
  return Invoice(
    id: item.id,
    description:
        '$category de ${_monthNames[month - 1]}/$year (paga antes do sistema)',
    value: item.amountCents,
    dueDate: DateTime(year, month, 10),
    status: 'paid',
    paidAt: item.paidAt,
    paidAmount: item.amountCents,
    paymentMethod: FiscalExternalPayment.methods[item.method] ?? item.method,
    collectionStatus: CollectionStatus.collectable,
  );
}

/// Mensalidades que já existem no financeiro (ou já foram incluídas) e por
/// isso não podem ser lançadas de novo como "antes do sistema".
Set<String> incomeTaxTakenManualIds(
  List<Invoice> systemInvoices,
  List<Invoice> manualInvoices,
) {
  final taken = <String>{
    for (final invoice in manualInvoices) invoice.id,
  };
  for (final invoice in systemInvoices) {
    if (invoice.status == 'canceled') continue;
    final competence = DateFormat('yyyy-MM').format(invoice.dueDate);
    taken.add('${incomeTaxManualPrefix}$competence:tuition');
  }
  return taken;
}
