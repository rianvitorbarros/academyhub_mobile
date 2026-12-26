import 'package:academyhub_mobile/model/academic_history_context_model.dart';
import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lê registro anual legado sem perder campos existentes', () {
    final record = AcademicRecord.fromJson({
      '_id': 'legacy-1',
      'gradeLevel': '2º Ano',
      'schoolYear': 2020,
      'schoolName': 'Escola Anterior',
      'city': 'Belém',
      'state': 'PA',
      'annualWorkload': '800',
      'finalResult': 'Aprovado',
      'grades': [
        {'subjectName': 'Português', 'gradeValue': '8.0'},
      ],
    });

    expect(record.origin, 'legacy');
    expect(record.grades.single.historicalName, 'Português');
    expect(record.grades.single.gradeValue, '8.0');
    expect(record.inepCode, isEmpty);
    expect(record.institutionType, AcademicRecord.institutionLegacy);
    expect(record.gradeEntryMode, AcademicRecord.gradeEntryFinalOnly);
  });

  test('lê modo bimestral e preserva bimestres não informados', () {
    final record = AcademicRecord.fromJson({
      '_id': 'bimonthly-1',
      'gradeLevel': '3º Ano',
      'schoolYear': 2025,
      'schoolName': 'Escola Externa',
      'city': 'Marabá',
      'state': 'PA',
      'finalResult': 'Aprovado',
      'institutionType': 'external_school',
      'gradeEntryMode': 'bimonthly',
      'grades': [
        {
          'subjectName': 'Matemática',
          'gradeValue': '8.5',
          'finalGrade': 8.5,
          'bimonthlyGrades': [8, 9, null, null],
        },
      ],
    });

    expect(record.usesBimonthlyGrades, isTrue);
    expect(record.usesCurrentSchool, isFalse);
    expect(record.grades.single.bimonthlyGrades, [8, 9, null, null]);
  });

  test('lê nota numérica, conceito e situação especial', () {
    final record = AcademicRecord.fromJson({
      '_id': 'new-1',
      'gradeLevel': '6º Ano',
      'schoolYear': 2026,
      'schoolName': 'Escola Exemplo',
      'inepCode': '00000000',
      'city': 'Parauapebas',
      'state': 'PA',
      'annualFrequency': 96.4,
      'schoolDays': 200,
      'finalResult': 'Transferido',
      'origin': 'system_import',
      'grades': [
        {
          'subjectId': 'subject-1',
          'subjectName': 'Matemática',
          'historicalName': 'Matemática',
          'gradeValue': '8.5',
          'finalGrade': 8.5,
        },
        {
          'subjectName': 'Arte',
          'historicalName': 'Arte',
          'gradeValue': 'MB',
          'concept': 'MB',
        },
        {
          'subjectName': 'Música',
          'historicalName': 'Música',
          'gradeValue': '',
          'specialStatus': 'not_offered',
        },
      ],
    });

    expect(record.isTransferred, isTrue);
    expect(record.isImported, isTrue);
    expect(record.grades[0].finalGrade, 8.5);
    expect(record.grades[1].concept, 'MB');
    expect(record.grades[2].specialStatus, 'not_offered');
    expect(record.transcriptFrequency, isNull,
        reason: 'transferências legadas não podem usar a frequência anual');
    expect(record.transcriptSchoolDays, isNull);
  });

  test('usa somente métricas apuradas para transferência', () {
    final record = AcademicRecord.fromJson({
      '_id': 'transfer-1',
      'gradeLevel': '4º Ano',
      'schoolYear': 2026,
      'schoolName': 'Escola Anterior',
      'city': 'Parauapebas',
      'state': 'PA',
      'annualWorkload': '800',
      'annualFrequency': 98,
      'schoolDays': 200,
      'completedFrequency': 66.7,
      'completedSchoolDays': 3,
      'transferDate': '2026-02-05T00:00:00.000Z',
      'metricsMeasuredThrough': '2026-02-04T12:00:00.000Z',
      'metricsSource': 'attendance_records',
      'finalResult': 'Transferido',
    });

    expect(record.transcriptWorkload, isNull);
    expect(record.transcriptFrequency, 66.7);
    expect(record.transcriptSchoolDays, 3);
    expect(record.metricsSource, 'attendance_records');
    expect(record.transferDate, DateTime.utc(2026, 2, 5));
  });

  test('contexto preserva prioridade curricular informada pela API', () {
    final context = AcademicHistoryContext.fromJson({
      'finalResults': [
        'Aprovado',
        'Reprovado',
        'Transferido',
        'Em andamento',
      ],
      'school': {
        'id': 'school-1',
        'name': 'Escola',
        'inepCode': '00000000',
        'city': 'Parauapebas',
        'state': 'PA',
      },
      'enrollment': {
        'id': 'enrollment-1',
        'academicYear': 2026,
        'status': 'Ativa',
        'class': {
          'id': 'class-1',
          'name': '6º Ano A',
          'grade': '6º Ano',
          'level': 'Ensino Fundamental II',
        },
      },
      'curriculum': {
        'source': 'curriculum_matrix',
        'subjects': [
          {
            'subjectId': 'subject-1',
            'subjectName': 'Português',
            'workloadHours': 160,
          },
        ],
      },
    });

    expect(context.curriculumSource, 'curriculum_matrix');
    expect(context.enrollment?.grade, '6º Ano');
    expect(context.curriculumSubjects.single.subjectId, 'subject-1');
    expect(context.curriculumSubjects.single.workloadHours, 160);
  });
}
