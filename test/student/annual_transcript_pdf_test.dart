import 'dart:io';

import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/grade_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/model/school_transcript_model.dart';
import 'package:academyhub_mobile/services/pdf_generator_service.dart';
import 'package:academyhub_mobile/widgets/transcript_pdf_generator.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Student student;
  late SchoolModel school;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    final logo = await rootBundle.load('lib/assets/icon.png');
    student = Student.fromJson({
      '_id': 'student-1',
      'fullName': 'Aluno Exemplo Um',
      'enrollmentNumber': '68FA4E19',
      'birthDate': '2018-03-10',
      'gender': 'Masculino',
      'nationality': 'Parauapebas',
      'birthPlace': 'Belém - PA',
      'mother_name': '',
      'father_name': '',
      'tutors': [
        {
          'relationship': 'Pai',
          'tutorId': {
            '_id': 'tutor-father',
            'fullName': 'Pai Exemplo Um',
          },
        },
        {
          'relationship': 'Mãe',
          'tutorId': {
            '_id': 'tutor-mother',
            'fullName': 'Mãe Exemplo Um',
          },
        },
      ],
      'address': {'city': 'Parauapebas', 'state': 'PA'},
      'school_id': 'school-1',
    });
    school = SchoolModel(
      id: 'school-1',
      name: 'Escola Exemplo',
      legalName: 'Escola Exemplo Ltda.',
      cnpj: '00.000.000/0001-00',
      inepCode: '00000000',
      authorizationProtocol: '0000/0000',
      contactPhone: '(94) 90000-0000',
      contactEmail: 'contato@exemplo.com',
      address: AddressModel(
        street: 'Rua Exemplo',
        number: '364',
        district: 'Betânia',
        city: 'Parauapebas',
        state: 'PA',
        zipCode: '68515-000',
      ),
      logoBytes: logo.buffer.asUint8List(),
    );
  });

  List<Grade> grades(int year) => List.generate(
        24,
        (index) => Grade(
          subjectId: 'subject-$index',
          subjectName: 'Componente Curricular ${index + 1}',
          historicalName: 'Componente Curricular ${index + 1}',
          curriculumCategory: index < 16 ? 'Base comum' : 'Parte diversificada',
          gradeValue: (7 + ((year + index) % 3)).toStringAsFixed(1),
          finalGrade: 7 + ((year + index) % 3).toDouble(),
          workloadHours: 40,
          origin: 'manual',
        ),
      );

  AcademicRecord record(int grade, {bool transferred = false}) =>
      AcademicRecord(
        id: 'record-$grade',
        gradeLevel: '$gradeº Ano',
        schoolYear: 2017 + grade,
        schoolName: grade <= 3 ? 'Escola de Origem $grade' : school.name,
        inepCode: grade <= 3 ? '1500000$grade' : school.inepCode!,
        city: grade <= 3 ? 'Belém' : 'Parauapebas',
        state: 'PA',
        grades: grades(grade),
        annualWorkload: '800',
        annualFrequency: 96.5,
        schoolDays: 200,
        finalResult: transferred ? 'Transferido' : 'Aprovado',
        observations: transferred
            ? 'Transferência solicitada após o segundo bimestre.'
            : '',
        approvalCriterion: 'Média mínima 7,0',
        origin: grade <= 3 ? 'manual' : 'system_import',
      );

  SchoolTranscriptModel transferTranscript() => SchoolTranscriptModel.fromJson({
        'student': {
          'id': student.id,
          'fullName': student.fullName,
          'enrollmentNumber': student.enrollmentNumber
        },
        'schoolYear': 2026,
        'school': {'id': school.id, 'name': school.name},
        'classes': [
          {'id': 'class-9', 'name': '9º Ano A'}
        ],
        'terms': List.generate(
            4,
            (index) => {
                  'id': 'term-${index + 1}',
                  'label': '${index + 1}º Bimestre',
                  'order': index + 1,
                }),
        'subjects': List.generate(
            24,
            (index) => {
                  'subjectId': 'subject-$index',
                  'subjectName': 'Componente Curricular ${index + 1}',
                  'scoresByTerm': {
                    'term-1': 8.0,
                    'term-2': 7.5,
                    'term-3': null,
                    'term-4': null,
                  },
                  'statusesByTerm': {},
                  'filledTermsCount': 2,
                  'finalAverage': null,
                  'situation': 'Em andamento',
                }),
        'warnings': [],
      });

  void save(String name, Uint8List bytes) {
    final target = Platform.environment['ACADEMYHUB_PDF_QA_DIR'];
    if (target == null || target.isEmpty) return;
    final directory = Directory(target)..createSync(recursive: true);
    File('${directory.path}${Platform.pathSeparator}$name')
        .writeAsBytesSync(bytes);
  }

  test('identifica as etapas de ensino presentes no histórico', () {
    expect(
      transcriptEducationStageLabel(['1º Ano', '5º Ano']),
      'Ensino Fundamental I',
    );
    expect(
      transcriptEducationStageLabel(['6º Ano', '9º Ano']),
      'Ensino Fundamental II',
    );
    expect(
      transcriptEducationStageLabel(['1ª Série do Ensino Médio']),
      'Ensino Médio',
    );
    expect(
      transcriptEducationStageLabel(['1º Ano', '9º Ano']),
      'Ensino Fundamental I e Ensino Fundamental II',
    );
  });

  test('obriga paisagem quando o histórico reúne Fundamental I e II', () {
    expect(
      transcriptRequiresLandscape([record(1), record(6)]),
      isTrue,
    );
    expect(
      transcriptRequiresLandscape([record(1), record(5)]),
      isFalse,
    );
    expect(
      transcriptRequiresLandscape([record(6), record(9)]),
      isFalse,
    );
    expect(
      transcriptRequiresLandscape([
        record(6),
        AcademicRecord(
          id: 'high-school-record',
          gradeLevel: '1ª Série do Ensino Médio',
          schoolYear: 2026,
          schoolName: school.name,
          inepCode: school.inepCode!,
          city: 'Parauapebas',
          state: 'PA',
          grades: const [],
          finalResult: 'Em andamento',
        ),
      ]),
      isFalse,
    );
  });

  test('preserva a naturalidade do aluno para o histórico', () {
    expect(student.birthPlace, 'Belém - PA');
    expect(Student.fromJson(student.toJson()).birthPlace, 'Belém - PA');
  });

  test('gera histórico consolidado de nove séries e muitas disciplinas',
      () async {
    final portraitBytes = await PdfGeneratorService().generateSchoolTranscript(
      student,
      List.generate(9, (index) => record(index + 1)),
      school,
      pageOrientation: TranscriptPageOrientation.portrait,
    );
    final landscapeBytes = await PdfGeneratorService().generateSchoolTranscript(
      student,
      List.generate(9, (index) => record(index + 1)),
      school,
      pageOrientation: TranscriptPageOrientation.landscape,
    );
    expect(student.resolvedMotherName, 'Mãe Exemplo Um');
    expect(
      student.resolvedFatherName,
      'Pai Exemplo Um',
    );
    expect(String.fromCharCodes(portraitBytes.take(4)), '%PDF');
    expect(String.fromCharCodes(landscapeBytes.take(4)), '%PDF');
    expect(portraitBytes.length, greaterThan(20000));
    expect(landscapeBytes.length, greaterThan(20000));
    save('historico_um_retrato.pdf', portraitBytes);
    save('historico_um_paisagem.pdf', landscapeBytes);
  });

  test('gera prévia consolidada do Fundamental I e II em paisagem', () async {
    // Values transcribed from the supplied preview, solely to regression-test
    // its layout. This fixture never reads or writes production data.
    final dois = Student.fromJson({
      '_id': 'dois-preview',
      'fullName': 'Aluna Exemplo Dois',
      'enrollmentNumber': '2026000001',
      'birthDate': '2014-02-28',
      'gender': 'Feminino',
      'nationality': 'Brasileira',
      'birthPlace': '',
      'mother_name': '',
      'father_name': 'Pai Exemplo Dois',
      'tutors': [
        {
          'relationship': 'Responsável',
          'tutorId': {
            '_id': 'dois-responsible',
            'fullName': 'Pai Exemplo Dois',
          },
        },
      ],
      'address': {'city': 'Parauapebas', 'state': 'PA'},
      'school_id': school.id,
    });
    const subjects = [
      'Arte',
      'Ciências',
      'Ed. Física',
      'Ensino Religioso',
      'Geografia',
      'História',
      'Inglês',
      'Português',
      'Matemática',
    ];
    const scores = <List<double?>>[
      [8.5, 9, null, null, 8.5, 8, null, 9, 9],
      [9.5, 8.5, 7.5, null, 8.5, 9, null, 8.5, 9],
      [8.5, 8, 8, null, 8, 8, 8.5, 8, 8.5],
      [8, 7, 8.5, 8.5, 6.5, 8, 8, 7.5, 7.5],
      [8.5, 8.5, 8.5, null, 7.5, 6.5, 8, 7.5, 8],
    ];
    AcademicRecord elementaryRecord(int grade) => AcademicRecord(
          id: 'dois-$grade',
          gradeLevel: '$gradeº Ano',
          schoolYear: 2020 + grade,
          schoolName: grade <= 5 ? 'Escola Seguinte' : school.name,
          inepCode: grade <= 5 ? '' : school.inepCode!,
          city: 'Parauapebas',
          state: 'PA',
          grades: grade <= 5
              ? subjects
                  .asMap()
                  .entries
                  .where((entry) => scores[grade - 1][entry.key] != null)
                  .map((entry) => Grade(
                        subjectName: entry.value,
                        historicalName: entry.value,
                        gradeValue:
                            scores[grade - 1][entry.key]!.toStringAsFixed(1),
                        finalGrade: scores[grade - 1][entry.key]!,
                      ))
                  .toList()
              : const [],
          annualWorkload: grade <= 5 ? '800' : null,
          annualFrequency:
              grade <= 5 ? [98.0, 90.0, 98.0, 98.0, 98.0][grade - 1] : null,
          schoolDays: grade <= 5 ? 200 : null,
          finalResult: grade <= 5 ? 'Aprovado' : 'Transferido',
          observations: grade == 6
              ? 'O aluno(a) cursou o segundo bimestre do 6º ano em 2026; segue acima as notas do 1º e 2º bimestre.'
              : '',
          approvalCriterion: 'Critério de aprovação: 7',
        );
    final transferSubjects = [
      'Biologia',
      'Ed. Financeira',
      'Ed. Física',
      'Ensino Religioso',
      'Geografia',
      'História',
      'Inglês',
      'Matemática',
      'Português',
    ];
    final transfer = SchoolTranscriptModel.fromJson({
      'student': {'id': dois.id, 'fullName': dois.fullName},
      'schoolYear': 2026,
      'school': {'id': school.id, 'name': school.name},
      'classes': [
        {'id': 'dois-6', 'name': '6º Ano'}
      ],
      'terms': List.generate(
        4,
        (index) => {
          'id': 'term-${index + 1}',
          'label': '${index + 1}º Bimestre',
          'order': index + 1,
        },
      ),
      'subjects': transferSubjects
          .map((subject) => {
                'subjectName': subject,
                'scoresByTerm': {
                  'term-1': 8.0,
                  'term-2': 8.0,
                  'term-3': null,
                  'term-4': null,
                },
                'statusesByTerm': {},
                'filledTermsCount': 2,
                'situation': 'Transferido',
              })
          .toList(),
      'warnings': [],
    });

    final bytes = await PdfGeneratorService().generateSchoolTranscript(
      dois,
      List.generate(6, (index) => elementaryRecord(index + 1)),
      school,
      transferTranscript: transfer,
      // The service must override this request because both stages exist.
      pageOrientation: TranscriptPageOrientation.portrait,
    );

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(20000));
    save('PREVIA_Historico_dois_Victoria_Alves_Pereira_Ajustado.pdf', bytes);
  });

  test('mantém a estrutura do Fundamental I até o 5º ano', () async {
    final bytes = await PdfGeneratorService().generateSchoolTranscript(
      student,
      List.generate(4, (index) => record(index + 1)),
      school,
      pageOrientation: TranscriptPageOrientation.portrait,
    );

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(20000));
    save('historico_um_fundamental_i_estrutura_completa.pdf', bytes);
  });

  test('não exibe metas anuais não comprovadas em transferência', () async {
    final transferred = record(4, transferred: true);
    final safeRecord = AcademicRecord(
      id: transferred.id,
      gradeLevel: transferred.gradeLevel,
      schoolYear: transferred.schoolYear,
      schoolName: transferred.schoolName,
      inepCode: transferred.inepCode,
      city: transferred.city,
      state: transferred.state,
      grades: transferred.grades,
      annualWorkload: '800',
      annualFrequency: 98,
      schoolDays: 200,
      completedFrequency: 66.7,
      completedSchoolDays: 3,
      metricsMeasuredThrough: DateTime.utc(2021, 2, 4),
      metricsSource: 'attendance_records',
      finalResult: 'Transferido',
      observations: transferred.observations,
      approvalCriterion: transferred.approvalCriterion,
    );
    final bytes = await PdfGeneratorService().generateSchoolTranscript(
      student,
      [record(1), record(2), record(3), safeRecord],
      school,
      pageOrientation: TranscriptPageOrientation.landscape,
    );

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(20000));
    save('historico_transferido_metricas_apuradas.pdf', bytes);
  });

  test('inclui ficha complementar apenas para transferência', () async {
    final bytes = await PdfGeneratorService().generateSchoolTranscript(
      student,
      [record(8), record(9, transferred: true)],
      school,
      transferTranscript: transferTranscript(),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(20000));
    save('historico_transferencia_complementar.pdf', bytes);
  });

  test('organiza frente e verso de transferência do Fundamental I', () async {
    final glauco = Student.fromJson({
      '_id': 'glauco-fixture',
      'fullName': 'Pai Exemplo Três',
      'enrollmentNumber': '2026670778',
      'birthDate': '2016-05-18',
      'gender': 'Masculino',
      'nationality': 'Brasileira',
      'birthPlace': 'Marabá/PA',
      'mother_name': 'Mãe Exemplo Três',
      'father_name': 'Aluno Exemplo Três',
      'tutors': const [],
      'address': {'city': 'Parauapebas', 'state': 'PA'},
      'school_id': 'school-1',
    });
    final subjects = [
      'Arte',
      'Ciências',
      'Ed. Física',
      'Ensino Religioso',
      'Geografia',
      'História',
      'Inglês',
      'Matemática',
      'Português',
    ];
    AcademicRecord elementaryRecord(int grade, {bool transferred = false}) =>
        AcademicRecord(
          id: 'glauco-$grade',
          gradeLevel: '$gradeº Ano',
          schoolYear: 2022 + grade,
          schoolName: grade < 4 ? 'Escola Anterior' : school.name,
          inepCode: grade < 4 ? '15169243' : school.inepCode!,
          city: 'Parauapebas',
          state: 'PA',
          grades: subjects
              .map((name) => Grade(
                    subjectName: name,
                    historicalName: name,
                    gradeValue: '9.0',
                    finalGrade: 9,
                  ))
              .toList(),
          annualWorkload: '800',
          annualFrequency: 98,
          schoolDays: 200,
          completedFrequency: transferred ? 66.7 : null,
          completedSchoolDays: transferred ? 3 : null,
          finalResult: transferred ? 'Transferido' : 'Aprovado',
          observations: transferred
              ? 'Transferência registrada após o segundo bimestre.'
              : '',
          approvalCriterion: 'Média mínima 7,0',
        );
    final partial = SchoolTranscriptModel.fromJson({
      'student': {'id': glauco.id, 'fullName': glauco.fullName},
      'schoolYear': 2026,
      'school': {'id': school.id, 'name': school.name},
      'classes': [
        {'id': 'class-4', 'name': '4º Ano A'}
      ],
      'terms': List.generate(
          4,
          (index) => {
                'id': 'term-${index + 1}',
                'label': '${index + 1}º Bimestre',
                'order': index + 1,
              }),
      'subjects': subjects
          .map((name) => {
                'subjectName': name,
                'scoresByTerm': {
                  'term-1': 9.0,
                  'term-2': 9.0,
                  'term-3': null,
                  'term-4': null,
                },
                'statusesByTerm': {},
                'filledTermsCount': 2,
                'situation': 'Transferido',
              })
          .toList(),
      'warnings': [],
    });
    final history = [
      elementaryRecord(1),
      elementaryRecord(2),
      elementaryRecord(3),
      elementaryRecord(4, transferred: true),
    ];

    final portrait = await PdfGeneratorService().generateSchoolTranscript(
      glauco,
      history,
      school,
      transferTranscript: partial,
      pageOrientation: TranscriptPageOrientation.portrait,
    );
    final landscape = await PdfGeneratorService().generateSchoolTranscript(
      glauco,
      history,
      school,
      transferTranscript: partial,
      pageOrientation: TranscriptPageOrientation.landscape,
    );

    expect(String.fromCharCodes(portrait.take(4)), '%PDF');
    expect(String.fromCharCodes(landscape.take(4)), '%PDF');
    save('historico_glauco_retrato_frente_verso.pdf', portrait);
    save('historico_glauco_paisagem_frente_verso.pdf', landscape);
  });

  test('inclui notas bimestrais parciais quando selecionadas na emissão',
      () async {
    final bytes = await PdfGeneratorService().generateSchoolTranscript(
      student,
      [record(1), record(2), record(3)],
      school,
      bimonthlyTranscript: transferTranscript(),
      pageOrientation: TranscriptPageOrientation.portrait,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(20000));
    save('historico_um_com_notas_bimestrais.pdf', bytes);
  });
}
