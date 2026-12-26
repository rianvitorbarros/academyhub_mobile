import 'dart:typed_data';

import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/util/overdue_invoices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Invoice _invoice(String id, String status, DateTime due) => Invoice.fromJson({
      '_id': id,
      'description': 'Mensalidade',
      'value': 56000,
      'dueDate': due.toIso8601String(),
      'status': status,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('pt_BR'));

  final today = DateTime(2026, 7, 15, 10);
  final invoices = [
    _invoice('jul', 'pending', DateTime(2026, 7, 10)),
    _invoice('mai', 'overdue', DateTime(2026, 5, 10)),
    _invoice('hoje', 'pending', DateTime(2026, 7, 15)),
    _invoice('ago', 'pending', DateTime(2026, 8, 10)),
    _invoice('jun', 'paid', DateTime(2026, 6, 10)),
    _invoice('abr', 'canceled', DateTime(2026, 4, 10)),
  ];

  test('só as vencidas e não pagas contam, da mais antiga para a mais nova',
      () {
    expect(overdueInvoices(invoices, today: today).map((i) => i.id),
        ['mai', 'jul']);
  });

  test('com atraso não libera e diz quais são', () async {
    await expectLater(
      requireNothingOverdue(() async => invoices, today: today),
      throwsA(isA<OverdueInvoicesException>()
          .having((e) => e.invoices.length, 'quantidade', 2)),
    );
  });

  test('sem conseguir consultar também não libera', () async {
    await expectLater(
      requireNothingOverdue(() async => throw Exception('fora do ar')),
      throwsA(isA<FinancialCheckUnavailableException>()),
    );
  });

  test('o próprio gerador recusa aluno em atraso e aceita em dia', () async {
    final student = Student.fromJson({'_id': 'a', 'fullName': 'Aluna Exemplo'});
    final school =
        SchoolModel(id: '', name: 'Escola Exemplo', legalName: 'Escola');
    Future<Uint8List> generate(List<Invoice> list) => PdfGeneratorService()
        .generateNothingPendingPdf(student, '6º Ano', school, invoices: list);
    await expectLater(
        generate([_invoice('x', 'pending', DateTime(2020, 1, 10))]),
        throwsA(isA<OverdueInvoicesException>()));
    expect(await generate([_invoice('y', 'paid', DateTime(2020, 1, 10))]),
        isNotEmpty);
  });
}
