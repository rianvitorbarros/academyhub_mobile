import 'dart:convert';
import 'dart:io';

import 'package:academyhub_mobile/model/student_attendance_report_model.dart';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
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

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    final logo = await rootBundle.load('lib/assets/icon.png');
    student = Student.fromJson({
      '_id': 'student-1',
      'fullName': 'Maria de Souza',
      'enrollmentNumber': 'MAT-2026-001',
      'birthDate': '2016-04-10',
      'gender': 'Feminino',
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

  test('registers the school attendance declaration type', () {
    expect(
      OfficialStudentDocumentTypes.values,
      contains(OfficialStudentDocumentTypes.schoolAttendanceDeclaration),
    );
    expect(
      OfficialStudentDocumentTypes.label(
        OfficialStudentDocumentTypes.schoolAttendanceDeclaration,
      ),
      'Declaração de Frequência Escolar',
    );
  });

  testWidgets('generates declaration with consolidated attendance',
      (tester) async {
    final femaleStudent = student.copyWith(
      fullName: 'Aluna Exemplo',
      enrollmentNumber: '2026427804',
      gender: 'Feminino',
    );
    final report = StudentAttendanceHistoryReport.fromJson({
      'class': {
        '_id': 'class-1',
        'name': '6° ANO A',
        'grade': '6° ANO',
        'schoolYear': 2026,
      },
      'student': {
        '_id': 'student-1',
        'fullName': 'Aluna Exemplo',
      },
      'period': {
        'startDate': '2026-02-02',
        'endDate': '2026-06-30',
      },
      'summary': {
        'totalRecords': 31,
        'totalClasses': 31,
        'presentCount': 30,
        'absentCount': 1,
        'presenceRate': 0.967742,
        'presencePercentage': 96.8,
      },
      'records': const [],
    });

    final bytes =
        await PdfGeneratorService().generateSchoolAttendanceDeclaration(
      student: femaleStudent,
      className: '6° ANO A',
      gradeName: '6° ANO',
      schoolYear: '2026',
      school: school,
      attendanceReport: report,
      issueDate: DateTime(2026, 7, 1),
    );

    expect(bytes, isNotEmpty);
    expect(bytes.length, greaterThan(10000));
    saveQaPdf('frequencia-escolar-com-dados.pdf', bytes);
  });

  testWidgets('generates fallback declaration without attendance totals',
      (tester) async {
    final bytes =
        await PdfGeneratorService().generateSchoolAttendanceDeclaration(
      student: student,
      className: 'Turma Girassol',
      gradeName: '4º Ano',
      schoolYear: '2026',
      school: school,
      issueDate: DateTime(2026, 7, 1),
    );

    expect(bytes, isNotEmpty);
    expect(bytes.length, greaterThan(10000));
    saveQaPdf('frequencia-escolar-fallback.pdf', bytes);
  });

  test('uses feminine grammar and pluralizes attendance totals', () {
    final grammar = getStudentGenderGrammar(student);
    final text = buildAttendanceSummaryText(
      const AttendanceHistorySummary(
        totalClasses: 31,
        presentCount: 30,
        absentCount: 1,
        presencePercentage: 96.8,
      ),
      grammar,
    );

    expect(grammar.fullNoun, 'a aluna');
    expect(grammar.matriculated, 'matriculada');
    expect(text, contains('a aluna possui'));
    expect(text, contains('96,8%'));
    expect(text, contains('30 presenças'));
    expect(text, contains('1 falta'));
    expect(text, contains('31 registros analisados'));
  });

  test('uses masculine grammar and singular attendance totals', () {
    final maleStudent = student.copyWith(gender: 'Masculino');
    final grammar = getStudentGenderGrammar(maleStudent);
    final text = buildAttendanceSummaryText(
      const AttendanceHistorySummary(
        totalClasses: 1,
        presentCount: 1,
        absentCount: 0,
        presencePercentage: 100,
      ),
      grammar,
    );

    expect(grammar.fullNoun, 'o aluno');
    expect(grammar.matriculated, 'matriculado');
    expect(text, contains('o aluno possui'));
    expect(text, contains('100%'));
    expect(text, contains('1 presença'));
    expect(text, contains('0 faltas'));
    expect(text, contains('1 registro analisado'));
  });

  test('uses a formal neutral fallback when gender is unavailable', () {
    final studentWithoutGender = student.copyWith(gender: 'Não informado');
    final grammar = getStudentGenderGrammar(studentWithoutGender);
    final fallback = buildAttendanceFallbackText(grammar);

    expect(grammar.fullNoun, 'a pessoa estudante');
    expect(grammar.matriculated, 'matriculada');
    expect(fallback, contains('da pessoa estudante'));
    expect(fallback, isNot(contains('undefined')));
    expect(fallback, isNot(contains('o(a)')));
  });

  test('does not create attendance totals when consolidated data is absent',
      () {
    final grammar = getStudentGenderGrammar(student);
    final partialSummary = AttendanceHistorySummary.fromJson({
      'totalClasses': 31,
      'presentCount': 30,
      'absentCount': 1,
    });

    expect(buildAttendanceSummaryText(null, grammar), isNull);
    expect(
      buildAttendanceSummaryText(
        const AttendanceHistorySummary(),
        grammar,
      ),
      isNull,
    );
    expect(buildAttendanceSummaryText(partialSummary, grammar), isNull);
  });

  test('builds a clean class display name without repeating the grade', () {
    expect(
      buildClassDisplayName(
        gradeName: '6° ANO',
        className: '6° ANO A',
      ),
      '6º Ano A',
    );
    expect(
      buildClassDisplayName(
        gradeName: '',
        className: 'II PERIODO A',
      ),
      'II Período A',
    );
    expect(
      buildClassDisplayName(
        gradeName: '4º ANO',
        className: 'A',
      ),
      '4º Ano A',
    );
    // Série cadastrada só com pontuação não pode virar ". - 7º ano A".
    expect(
      buildClassDisplayName(
        gradeName: '.',
        className: '7º ano A',
      ),
      '7º ano A',
    );
    expect(
      buildClassDisplayName(
        gradeName: ' - ',
        className: '',
      ),
      'Não informada',
    );
  });

  testWidgets('generates masculine and neutral attendance declarations',
      (tester) async {
    final service = PdfGeneratorService();
    final masculineBytes = await service.generateSchoolAttendanceDeclaration(
      student: student.copyWith(gender: 'M'),
      className: 'A',
      gradeName: '4º ANO',
      schoolYear: '2026',
      school: school,
      attendanceReport: StudentAttendanceHistoryReport.fromJson({
        'summary': {
          'totalClasses': 1,
          'presentCount': 1,
          'absentCount': 0,
          'presencePercentage': 100,
        },
      }),
      issueDate: DateTime(2026, 7, 1),
    );
    final neutralBytes = await service.generateSchoolAttendanceDeclaration(
      student: student.copyWith(gender: 'Outro'),
      className: 'II PERIODO A',
      gradeName: '',
      schoolYear: '2026',
      school: school,
      issueDate: DateTime(2026, 7, 1),
    );

    expect(masculineBytes.length, greaterThan(10000));
    expect(neutralBytes.length, greaterThan(10000));
    saveQaPdf('frequencia-escolar-masculino.pdf', masculineBytes);
    saveQaPdf('frequencia-escolar-neutro-fallback.pdf', neutralBytes);
  });

  testWidgets('keeps the existing official PDF generators working',
      (tester) async {
    final service = PdfGeneratorService();
    final tutor = Tutor.fromJson({
      '_id': 'tutor-1',
      'fullName': 'Responsável Financeiro',
      'birthDate': '1980-01-01',
      'gender': 'Masculino',
      'nationality': 'Brasileira',
      'phoneNumber': '(11) 99999-9999',
      'cpf': '000.000.000-00',
      'school_id': 'school-1',
    });
    final paidInvoice = Invoice.fromJson({
      '_id': 'invoice-1',
      'student': {'_id': student.id, 'fullName': student.fullName},
      'tutor': {'_id': tutor.id, 'fullName': tutor.fullName},
      'description': 'Mensalidade de janeiro de 2026',
      'value': 55000,
      'paidAmount': 55000,
      'dueDate': '2026-01-10',
      'paidAt': '2026-01-08',
      'status': 'paid',
      'school_id': 'school-1',
    });

    final generatedDocuments = <Uint8List>[
      await service.generateEnrollmentConfirmation(student, school),
      await service.generateEnrollmentStatusPdf(
        student,
        '4º Ano A',
        school,
        academicYear: 2026,
        issueDate: DateTime(2026, 7, 1),
      ),
      await service.generateNothingPendingPdf(student, '4º Ano A', school,
          invoices: const []),
      await service.generateTransferDeclaration(
        student: student,
        className: '4º Ano A',
        gradeName: '4º Ano',
        academicYear: '2026',
        school: school,
        options: const TransferDeclarationOptions(
          situation: TransferAcademicSituation.inProgress,
          completedTerms: 2,
        ),
      ),
      await service.generateIncomeTaxPdf(
        student,
        tutor,
        [paidInvoice],
        school,
      ),
      await service.generatePaymentReceipt(
        student: student,
        payerTutor: tutor,
        amount: 550,
        referenceText: 'Mensalidade de janeiro de 2026',
        receiptNumber: 'REC-2026-001',
        gradeName: '4º Ano A',
        academicYear: '2026',
        school: school,
      ),
    ];

    expect(generatedDocuments, hasLength(6));
    saveQaPdf('declaracao-matricula.pdf', generatedDocuments.first);
    for (final document in generatedDocuments) {
      expect(document.length, greaterThan(10000));
    }
  });

  testWidgets('reserves the real signature slot in institutional footers',
      (tester) async {
    const signatureSlotUri = 'academyhub://document-digital-signature-slot';
    final service = PdfGeneratorService();
    final schoolWithInstitutionalData = SchoolModel(
      id: school.id,
      name: school.name,
      legalName: school.legalName,
      cnpj: school.cnpj,
      contactPhone: school.contactPhone,
      contactEmail: school.contactEmail,
      address: school.address,
      logoBytes: school.logoBytes,
      authorizationProtocol: 'Portaria 123/2026',
      inepCode: '00000000',
    );

    final documents = <String, Uint8List>{
      'declaracao-matricula-slot.pdf':
          await service.generateEnrollmentConfirmation(
        student,
        schoolWithInstitutionalData,
      ),
      'declaracao-cursando-slot.pdf': await service.generateEnrollmentStatusPdf(
        student,
        '4º Ano A',
        schoolWithInstitutionalData,
        academicYear: 2026,
        issueDate: DateTime(2026, 7, 1),
      ),
      'declaracao-cursando-nome-longo-slot.pdf':
          await service.generateEnrollmentStatusPdf(
        student.copyWith(
          fullName:
              'Maria Eduarda de Souza e Silva dos Santos de Almeida Pereira',
        ),
        '4º Ano A',
        schoolWithInstitutionalData,
        academicYear: 2026,
        issueDate: DateTime(2026, 7, 1),
      ),
      'declaracao-frequencia-slot.pdf':
          await service.generateSchoolAttendanceDeclaration(
        student: student,
        className: '4º Ano A',
        gradeName: '4º Ano',
        schoolYear: '2026',
        school: schoolWithInstitutionalData,
        issueDate: DateTime(2026, 7, 1),
      ),
    };

    for (final entry in documents.entries) {
      saveQaPdf(entry.key, entry.value);
      expect(
        latin1.decode(entry.value, allowInvalid: true),
        contains(signatureSlotUri),
        reason:
            '${entry.key} must carry its own signature placement for the local signer.',
      );
    }
  });
}
