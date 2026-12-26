import 'dart:convert';
import 'dart:io';

import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Uint8List> receipt({
    String student = 'Aluna Teste',
    String payer = 'Mãe Teste',
    String reference = 'Mensalidade Janeiro/2027',
    String legalName = 'Escola Exemplo Ltda.',
  }) async {
    await initializeDateFormatting('pt_BR');
    final logo = await rootBundle.load('lib/assets/icon.png');
    return PdfGeneratorService().generatePaymentReceipt(
      student: Student.fromJson({
        '_id': 'aluna',
        'fullName': student,
        'birthDate': '2018-01-01',
      }),
      payerTutor: Tutor.fromJson({
        '_id': 'mae',
        'fullName': payer,
        'birthDate': '1985-01-01',
        'cpf': '000.000.000-00',
      }),
      amount: 600,
      referenceText: reference,
      competence: 'Janeiro/2027',
      paymentDate: '15/12/2026',
      receiptNumber: 'REC-1',
      gradeName: '4º ano',
      academicYear: '2027',
      attestsEnrollment: false,
      school: SchoolModel.fromJson({
        '_id': 'escola',
        'name': 'Escola Exemplo',
        'legalName': legalName,
        'cnpj': '12.345.678/0001-90',
        'contactPhone': '(94) 0000-0000',
        'contactEmail': 'escola@exemplo.com',
        'authorizationProtocol': '000/2020',
        'inepCode': '00000000',
        'address': {
          'street': 'Rua das Flores',
          'number': '120',
          'neighborhood': 'Centro',
          'city': 'Parauapebas',
          'state': 'PA',
          'cep': '68515-000',
        },
        'logo': {
          'data': base64Encode(logo.buffer.asUint8List()),
          'contentType': 'image/png',
        },
      }),
    );
  }

  // O gerador descarta em silêncio o que passa do fim da folha. Sem o quadro
  // no PDF, o assinador põe o carimbo fora do lugar.
  void expectSignatureSlot(Uint8List bytes) => expect(latin1.decode(bytes),
      contains('academyhub://document-digital-signature-slot'));

  void save(String name, Uint8List bytes) {
    final directory = Platform.environment['ACADEMYHUB_PDF_QA_DIR'];
    if (directory != null && directory.isNotEmpty) {
      File('$directory/$name.pdf').writeAsBytesSync(bytes);
    }
  }

  testWidgets('recibo com dados completos mantém o quadro de assinatura',
      (tester) async {
    final bytes = await receipt();
    save('recibo', bytes);
    expectSignatureSlot(bytes);
  });

  testWidgets('nomes longos não empurram a assinatura para fora da folha',
      (tester) async {
    final bytes = await receipt(
      student: 'Maria Eduarda Aparecida de Albuquerque Cavalcante dos Santos',
      payer: 'Francisca das Chagas Aparecida de Albuquerque Cavalcante Silva',
      reference:
          'Mensalidade Janeiro/2027, atividades complementares, material didático e uniforme do ano letivo de 2027',
      legalName:
          'Centro Educacional Escola Exemplo de Ensino Infantil e Fundamental Ltda.',
    );
    save('recibo_longo', bytes);
    expectSignatureSlot(bytes);
  });
}
