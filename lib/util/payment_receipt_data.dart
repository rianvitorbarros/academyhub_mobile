import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:intl/intl.dart' as intl;

/// Uma cobrança do recibo, com o que foi recebido por ela.
class PaymentReceiptItem {
  final String description;
  final BillingCompetence competence;
  final DateTime? paidAt;
  final int cents;

  /// Mensalidades entram na grade do ano; o resto, em "Outros itens".
  final bool isTuition;

  const PaymentReceiptItem({
    required this.description,
    required this.competence,
    required this.paidAt,
    required this.cents,
    this.isTuition = true,
  });

  factory PaymentReceiptItem.fromInvoice(Invoice invoice) => PaymentReceiptItem(
        description: invoiceReferenceLabel(invoice),
        competence: invoiceCompetence(invoice),
        paidAt: invoice.effectivePaidAt?.toLocal(),
        cents: invoiceReceivedCents(invoice),
        isTuition: invoiceCategory(invoice) == 'tuition',
      );

  int get year => competence.year;
  String get monthShort => competence.monthShort;
}

/// O que o recibo mostra sobre as cobranças escolhidas.
class PaymentReceiptData {
  final int amountCents;
  final String reference;
  final String competence;
  final String paymentDate;
  final List<int> years;

  /// Cada cobrança, em ordem de competência.
  final List<PaymentReceiptItem> items;

  const PaymentReceiptData({
    required this.amountCents,
    required this.reference,
    required this.competence,
    required this.paymentDate,
    required this.years,
    required this.items,
  });

  factory PaymentReceiptData.fromInvoices(Iterable<Invoice> invoices) {
    final selected = invoices.toList()
      ..sort((a, b) =>
          invoiceCompetence(a).key.compareTo(invoiceCompetence(b).key));
    final competences =
        selected.map(invoiceCompetence).toSet().toList(growable: false);
    final dates = {
      for (final invoice in selected)
        invoiceCompetence(invoice).longLabel: receiptPaymentDate(invoice)
    };

    return PaymentReceiptData(
      amountCents: selected.fold(
          0, (total, invoice) => total + invoiceReceivedCents(invoice)),
      reference: selected.map(invoiceReferenceLabel).join(', '),
      competence: competences.map((item) => item.longLabel).join(', '),
      paymentDate: dates.values.toSet().length <= 1
          ? (dates.values.firstOrNull ?? 'Não informada')
          : dates.entries
              .map((entry) => '${entry.key}: ${entry.value}')
              .join('; '),
      years: competences.map((item) => item.year).toSet().toList()..sort(),
      items: selected.map(PaymentReceiptItem.fromInvoice).toList(),
    );
  }
}

/// A referência já diz o mês e o ano de todas as competências pagas? Quando não
/// diz ("Material didático"), o recibo mostra a competência à parte.
bool referenceCoversCompetence(String reference, String competence) {
  final text = reference.toLowerCase();
  return competence
      .toLowerCase()
      .split(',')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .every((item) =>
          text.contains(item) || text.contains(item.replaceFirst('/', ' de ')));
}

String receiptPaymentDate(Invoice invoice) {
  final date = invoice.effectivePaidAt;
  return date == null
      ? 'Não informada'
      : intl.DateFormat('dd/MM/yyyy').format(date.toLocal());
}

/// O próprio aluno, quando ele é o responsável financeiro.
Tutor studentAsPayer(Student student) => Tutor(
      id: student.id,
      fullName: student.fullName,
      cpf: student.cpf,
      email: student.email,
      phoneNumber: student.phoneNumber ?? '',
      birthDate: student.birthDate,
      gender: student.gender,
      nationality: student.nationality,
      address: student.address,
      schoolId: student.schoolId,
      financialScore: TutorFinancialScore.fromJson(null),
    );

/// Quem pode constar como pagador no recibo; o primeiro é o sugerido.
List<Tutor> receiptPayers(Student student) {
  final tutors = student.tutors.map((link) => link.tutorInfo).toList();
  if (student.financialResp == 'STUDENT') {
    return [studentAsPayer(student), ...tutors];
  }
  final main =
      tutors.indexWhere((tutor) => tutor.id == student.financialTutorId);
  if (main > 0) tutors.insert(0, tutors.removeAt(main));
  return tutors;
}
