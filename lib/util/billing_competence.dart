import 'package:academyhub_mobile/model/invoice_model.dart';

/// Regras de competência das cobranças (mês/ano a que se referem). Espelham a
/// API (invoiceCompetence.util.js), que é quem decide em caso de divergência.

const List<String> _monthNames = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

const Map<String, String> chargeCategoryLabels = {
  'tuition': 'Mensalidade',
  'enrollment': 'Matrícula',
  'material': 'Material didático',
  'uniform': 'Uniforme',
  'event': 'Passeio ou evento',
  'other': 'Outra cobrança',
};

class BillingCompetence {
  final int year;
  final int month;

  const BillingCompetence(this.year, this.month);

  /// "2027-01", formato usado pela API.
  String get key => '$year-${month.toString().padLeft(2, '0')}';

  /// "Janeiro/2027"
  String get longLabel => '${_monthNames[month - 1]}/$year';

  /// "Jan"
  String get monthShort => _monthNames[month - 1].substring(0, 3);

  /// "Jan/2027"
  String get shortLabel => '$monthShort/$year';

  /// Vencimento no dia escolhido, limitado ao último dia do mês.
  DateTime dueDate(int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }

  @override
  bool operator ==(Object other) =>
      other is BillingCompetence && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// Faturas antigas não têm competência gravada: vale o mês do vencimento.
BillingCompetence invoiceCompetence(Invoice invoice) {
  final match =
      RegExp(r'^(\d{4})-(\d{2})$').firstMatch(invoice.competence ?? '');
  final month = int.tryParse(match?.group(2) ?? '') ?? 0;
  if (match != null && month >= 1 && month <= 12) {
    return BillingCompetence(int.parse(match.group(1)!), month);
  }
  return BillingCompetence(invoice.dueDate.year, invoice.dueDate.month);
}

String inferChargeCategory(String description) {
  const accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'ê': 'e',
    'í': 'i',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ç': 'c',
  };
  final text = description
      .toLowerCase()
      .split('')
      .map((char) => accents[char] ?? char)
      .join();
  bool has(String pattern) => RegExp(pattern).hasMatch(text);
  if (has('mensalidade|parcela')) return 'tuition';
  if (has('rematricula|matricula')) return 'enrollment';
  if (has('acordo|negocia')) return 'negotiation';
  if (has('material|apostila|livro')) return 'material';
  if (has('uniforme|farda')) return 'uniform';
  if (has('passeio|excursao|evento|festa|formatura')) return 'event';
  return 'other';
}

String invoiceCategory(Invoice invoice) =>
    invoice.category ?? inferChargeCategory(invoice.description);

/// Mesmo tipo de cobrança. Fatura antiga com descrição que não revela o tipo
/// também conta como mensalidade, para não cobrar o mês duas vezes.
bool invoiceMatchesCategory(Invoice invoice, String category) {
  final current = invoiceCategory(invoice);
  if (current == category) return true;
  return category == 'tuition' &&
      invoice.category == null &&
      current == 'other';
}

/// "Mensalidade Janeiro/2027", para o recibo e as listas.
String invoiceReferenceLabel(Invoice invoice) {
  final competence = invoiceCompetence(invoice).longLabel;
  final category = invoiceCategory(invoice);
  if (category == 'tuition') return 'Mensalidade $competence';
  final description = invoice.description.trim();
  if (description.isEmpty) return 'Cobrança $competence';
  if (description.contains(competence)) return description;
  return '$description ($competence)';
}

/// Valor recebido, em centavos: o informado na baixa manual ou, quando o
/// pagamento veio pelo banco, o valor da cobrança.
int invoiceReceivedCents(Invoice invoice) {
  final manual = invoice.manualPayment;
  final amount = manual?.enabled == true ? manual?.amount ?? 0 : 0;
  return amount > 0 ? amount : invoice.value;
}

enum MonthBillingStatus { available, generated, paid, review }

class MonthBilling {
  final MonthBillingStatus status;
  final Invoice? invoice;

  const MonthBilling(this.status, [this.invoice]);

  bool get isAvailable => status == MonthBillingStatus.available;
}

String _normalizedStatus(String status) =>
    status.trim().toLowerCase().replaceAll('_', '-');

bool isActiveInvoiceStatus(String status) => const {
      'pending',
      'open',
      'overdue',
      'paid',
      'processing',
      'generated',
      'waiting',
      'active',
    }.contains(_normalizedStatus(status));

bool isInactiveInvoiceStatus(String status) => const {
      'canceled',
      'cancelled',
      'refunded',
      'void',
      'deleted',
      'failed',
    }.contains(_normalizedStatus(status));

/// Situação dos 12 meses do ano para um aluno e um tipo de cobrança.
Map<int, MonthBilling> billingByMonth({
  required Iterable<Invoice> invoices,
  required String studentId,
  required int year,
  required String category,
}) {
  final byMonth = <int, Map<String, Invoice>>{};
  for (final invoice in invoices) {
    if (invoice.student?.id != studentId) continue;
    if (isInactiveInvoiceStatus(invoice.status)) continue;
    final competence = invoiceCompetence(invoice);
    if (competence.year != year) continue;
    if (!invoiceMatchesCategory(invoice, category)) continue;
    // Por id: a mesma fatura pode chegar pela lista e pelo aviso em tempo real.
    (byMonth[competence.month] ??= {})[invoice.id] = invoice;
  }

  return {
    for (var month = 1; month <= 12; month++)
      month: _monthBilling(byMonth[month]?.values.toList() ?? const []),
  };
}

MonthBilling _monthBilling(List<Invoice> invoices) {
  if (invoices.isEmpty) return const MonthBilling(MonthBillingStatus.available);
  final first = invoices.first;
  if (invoices.length > 1 || !isActiveInvoiceStatus(first.status)) {
    return MonthBilling(MonthBillingStatus.review, first);
  }
  return MonthBilling(
    _normalizedStatus(first.status) == 'paid'
        ? MonthBillingStatus.paid
        : MonthBillingStatus.generated,
    first,
  );
}

/// Valor combinado para um mês específico (oferta de pagamento antecipado).
class BillingMonthValue {
  final int valueCents;
  final String label;

  const BillingMonthValue(this.valueCents, this.label);
}

class BillingYear {
  final int year;
  final String? className;
  final String? gradeName;
  final int? valueCents;
  final String? valueLabel;
  final Map<int, BillingMonthValue> monthValues;

  /// A rematrícula para este ano já foi aprovada pela escola.
  final bool reEnrollmentApproved;

  const BillingYear({
    required this.year,
    this.className,
    this.gradeName,
    this.valueCents,
    this.valueLabel,
    this.monthValues = const {},
    this.reEnrollmentApproved = false,
  });

  factory BillingYear.fromJson(Map<String, dynamic> json) {
    final monthValues = <int, BillingMonthValue>{};
    for (final item in (json['monthValues'] as List? ?? const [])) {
      if (item is! Map) continue;
      final month = (item['month'] as num?)?.toInt();
      final cents = (item['valueCents'] as num?)?.toInt();
      if (month == null || cents == null) continue;
      monthValues[month] =
          BillingMonthValue(cents, (item['label'] ?? '').toString());
    }
    return BillingYear(
      year: (json['year'] as num).toInt(),
      className: json['className']?.toString(),
      gradeName: json['gradeName']?.toString(),
      valueCents: (json['valueCents'] as num?)?.toInt(),
      valueLabel: json['valueLabel']?.toString(),
      monthValues: monthValues,
      reEnrollmentApproved: json['reEnrollmentApproved'] == true,
    );
  }
}

/// Anos letivos em que o aluno pode ser cobrado, com turma e valor sugerido.
class BillingContext {
  final int currentYear;
  final List<BillingYear> years;

  const BillingContext({required this.currentYear, required this.years});

  factory BillingContext.fromJson(Map<String, dynamic> json) => BillingContext(
        currentYear: (json['currentYear'] as num).toInt(),
        years: [
          for (final item in (json['years'] as List? ?? const []))
            if (item is Map)
              BillingYear.fromJson(Map<String, dynamic>.from(item)),
        ],
      );

  BillingYear? yearOf(int year) {
    for (final item in years) {
      if (item.year == year) return item;
    }
    return null;
  }
}
