import 'dart:convert';

import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/grade_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/services/official_document_pdf_layout.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/currency_words.dart';
import 'package:academyhub_mobile/util/payment_receipt_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

typedef _Slot = ({double left, double bottom, double width, double height});

/// Quadros do carimbo na mesma forma em que os assinadores os procuram.
List<_Slot> _slots(Uint8List bytes) => RegExp(
      r'/Rect\[([\d.]+) ([\d.]+) ([\d.]+) ([\d.]+)\][^\n]*'
      '${RegExp.escape(officialSignatureSlotUri)}',
    ).allMatches(latin1.decode(bytes)).map((match) {
      final [
        left,
        bottom,
        right,
        top
      ] = [for (var i = 1; i <= 4; i++) double.parse(match.group(i)!)];
      return (
        left: left,
        bottom: bottom,
        width: right - left,
        height: top - bottom,
      );
    }).toList();

int _pageCount(Uint8List bytes) =>
    RegExp(r'/Type/Page(?!s)').allMatches(latin1.decode(bytes)).length;

PaymentReceiptItem _tuition(int year, int month, {int cents = 65000}) =>
    PaymentReceiptItem(
      description: 'Mensalidade',
      competence: BillingCompetence(year, month),
      paidAt: DateTime(year, month, 8),
      cents: cents,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('pt_BR'));

  final service = PdfGeneratorService();
  final student = Student.fromJson({
    '_id': 'aluna',
    'fullName': 'Aluna Exemplo',
    'enrollmentNumber': '2026000123',
    'birthDate': '2013-04-10',
    'gender': 'Feminino',
  });
  final tutor = Tutor.fromJson({
    '_id': 'mae',
    'fullName': 'Mãe Exemplo',
    'birthDate': '1985-05-20',
  });
  final school = SchoolModel(
    id: 'escola',
    name: 'Escola Exemplo',
    legalName: 'Escola Exemplo Ltda.',
    cnpj: '00.000.000/0001-00',
    inepCode: '00000000',
    authorizationProtocol: '0000/0000',
  );

  List<Invoice> invoices(int count) => [
        for (var index = 0; index < count; index++)
          Invoice.fromJson({
            '_id': 'mensalidade-$index',
            'description': 'Mensalidade',
            'value': 65000,
            'dueDate': DateTime.utc(2026, index + 1, 10).toIso8601String(),
            'paidAt': DateTime.utc(2026, index + 1, 8).toIso8601String(),
            'status': 'paid',
          }),
      ];

  AcademicRecord record(int grade, {int subjects = 9, String notes = ''}) =>
      AcademicRecord(
        id: 'ano-$grade',
        gradeLevel: '$gradeº Ano',
        schoolYear: 2018 + grade,
        schoolName: 'Escola Exemplo',
        city: 'Belém',
        state: 'PA',
        grades: [
          for (var index = 0; index < subjects; index++)
            Grade(subjectName: 'Componente $index', gradeValue: '8.0'),
        ],
        finalResult: 'Aprovado',
        observations: notes,
      );

  Future<Uint8List> receipt({
    String reference = 'Mensalidade Janeiro/2027',
    String competence = 'Janeiro/2027',
    String paymentDate = '08/12/2026',
  }) =>
      service.generatePaymentReceipt(
        student: student,
        payerTutor: tutor,
        amount: 650,
        referenceText: reference,
        competence: competence,
        paymentDate: paymentDate,
        receiptNumber: '1',
        gradeName: '8º Ano',
        academicYear: '2027',
        school: school,
      );

  Future<Uint8List> itemizedReceipt(List<PaymentReceiptItem> items) =>
      service.generatePaymentReceipt(
        student: student,
        payerTutor: tutor,
        amount: items.fold(0, (total, item) => total + item.cents) / 100,
        referenceText: items.map((item) => item.description).join(', '),
        competence: items.map((item) => item.competence.longLabel).join(', '),
        paymentDate: '08/12/2026',
        receiptNumber: '1',
        gradeName: '8º Ano',
        academicYear: '2026',
        items: items,
        currentGradeName: '8º Ano',
        school: school,
      );

  group('etiqueta do ano', () {
    test('mostra um ano ou o intervalo entre o primeiro e o último', () {
      expect(officialYearLabel([2026]), '2026');
      expect(officialYearLabel([2027, 2026, 2026]), '2026/27');
      expect(officialYearLabel([2024, 2025, 2026]), '2024/26');
      expect(officialYearLabel([null, 0]), isNull);
    });

    test('lê os anos da competência, sem confundir com outros números', () {
      expect(yearsInText('Dezembro/2026, Janeiro/2027'), [2026, 2027]);
      expect(yearsInText('Recibo 120260'), isEmpty);
    });
  });

  test('só repete a competência quando a referência não diz mês e ano', () {
    expect(
      referenceCoversCompetence('Mensalidade Janeiro/2027', 'Janeiro/2027'),
      isTrue,
    );
    expect(
      referenceCoversCompetence(
          'Mensalidade de janeiro de 2027', 'Janeiro/2027'),
      isTrue,
    );
    expect(referenceCoversCompetence('Material didático', 'Janeiro/2027'),
        isFalse);
    expect(
      referenceCoversCompetence(
          'Mensalidade Dezembro/2026', 'Dezembro/2026, Janeiro/2027'),
      isFalse,
    );
  });

  testWidgets('todos os documentos reservam a área livre do carimbo',
      (tester) async {
    final documents = <String, Uint8List>{
      'matrícula':
          await service.generateEnrollmentConfirmation(student, school),
      'cursando': await service.generateEnrollmentStatusPdf(
          student, '8º Ano', school,
          academicYear: 2026),
      'nada consta': await service.generateNothingPendingPdf(
          student, '8º Ano', school,
          invoices: const []),
      'IRPF': await service.generateIncomeTaxPdf(
          student, tutor, invoices(12), school),
      'recibo': await receipt(),
    };
    documents.forEach((name, bytes) {
      expect(_pageCount(bytes), 1, reason: name);
      final slot = _slots(bytes).single;
      expect(slot.width, closeTo(240, .1), reason: name);
      expect(slot.height, closeTo(42, .1), reason: name);
      // Sempre no mesmo lugar: 750 pt a partir do topo da folha.
      expect(slot.bottom, closeTo(841.89 - 750, 2.5), reason: name);
    });

    for (final (name, records) in [
      ('retrato', [record(6)]),
      ('paisagem', [for (var grade = 1; grade <= 8; grade++) record(grade)]),
      ('página cheia', [record(6, subjects: 17), record(7, subjects: 17)]),
      ('observação longa', [record(6, notes: 'Observação registrada. ' * 90)]),
    ]) {
      final slot = _slots(
              await service.generateSchoolTranscript(student, records, school))
          .single;
      // O assinador exige 120 x 24 depois de recuar 2 pt de cada lado.
      expect(slot.width, greaterThan(200), reason: name);
      expect(slot.height, closeTo(42, .1), reason: name);
    }
  });

  testWidgets('conteúdo que não cabe continua na página seguinte',
      (tester) async {
    final incomeTax = await service.generateIncomeTaxPdf(
        student, tutor, invoices(40), school);
    expect(_pageCount(incomeTax), 2);
    expect(_slots(incomeTax), hasLength(1));

    final longReceipt = await itemizedReceipt([
      for (var year = 2020; year < 2027; year++)
        for (var month = 1; month <= 12; month++) _tuition(year, month),
    ]);
    expect(_pageCount(longReceipt), greaterThan(1));
    expect(_slots(longReceipt), hasLength(1));
  });

  testWidgets('recibo com até 36 mensalidades cabe em uma página',
      (tester) async {
    List<PaymentReceiptItem> months(int year, [int from = 1, int to = 12]) => [
          for (var month = from; month <= to; month++) _tuition(year, month),
        ];
    final material = PaymentReceiptItem(
      description: 'Material didático (Janeiro/2026)',
      competence: const BillingCompetence(2026, 1),
      paidAt: null,
      cents: 45000,
      isTuition: false,
    );
    for (final (name, items, pages) in [
      ('2', months(2026, 1, 2), 1),
      ('12', months(2026), 1),
      ('13', [...months(2026), _tuition(2027, 1)], 1),
      ('36 em 3 anos', [2024, 2025, 2026].expand(months).toList(), 1),
      (
        '36 em 4 anos',
        [
          ...months(2023, 7),
          ...months(2024),
          ...months(2025),
          ...months(2026, 1, 6)
        ],
        1
      ),
      ('48', [2023, 2024, 2025, 2026].expand(months).toList(), 2),
      ('com material', [...months(2026, 1, 3), material], 1),
      ('só outros itens', [material, material], 1),
    ]) {
      final bytes = await itemizedReceipt(items);
      expect(_pageCount(bytes), pages, reason: name);
      final slot = _slots(bytes).single;
      expect(slot.width, closeTo(240, .1), reason: name);
      expect(slot.height, closeTo(42, .1), reason: name);
    }
  });

  test('valor por extenso usa acentos e o "e" entre os grupos', () {
    const expected = {
      1: 'um centavo',
      100: 'um real',
      10000: 'cem reais',
      60350: 'seiscentos e três reais e cinquenta centavos',
      100000: 'mil reais',
      108000: 'mil e oitenta reais',
      150000: 'mil e quinhentos reais',
      198000: 'mil novecentos e oitenta reais',
      780000: 'sete mil e oitocentos reais',
      2340000: 'vinte e três mil e quatrocentos reais',
      10100500: 'cento e um mil e cinco reais',
      100000000: 'um milhão de reais',
      230000000: 'dois milhões e trezentos mil reais',
      123456789: 'um milhão duzentos e trinta e quatro mil quinhentos e '
          'sessenta e sete reais e oitenta e nove centavos',
    };
    expected.forEach((cents, words) => expect(currencyInWords(cents), words));
  });
}
