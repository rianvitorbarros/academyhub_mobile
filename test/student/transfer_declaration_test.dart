import 'dart:io';

import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/util/school_attendance_declaration_text.dart';
import 'package:academyhub_mobile/util/transfer_declaration_text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Student student;
  late SchoolModel school;

  void saveQaPdf(String fileName, Uint8List bytes) {
    final qaDirectory = Platform.environment['ACADEMYHUB_PDF_QA_DIR'];
    if (qaDirectory == null || qaDirectory.trim().isEmpty) return;
    final directory = Directory(qaDirectory)..createSync(recursive: true);
    File('${directory.path}/$fileName').writeAsBytesSync(bytes);
  }

  List<String> textFor(
    TransferAcademicSituation situation, {
    int completed = 0,
    String gender = 'Masculino',
  }) {
    return buildTransferDeclarationText(
      grammar: getStudentGenderGrammar(
        Student.fromJson({'_id': 's', 'fullName': 'X', 'gender': gender}),
      ),
      studentName: 'Aluno Exemplo',
      enrollmentCode: '2026545907',
      birthDate: '07/01/2021',
      gradeLabel: '1º Ano',
      classLabel: '1º Ano A',
      academicYear: '2026',
      options: TransferDeclarationOptions(
        situation: situation,
        completedTerms: completed,
      ),
    );
  }

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    final logo = await rootBundle.load('lib/assets/icon.png');
    student = Student.fromJson({
      '_id': 'student-1',
      'fullName': 'Aluno Exemplo',
      'enrollmentNumber': '2026545907',
      'birthDate': '2021-01-07',
      'gender': 'Masculino',
      'school_id': 'school-1',
    });
    school = SchoolModel(
      id: 'school-1',
      name: 'Escola Exemplo',
      legalName: 'Escola Exemplo Ltda.',
      cnpj: '12.345.678/0001-90',
      inepCode: '00000000',
      contactPhone: '(11) 3333-4444',
      contactEmail: 'contato@escolaexemplo.edu.br',
      address: AddressModel(
        street: 'Rua da Educação',
        number: '100',
        district: 'Centro',
        city: 'São Paulo',
        state: 'SP',
        zipCode: '01000-000',
      ),
      logoBytes: logo.buffer.asUint8List(),
    );
  });

  test('mid-year text lists completed bimesters and the current one', () {
    final text = textFor(TransferAcademicSituation.inProgress, completed: 2);
    expect(text.first, contains('regularmente matriculado'));
    expect(text.first, contains('tendo concluído os 1º e 2º bimestres'));
    expect(text.first, contains('em curso o 3º bimestre'));
    expect(text.join(' '), isNot(contains('APROVADO')));
  });

  test('approved text no longer says the student is attending', () {
    final text = textFor(TransferAcademicSituation.approved, completed: 1);
    final joined = text.join(' ');
    expect(joined, contains('cursou o 1º Ano'));
    expect(joined, contains('todos os bimestres'));
    expect(joined, contains('considerado APROVADO'));
    expect(joined, contains('habilitado'));
    expect(joined, isNot(contains('regularmente matriculado')));
    expect(joined, isNot(contains('em curso')));
  });

  test('retained text uses feminine grammar', () {
    final joined = textFor(
      TransferAcademicSituation.retained,
      gender: 'Feminino',
    ).join(' ');
    expect(joined, contains('a aluna Aluno Exemplo, nascida em'));
    expect(joined, contains('RETIDA'));
    expect(joined, contains('cursar novamente o 1º Ano'));
  });

  test('closed school year always counts every term as completed', () {
    const options = TransferDeclarationOptions(
      situation: TransferAcademicSituation.approved,
      completedTerms: 1,
    );
    expect(options.effectiveCompletedTerms, 4);
    expect(options.toMetadata(), {
      'transferSituation': 'approved',
      'completedTerms': 4,
      'totalTerms': 4,
    });
    expect(
      transferProgressSummary(options),
      'Todos os bimestres concluídos (4 de 4)',
    );
  });

  test('formats term lists and trimester calendars', () {
    expect(formatCompletedTermsList(1, 'bimestre'), '1º bimestre');
    expect(
      formatCompletedTermsList(3, 'bimestre'),
      '1º, 2º e 3º bimestres',
    );
    expect(termNounFor(3), 'trimestre');
  });

  for (final situation in TransferAcademicSituation.values) {
    testWidgets('generates transfer declaration PDF (${situation.name})',
        (tester) async {
      final bytes = await tester.runAsync(
        () => PdfGeneratorService().generateTransferDeclaration(
          student: student,
          className: '1° ANO A',
          gradeName: '1° ANO',
          academicYear: '2026',
          school: school,
          options: TransferDeclarationOptions(
            situation: situation,
            completedTerms: 2,
          ),
          issueDate: DateTime(2026, 12, 11),
        ),
      );

      expect(bytes, isNotNull);
      expect(bytes!.length, greaterThan(10000));
      saveQaPdf('transferencia-${situation.name}.pdf', bytes);
    });
  }
}
