import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/external_payment_helper.dart';
import 'package:academyhub_mobile/util/payment_receipt_data.dart';
import 'package:flutter_test/flutter_test.dart';

Invoice _invoice(
  String id, {
  String description = 'Mensalidade - Aluna',
  String status = 'pending',
  String? competence,
  String? category,
  required DateTime dueDate,
  DateTime? paidAt,
  int value = 50000,
  InvoiceManualPayment? manualPayment,
}) =>
    Invoice(
      id: id,
      student: InvoiceStudent(id: 'aluna', fullName: 'Aluna'),
      description: description,
      competence: competence,
      category: category,
      value: value,
      dueDate: dueDate,
      paidAt: paidAt,
      status: status,
      manualPayment: manualPayment,
      collectionStatus: CollectionStatus.collectable,
    );

Map<int, MonthBilling> _months(List<Invoice> invoices, int year,
        {String category = 'tuition'}) =>
    billingByMonth(
        invoices: invoices, studentId: 'aluna', year: year, category: category);

void main() {
  test('meses de 2026 não ocupam os mesmos meses de 2027', () {
    final invoices = [
      _invoice('antiga', dueDate: DateTime.utc(2026, 1, 10)),
      _invoice('paga',
          status: 'paid',
          competence: '2027-01',
          category: 'tuition',
          dueDate: DateTime.utc(2027, 1, 10)),
    ];
    expect(_months(invoices, 2026)[1]!.status, MonthBillingStatus.generated);
    expect(_months(invoices, 2027)[1]!.status, MonthBillingStatus.paid);
    expect(_months(invoices, 2027)[2]!.isAvailable, isTrue);
  });

  test('cancelada libera o mês, tipo diferente não ocupa e duplicada é revisão',
      () {
    final due = DateTime.utc(2027, 1, 10);
    expect(
        _months([_invoice('c', status: 'canceled', dueDate: due)], 2027)[1]!
            .isAvailable,
        isTrue);
    final material =
        _invoice('m', description: 'Taxa de Material', dueDate: due);
    expect(_months([material], 2027)[1]!.isAvailable, isTrue);
    expect(_months([material], 2027, category: 'material')[1]!.status,
        MonthBillingStatus.generated);
    final first = _invoice('1', dueDate: due);
    // A mesma fatura recebida duas vezes não é duplicidade.
    expect(
        _months([first, first], 2027)[1]!.status, MonthBillingStatus.generated);
    expect(_months([first, _invoice('2', dueDate: due)], 2027)[1]!.status,
        MonthBillingStatus.review);
  });

  test('vencimento respeita o último dia do mês', () {
    expect(const BillingCompetence(2027, 2).dueDate(31), DateTime(2027, 2, 28));
    expect(const BillingCompetence(2027, 1).key, '2027-01');
    expect(const BillingCompetence(2027, 1).shortLabel, 'Jan/2027');
  });

  test('recibo mostra competência com ano, data real e valor pago', () {
    final receipt = PaymentReceiptData.fromInvoices([
      _invoice(
        'jan',
        description: 'Mensalidade Janeiro/2027 - Aluna',
        status: 'paid',
        competence: '2027-01',
        category: 'tuition',
        dueDate: DateTime.utc(2027, 1, 10),
        paidAt: DateTime.utc(2026, 12, 15, 12),
        manualPayment: InvoiceManualPayment(enabled: true, amount: 48000),
      ),
    ]);
    expect(receipt.reference, 'Mensalidade Janeiro/2027');
    expect(receipt.competence, 'Janeiro/2027');
    expect(receipt.paymentDate, '15/12/2026');
    expect(receipt.amountCents, 48000);
    expect(receipt.years, [2027]);
  });

  test('recibo de vários meses separa as datas de pagamento', () {
    final receipt = PaymentReceiptData.fromInvoices([
      for (final month in [2, 1])
        _invoice('$month',
            status: 'paid',
            dueDate: DateTime.utc(2027, month, 10),
            paidAt: DateTime.utc(2026, 12, 10 + month, 12)),
    ]);
    expect(receipt.competence, 'Janeiro/2027, Fevereiro/2027');
    expect(receipt.paymentDate,
        'Janeiro/2027: 11/12/2026; Fevereiro/2027: 12/12/2026');
    expect(receipt.amountCents, 100000);
  });

  test('recibo discrimina cada cobrança pelo ano da competência', () {
    final receipt = PaymentReceiptData.fromInvoices([
      _invoice('jan',
          status: 'paid',
          category: 'tuition',
          competence: '2027-01',
          dueDate: DateTime.utc(2027, 1, 10),
          paidAt: DateTime.utc(2026, 12, 22, 12)),
      _invoice('material',
          description: 'Material didático',
          status: 'paid',
          category: 'material',
          competence: '2026-12',
          dueDate: DateTime.utc(2026, 12, 10),
          paidAt: DateTime.utc(2026, 12, 8, 12)),
    ]);
    final [material, january] = receipt.items;
    expect(january.year, 2027);
    expect(january.paidAt!.year, 2026);
    expect(january.isTuition, isTrue);
    expect(material.isTuition, isFalse);
    expect(material.cents + january.cents, receipt.amountCents);
  });

  test('lê valores em reais sem perder centavos', () {
    expect(parseCurrencyToCents('579,99'), 57999);
    expect(parseCurrencyToCents('1.250,90'), 125090);
    expect(parseCurrencyToCents('0'), isNull);
  });
}
