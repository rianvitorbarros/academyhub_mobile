import 'dart:io';

import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/model/re_enrollment_request_model.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/util/next_year_seat_reservation.dart';
import 'package:academyhub_mobile/util/pre_enrollment_declaration_text.dart';
import 'package:academyhub_mobile/util/school_attendance_declaration_text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _studentJson = {
  '_id': 'student-1',
  'fullName': 'Pedro Henrique Lima',
  'enrollmentNumber': 'MAT-2026-077',
  'birthDate': '2014-03-02',
  'gender': 'Masculino',
  'school_id': 'school-1',
};

Enrollment _enrollment({
  required String id,
  required int year,
  required String className,
  required String grade,
  String status = 'Ativa',
}) =>
    Enrollment.fromJson({
      '_id': id,
      'student': _studentJson,
      'class': {
        '_id': 'class-$id',
        'name': className,
        'grade': grade,
        'shift': 'Matutino',
        'level': 'Ensino Fundamental II',
        'schoolYear': year,
        'school_id': 'school-1',
      },
      'academicYear': year,
      'status': status,
      'school_id': 'school-1',
    });

ReEnrollmentRequest _request({
  required String status,
  int to = 2027,
  String? enrollmentId,
  Map<String, dynamic>? targetClass,
  String createdAt = '2026-11-10T12:00:00Z',
}) =>
    ReEnrollmentRequest.fromJson({
      '_id': 'req-$status-$to',
      'status': status,
      'studentNameSnapshot': 'Pedro Henrique Lima',
      'guardianNameSnapshot': 'Carlos Lima',
      'academicYearFrom': to - 1,
      'academicYearTo': to,
      'currentClassSnapshot': {'name': '7º ANO A', 'grade': '7º Ano'},
      if (targetClass != null) 'targetClassSnapshot': targetClass,
      'targetGradeName': '8º Ano',
      'targetLevelName': 'Ensino Fundamental II',
      'targetShiftName': 'Matutino',
      if (enrollmentId != null) 'approvalEnrollmentId': enrollmentId,
      'createdAt': createdAt,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final current = _enrollment(
      id: 'e26', year: 2026, className: '7º ANO A', grade: '7º Ano');

  group('vaga garantida no próximo ano', () {
    test('matrícula na turma de 2027 (rematrícula efetivada): turma definida',
        () {
      final next = _enrollment(
          id: 'e27', year: 2027, className: '8º ANO A', grade: '8º Ano');
      final result = resolveNextYearSeatReservation(
        enrollments: [current, next],
        requests: [_request(status: 'APPROVED', enrollmentId: 'e27')],
        currentYear: 2026,
      );
      final seat = result.reservation!;
      expect(seat.academicYear, 2027);
      expect(seat.className, '8º ANO A');
      expect(seat.hasDefinedClass, isTrue);
      expect(seat.enrollmentId, 'e27');
      expect(seat.reEnrollmentRequestId, 'req-APPROVED-2027');
    });

    test('rematrícula aprovada sem turma: vaga na série, turma a definir', () {
      final result = resolveNextYearSeatReservation(
        enrollments: [current],
        requests: [
          _request(
              status: 'APPROVED',
              targetClass: {'name': '8º ANO B (sugerida)', 'grade': '8º Ano'}),
        ],
        currentYear: 2026,
      );
      final seat = result.reservation!;
      expect(seat.gradeName, '8º Ano');
      expect(seat.shiftName, 'Matutino');
      expect(seat.hasDefinedClass, isFalse,
          reason: 'turma sugerida ainda pode mudar até a efetivação');
    });

    test('rematrícula pendente não garante vaga', () {
      final result = resolveNextYearSeatReservation(
        enrollments: [current],
        requests: [_request(status: 'PENDING')],
        currentYear: 2026,
      );
      expect(result.reservation, isNull);
      expect(result.blockingMessage, contains('aguardando'));
    });

    test('rejeitada, cancelada ou só a matrícula atual: não emite', () {
      for (final requests in [
        [_request(status: 'REJECTED')],
        [_request(status: 'CANCELLED')],
        <ReEnrollmentRequest>[],
      ]) {
        final result = resolveNextYearSeatReservation(
          enrollments: [current],
          requests: requests,
          currentYear: 2026,
        );
        expect(result.reservation, isNull);
        expect(result.blockingMessage, contains('2027'));
      }
    });

    test('matrícula futura inativa não conta', () {
      final result = resolveNextYearSeatReservation(
        enrollments: [
          current,
          _enrollment(
              id: 'x',
              year: 2027,
              className: '8º ANO A',
              grade: '8º Ano',
              status: 'Inativa'),
        ],
        requests: const [],
        currentYear: 2026,
      );
      expect(result.reservation, isNull);
    });
  });

  test('texto da declaração com turma definida', () {
    final student = Student.fromJson(_studentJson);
    final text = buildPreEnrollmentDeclarationText(
      grammar: getStudentGenderGrammar(student),
      studentName: student.fullName,
      enrollmentCode: 'MAT-2026-077',
      reservation: const NextYearSeatReservation(
        academicYear: 2027,
        gradeName: '8º Ano',
        className: '8º ANO A',
        levelName: 'Ensino Fundamental II',
        shiftName: 'Matutino',
      ),
      currentClassName: '7º ANO A',
      currentGradeName: '7º Ano',
      currentAcademicYear: 2026,
    ).join(' ');
    expect(text, contains('o aluno Pedro Henrique Lima'));
    expect(text, contains('pré-matriculado'));
    expect(text, contains('ano letivo de 2027'));
    expect(text, contains('vaga garantida na turma'));
    expect(text, contains('8º Ano A'));
    expect(text, contains('turno matutino'));
    expect(text, contains('ano letivo de 2026'));
  });

  test('texto sem turma definida', () {
    final text = buildPreEnrollmentDeclarationText(
      grammar: getStudentGenderGrammar(Student.fromJson(
          {..._studentJson, 'gender': 'Feminino', 'fullName': 'Ana'})),
      studentName: 'Ana',
      enrollmentCode: '1',
      reservation: const NextYearSeatReservation(
          academicYear: 2027, gradeName: '8º Ano', shiftName: 'Vespertino'),
    ).join(' ');
    expect(text, contains('pré-matriculada'));
    expect(text, contains('turma definida pela escola'));
  });

  test('tipo registrado e PDF gerado', () async {
    await initializeDateFormatting('pt_BR');
    expect(OfficialStudentDocumentTypes.values,
        contains(OfficialStudentDocumentTypes.preEnrollmentDeclaration));
    expect(OfficialStudentDocumentTypes.label('pre_enrollment_declaration'),
        'Declaração de Pré-Matrícula');

    final logo = await rootBundle.load('lib/assets/icon.png');
    final bytes = await PdfGeneratorService().generatePreEnrollmentDeclaration(
      student: Student.fromJson(_studentJson),
      school: SchoolModel(
        id: 'school-1',
        name: 'Escola Exemplo',
        legalName: 'Escola Exemplo Ltda.',
        cnpj: '12.345.678/0001-90',
        address: AddressModel(
            street: 'Rua A',
            number: '1',
            district: 'Centro',
            city: 'Parauapebas',
            state: 'PA',
            zipCode: '68515-000'),
        logoBytes: logo.buffer.asUint8List(),
      ),
      reservation: const NextYearSeatReservation(
        academicYear: 2027,
        gradeName: '8º Ano',
        className: '8º ANO A',
        levelName: 'Ensino Fundamental II',
        shiftName: 'Matutino',
      ),
      currentClassName: '7º ANO A',
      currentGradeName: '7º Ano',
      currentAcademicYear: 2026,
      issueDate: DateTime(2026, 12, 7),
    );
    expect(bytes.length, greaterThan(1000));
    final out = Platform.environment['ACADEMYHUB_PDF_QA_DIR'];
    if (out != null) {
      File('$out/pre_matricula.pdf').writeAsBytesSync(bytes);
    }
  });
}
