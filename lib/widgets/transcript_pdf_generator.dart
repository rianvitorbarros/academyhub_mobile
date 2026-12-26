import 'dart:math' as math;
import 'dart:typed_data';

import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/grade_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/school_transcript_model.dart';
import 'package:academyhub_mobile/services/official_document_pdf_layout.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

enum TranscriptPageOrientation { portrait, landscape }

/// Nine annual grade columns (Fundamental I and II together) require a wide
/// page so the official record remains legible and is never split by stage.
bool transcriptRequiresLandscape(Iterable<AcademicRecord> records) {
  bool hasGradeInRange(int first, int last) => records.any((record) {
        final gradeLevel = record.gradeLevel.toLowerCase();
        if (!gradeLevel.contains('ano') ||
            gradeLevel.contains('médio') ||
            gradeLevel.contains('medio') ||
            gradeLevel.contains('série') ||
            gradeLevel.contains('serie')) {
          return false;
        }
        final number = int.tryParse(
          RegExp(r'\d+').firstMatch(gradeLevel)?.group(0) ?? '',
        );
        return number != null && number >= first && number <= last;
      });

  return hasGradeInRange(1, 5) && hasGradeInRange(6, 9);
}

String transcriptEducationStageLabel(Iterable<String> gradeLevels) {
  final stages = <String>{};
  for (final gradeLevel in gradeLevels) {
    final rawGrade = gradeLevel.toLowerCase();
    final number = int.tryParse(
      RegExp(r'\d+').firstMatch(rawGrade)?.group(0) ?? '',
    );
    if (rawGrade.contains('médio') ||
        rawGrade.contains('medio') ||
        rawGrade.contains('série') ||
        rawGrade.contains('serie')) {
      stages.add('Ensino Médio');
    } else if (rawGrade.contains('infantil') ||
        rawGrade.contains('maternal') ||
        rawGrade.contains('jardim') ||
        rawGrade.contains('pré-escola') ||
        rawGrade.contains('pre-escola')) {
      stages.add('Educação Infantil');
    } else if (number != null && number >= 1 && number <= 5) {
      stages.add('Ensino Fundamental I');
    } else if (number != null && number >= 6 && number <= 9) {
      stages.add('Ensino Fundamental II');
    }
  }
  const order = [
    'Educação Infantil',
    'Ensino Fundamental I',
    'Ensino Fundamental II',
    'Ensino Médio',
  ];
  return order.where(stages.contains).join(' e ');
}

class _TranscriptStageColumns {
  final String label;
  final List<String> columns;

  const _TranscriptStageColumns(this.label, this.columns);
}

class TranscriptPdfGenerator {
  final Student student;
  final List<AcademicRecord> history;
  final SchoolTranscriptModel? transferTranscript;
  final SchoolTranscriptModel? bimonthlyTranscript;

  /// Cabeçalho, título, etiqueta do ano, assinaturas e rodapé.
  final OfficialDocumentLayout layout;

  /// Fontes do corpo do histórico, que não segue a fonte do cabeçalho.
  final pw.Font baseFont;
  final pw.Font boldFont;
  final TranscriptPageOrientation pageOrientation;

  static const _fundamentalGrades = [
    '1º Ano',
    '2º Ano',
    '3º Ano',
    '4º Ano',
    '5º Ano',
    '6º Ano',
    '7º Ano',
    '8º Ano',
    '9º Ano',
  ];
  static const _fundamentalIGrades = [
    '1º Ano',
    '2º Ano',
    '3º Ano',
    '4º Ano',
    '5º Ano',
  ];
  static const _highSchoolGrades = [
    '1ª Série',
    '2ª Série',
    '3ª Série',
  ];

  TranscriptPdfGenerator({
    required this.student,
    required this.history,
    this.transferTranscript,
    this.bimonthlyTranscript,
    required this.layout,
    required this.baseFont,
    required this.boldFont,
    this.pageOrientation = TranscriptPageOrientation.portrait,
  });

  PdfPageFormat get _pageFormat =>
      _isLandscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;

  bool get _isLandscape =>
      pageOrientation == TranscriptPageOrientation.landscape ||
      transcriptRequiresLandscape(history);

  Future<Uint8List> generate() async {
    final records = [...history]
      ..sort((a, b) => a.schoolYear.compareTo(b.schoolYear));

    if (_isLandscape) {
      // Em paisagem, o verso leva instituições, observações e assinaturas. Se
      // tudo couber em uma página só, o verso não é usado.
      final (bytes, pageCount) = await _render(records, useVerso: false);
      if (pageCount == 1) return bytes;
    }
    return (await _render(records, useVerso: _isLandscape)).$1;
  }

  Future<(Uint8List, int)> _render(
    List<AcademicRecord> records, {
    required bool useVerso,
  }) async {
    final transferred =
        records.where((record) => record.isTransferred).toList();
    final shouldAddPartialBimonthly = bimonthlyTranscript != null &&
        !(transferred.isNotEmpty &&
            transferTranscript != null &&
            transferTranscript!.schoolYear == bimonthlyTranscript!.schoolYear);
    final hasSupplementarySheet =
        (transferred.isNotEmpty && transferTranscript != null) ||
            shouldAddPartialBimonthly;
    // Último ano letivo registrado, inclusive o das notas bimestrais.
    final lastYear = [
      for (final record in records) record.schoolYear,
      if (shouldAddPartialBimonthly) bimonthlyTranscript!.schoolYear,
    ].fold<int>(0, math.max);
    final yearLabel = officialYearLabel([lastYear]);
    var pageCount = 0;

    final bytes = await OfficialDocumentLayout.renderSheets((pdf, nextGuard) {
      void addSheet({
        required String title,
        required String? trailing,
        required List<pw.Widget> body,
        pw.EdgeInsets margin = OfficialPdfStyle.transcriptMargin,
        bool signed = true,
      }) {
        final guard = nextGuard();
        pdf.addPage(pw.MultiPage(
          pageTheme: layout.pageTheme(
            format: _pageFormat,
            margin: margin,
            yearLabel: yearLabel,
          ),
          header: layout.pageHeader(
            title: title,
            trailing: trailing,
            compact: true,
          ),
          footer: (context) {
            pageCount = context.pagesCount;
            return layout.transcriptFooter(context);
          },
          build: (_) => guard.arrange(
            body,
            signed ? layout.transcriptSignatures() : null,
          ),
        ));
      }

      addSheet(
        title: 'HISTÓRICO ESCOLAR',
        trailing:
            _stageColumns(records).map((stage) => stage.label).join(' e '),
        margin: _isLandscape
            ? OfficialPdfStyle.transcriptLandscapeMargin
            : OfficialPdfStyle.transcriptMargin,
        signed: !hasSupplementarySheet,
        body: [
          pw.SizedBox(height: _isLandscape ? 4 : 8),
          _studentIdentification(),
          pw.SizedBox(height: _isLandscape ? 6 : 10),
          ..._annualResultsPages(records,
              keepInstitutionalDataOnVerso: useVerso && !hasSupplementarySheet),
          pw.SizedBox(height: _isLandscape ? 6 : 8),
          // O título não fica no pé da página, longe da tabela.
          pw.NewPage(freeSpace: 70),
          _sectionTitle('Instituições de ensino por série/ano'),
          _institutionsTable(records),
          pw.SizedBox(height: _isLandscape ? 6 : 8),
          _annualNotes(records),
        ],
      );

      if (transferred.isNotEmpty && transferTranscript != null) {
        final record = transferred.last;
        addSheet(
          title: 'FICHA INDIVIDUAL - TRANSFERÊNCIA DURANTE O ANO LETIVO',
          trailing: 'Ano letivo ${record.schoolYear}',
          body: [
            pw.SizedBox(height: 8),
            _transferIdentification(record),
            pw.SizedBox(height: 10),
            ..._transferPages(record, transferTranscript!),
          ],
        );
      }
      if (shouldAddPartialBimonthly) {
        final transcript = bimonthlyTranscript!;
        final record = records
                .where((record) => record.schoolYear == transcript.schoolYear)
                .lastOrNull ??
            records.lastOrNull;
        addSheet(
          title: 'FICHA INDIVIDUAL - NOTAS BIMESTRAIS PARCIAIS',
          trailing: 'Ano letivo ${transcript.schoolYear}',
          body: [
            pw.SizedBox(height: 8),
            _partialBimonthlyIdentification(record, transcript),
            pw.SizedBox(height: 10),
            ..._partialBimonthlyPages(record, transcript),
          ],
        );
      }
    });
    return (bytes, pageCount);
  }

  pw.Widget _studentIdentification() => _box(pw.Column(children: [
        _infoRow([
          ['Aluno(a)', student.fullName, 5],
          ['Matrícula', _enrollment, 2],
          [
            'Nascimento',
            student.hasBirthDate
                ? DateFormat('dd/MM/yyyy').format(student.birthDate)
                : 'Não informado',
            2,
          ],
        ]),
        pw.SizedBox(height: _isLandscape ? 3 : 5),
        pw.Divider(color: PdfColors.grey300, thickness: .45),
        pw.SizedBox(height: _isLandscape ? 3 : 5),
        _infoRow([
          ['Naturalidade', _value(student.birthPlace), 2],
          ['Nacionalidade', _value(student.nationality), 2],
          ['UF cadastrada', _value(student.address.state), 1],
          ['Mãe', _value(student.resolvedMotherName), _isLandscape ? 3 : 4],
          if (_isLandscape) ['Pai', _value(student.resolvedFatherName), 2],
          if (_isLandscape) ['Responsável(is)', _responsible, 3],
        ]),
        if (!_isLandscape) ...[
          pw.SizedBox(height: 5),
          pw.Divider(color: PdfColors.grey300, thickness: .45),
          pw.SizedBox(height: 5),
          _infoRow([
            ['Pai', _value(student.resolvedFatherName), 4],
            ['Responsável(is)', _responsible, 5],
          ]),
        ],
      ]));

  List<String> _columns(List<AcademicRecord> records) {
    final hasFundamentalI = _fundamentalIGrades.any((grade) => records.any(
        (record) => _normalize(record.gradeLevel).contains(_normalize(grade))));
    final hasFundamentalII = _fundamentalGrades.skip(5).any((grade) =>
        records.any((record) =>
            _normalize(record.gradeLevel).contains(_normalize(grade))));
    final hasHighSchool = records.any((record) {
      final level = _normalize(record.gradeLevel);
      return level.contains('serie') || level.contains('medio');
    });

    // The curriculum structure must remain visible even before the student
    // reaches its final grade. Blank cells mean "not yet attended"; only
    // persisted academic records receive grades or annual metrics.
    final columns = <String>[
      if (hasFundamentalI) ..._fundamentalIGrades,
      if (hasFundamentalII) ..._fundamentalGrades.skip(5),
      if (hasHighSchool) ..._highSchoolGrades,
    ];
    if (columns.isNotEmpty) return columns;
    return records.map((record) => record.gradeLevel).toSet().toList();
  }

  List<pw.Widget> _annualResultsPages(
    List<AcademicRecord> records, {
    required bool keepInstitutionalDataOnVerso,
  }) {
    final stages = _stageColumns(records);
    final widgets = <pw.Widget>[];
    for (var stageIndex = 0; stageIndex < stages.length; stageIndex++) {
      final stage = stages[stageIndex];
      final columns = stage.columns;
      final groups = _columnGroups(columns);
      final subjects = _subjectsForColumns(records, columns);
      if (stageIndex > 0) widgets.add(pw.NewPage());
      widgets.add(
          _sectionTitle('Resultados anuais consolidados • ${stage.label}'));
      if (_hasFundamentalStagesDivision(columns)) {
        widgets.add(_fundamentalStagesDivision());
      }
      widgets
          .add(_annualResultsTableForColumns(records, subjects, groups.first));
      for (var index = 1; index < groups.length; index++) {
        widgets.addAll([
          pw.NewPage(),
          _sectionTitle(
              'Resultados anuais consolidados • ${stage.label} • continuação'),
          pw.SizedBox(height: 6),
          _annualResultsTableForColumns(records, subjects, groups[index]),
        ]);
      }
    }
    // In an ordinary landscape transcript, reserve the reverse for the
    // institutional, observation and signature blocks. A transfer/partial
    // attachment already occupies that reverse and must not create a blank
    // intermediate page.
    if (_isLandscape && keepInstitutionalDataOnVerso) widgets.add(pw.NewPage());
    return widgets;
  }

  List<_TranscriptStageColumns> _stageColumns(List<AcademicRecord> records) {
    final stages = <_TranscriptStageColumns>[];
    bool hasAny(Iterable<String> options) => options.any((grade) => records.any(
        (record) => _normalize(record.gradeLevel).contains(_normalize(grade))));
    const fundamentalIi = ['6º Ano', '7º Ano', '8º Ano', '9º Ano'];
    final hasFundamentalI = hasAny(_fundamentalIGrades);
    final hasFundamentalII = hasAny(fundamentalIi);
    if (hasFundamentalI && hasFundamentalII) {
      stages.add(const _TranscriptStageColumns(
          'Ensino Fundamental I e II', _fundamentalGrades));
    } else if (hasFundamentalI) {
      stages.add(const _TranscriptStageColumns(
          'Ensino Fundamental I', _fundamentalIGrades));
    } else if (hasFundamentalII) {
      stages.add(const _TranscriptStageColumns(
          'Ensino Fundamental II', fundamentalIi));
    }
    if (records.any((record) {
      final level = _normalize(record.gradeLevel);
      return level.contains('serie') || level.contains('medio');
    })) {
      stages.add(
          const _TranscriptStageColumns('Ensino Médio', _highSchoolGrades));
    }
    if (stages.isEmpty) {
      stages.add(_TranscriptStageColumns(
          _educationStageLabel(records).isEmpty
              ? 'Etapa de ensino'
              : _educationStageLabel(records),
          _columns(records)));
    }
    return stages;
  }

  List<List<String>> _columnGroups(List<String> columns) {
    // A portrait A4 supports all five columns of a curricular stage. Wider
    // or legacy stages continue safely without reducing legibility.
    final perPage = _isLandscape
        ? columns.length
        : (columns.length <= 5 ? columns.length : 5);
    return [
      for (var start = 0; start < columns.length; start += perPage)
        columns.skip(start).take(perPage).toList(),
    ];
  }

  bool _hasFundamentalStagesDivision(List<String> columns) =>
      columns.length == _fundamentalGrades.length &&
      columns.asMap().entries.every((entry) =>
          _normalize(entry.value) == _normalize(_fundamentalGrades[entry.key]));

  /// Keeps the two elementary stages identifiable without breaking the
  /// continuous annual-results grid into separate tables.
  pw.Widget _fundamentalStagesDivision() => pw.Container(
        decoration: pw.BoxDecoration(
          color: PdfColors.indigo50,
          border: pw.Border(
            left: const pw.BorderSide(color: PdfColors.grey500, width: .45),
            right: const pw.BorderSide(color: PdfColors.grey500, width: .45),
            top: const pw.BorderSide(color: PdfColors.grey500, width: .45),
          ),
        ),
        child: pw.Row(children: [
          pw.Expanded(flex: 350, child: pw.SizedBox()),
          pw.Expanded(
            flex: 560,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Text(
                'ENSINO FUNDAMENTAL I',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: boldFont,
                  fontSize: 6.7,
                  color: PdfColors.indigo900,
                ),
              ),
            ),
          ),
          pw.Expanded(
            flex: 448,
            child: pw.Container(
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  left: pw.BorderSide(color: PdfColors.indigo700, width: 1.2),
                ),
              ),
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Text(
                'ENSINO FUNDAMENTAL II',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: boldFont,
                  fontSize: 6.7,
                  color: PdfColors.indigo900,
                ),
              ),
            ),
          ),
        ]),
      );

  List<String> _subjectsForColumns(
      List<AcademicRecord> records, List<String> columns) {
    final subjects = <String, String>{};
    for (final record in records.where((record) => columns.any((column) =>
        _normalize(record.gradeLevel).contains(_normalize(column))))) {
      for (final grade in record.grades) {
        subjects.putIfAbsent(
            _normalize(grade.historicalName), () => grade.historicalName);
      }
    }
    final subjectList = subjects.values.toList()
      ..sort((a, b) => a.compareTo(b));
    return subjectList;
  }

  pw.Widget _annualResultsTableForColumns(
    List<AcademicRecord> records,
    List<String> subjectList,
    List<String> columns,
  ) {
    final rows = <List<String>>[
      ['Componentes curriculares', ...columns],
      ...subjectList.map((subject) => [
            subject,
            ...columns.map((column) {
              final record = _recordForColumn(records, column);
              if (record == null || record.isTransferred) return '**';
              final grade = _gradeFor(record, subject);
              return grade == null ? '**' : _gradeDisplay(grade);
            }),
          ]),
      [
        records.any((record) => record.isTransferred)
            ? 'Frequência anual / apurada (%)'
            : 'Frequência anual (%)',
        ...columns.map((column) => _metric(records, column,
            (record) => record.transcriptFrequency?.toStringAsFixed(1)))
      ],
      [
        records.any((record) => record.isTransferred)
            ? 'Carga horária anual / cumprida'
            : 'Carga horária anual',
        ...columns.map((column) =>
            _metric(records, column, (record) => record.transcriptWorkload))
      ],
      [
        records.any((record) => record.isTransferred)
            ? 'Dias letivos / registrados'
            : 'Dias letivos',
        ...columns.map((column) => _metric(records, column,
            (record) => record.transcriptSchoolDays?.toString()))
      ],
      [
        'Resultado final',
        ...columns.map((column) => _metric(
            records, column, (record) => record.finalResult.toUpperCase()))
      ],
    ];
    final columnWidths = <int, pw.TableColumnWidth>{
      0: const pw.FlexColumnWidth(3.5),
      for (var index = 1; index <= columns.length; index++)
        index: const pw.FlexColumnWidth(1.12),
    };
    return pw.TableHelper.fromTextArray(
      data: rows,
      headerCount: 1,
      border: pw.TableBorder.all(color: PdfColors.grey500, width: .45),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
      headerStyle: pw.TextStyle(
        font: boldFont,
        fontSize: _isLandscape ? 7.2 : 9,
        color: PdfColors.white,
      ),
      cellStyle: pw.TextStyle(
        font: baseFont,
        fontSize: _isLandscape ? 7.2 : 9,
      ),
      cellAlignment: pw.Alignment.center,
      cellAlignments: {0: pw.Alignment.centerLeft},
      columnWidths: columnWidths,
      cellPadding: _isLandscape
          ? const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 1.1)
          : const pw.EdgeInsets.symmetric(horizontal: 3.5, vertical: 3.5),
    );
  }

  String _educationStageLabel(List<AcademicRecord> records) {
    return transcriptEducationStageLabel(
      records.map((record) => record.gradeLevel),
    );
  }

  pw.Widget _institutionsTable(List<AcademicRecord> records) =>
      pw.TableHelper.fromTextArray(
        headers: const [
          'Série/Ano',
          'Ano letivo',
          'Instituição',
          'INEP',
          'Cidade',
          'UF'
        ],
        data: records
            .map((record) => [
                  record.gradeLevel,
                  '${record.schoolYear}',
                  record.schoolName,
                  record.inepCode,
                  record.city,
                  record.state,
                ])
            .toList(),
        border: pw.TableBorder.all(color: PdfColors.grey500, width: .45),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
        headerStyle: pw.TextStyle(
            font: boldFont,
            fontSize: _isLandscape ? 7.5 : 9,
            color: PdfColors.white),
        cellStyle:
            pw.TextStyle(font: baseFont, fontSize: _isLandscape ? 7.5 : 9),
        cellPadding: _isLandscape
            ? const pw.EdgeInsets.all(2)
            : const pw.EdgeInsets.all(5),
        columnWidths: {
          0: const pw.FlexColumnWidth(1.1),
          1: const pw.FlexColumnWidth(.9),
          2: const pw.FlexColumnWidth(3.6),
          3: const pw.FlexColumnWidth(1.25),
          4: const pw.FlexColumnWidth(1.7),
          5: const pw.FlexColumnWidth(.65),
        },
      );

  pw.Widget _annualNotes(List<AcademicRecord> records) {
    final observations = records
        .where((record) => record.observations.trim().isNotEmpty)
        .map((record) =>
            '${record.gradeLevel}/${record.schoolYear}: ${record.observations}')
        .join('\n');
    final criteria = records
        .map((record) => record.approvalCriterion.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(' | ');
    return _box(
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Observações', style: pw.TextStyle(font: boldFont, fontSize: 9)),
      pw.Text(
          observations.isEmpty ? 'Sem observações registradas.' : observations,
          style: pw.TextStyle(
              font: baseFont,
              fontSize: _isLandscape ? 8 : 9,
              height: _isLandscape ? 1.1 : 1.3)),
      if (criteria.isNotEmpty) ...[
        pw.SizedBox(height: 5),
        pw.Text('Critério de aprovação: $criteria',
            style: pw.TextStyle(font: baseFont, fontSize: 9)),
      ],
      pw.SizedBox(height: 4),
      pw.Text(
        '** indica informação não registrada, não aplicável ou ainda não cursada. Em transferência, frequência, carga horária e dias letivos refletem somente dados efetivamente apurados.',
        style: pw.TextStyle(font: baseFont, fontSize: _isLandscape ? 6.7 : 8),
      ),
    ]));
  }

  pw.Widget _transferIdentification(AcademicRecord record) => _box(_infoRow([
        ['Aluno(a)', student.fullName, 4],
        ['Série/Ano', record.gradeLevel, 2],
        ['Ano letivo', '${record.schoolYear}', 2],
        ['Situação', 'TRANSFERIDO', 2],
      ]));

  pw.Widget _partialBimonthlyIdentification(
    AcademicRecord? record,
    SchoolTranscriptModel transcript,
  ) =>
      _box(_infoRow([
        ['Aluno(a)', student.fullName, 4],
        [
          'Série/Ano',
          record?.gradeLevel ?? transcript.classesLabel,
          2,
        ],
        ['Ano letivo', '${transcript.schoolYear}', 2],
        ['Situação', 'EM ANDAMENTO', 2],
      ]));

  List<pw.Widget> _transferPages(
    AcademicRecord record,
    SchoolTranscriptModel transcript,
  ) {
    final firstPageLimit = _isLandscape ? 17 : 12;
    if (transcript.subjects.length <= firstPageLimit) {
      return [
        _sectionTitle(
            'Notas parciais por bimestre • ${transcriptEducationStageLabel([
              record.gradeLevel
            ])}'),
        pw.SizedBox(height: 6),
        _transferTable(record, transcript, transcript.subjects),
        pw.SizedBox(height: 10),
        _transferObservation(record),
      ];
    }
    return [
      _transferTable(
        record,
        transcript,
        transcript.subjects.take(firstPageLimit).toList(),
      ),
      pw.NewPage(),
      _sectionTitle(
        'Continuação da ficha individual • ${record.gradeLevel} • ${record.schoolYear}',
      ),
      pw.SizedBox(height: 6),
      _transferTable(
        record,
        transcript,
        transcript.subjects.skip(firstPageLimit).toList(),
      ),
      pw.SizedBox(height: 10),
      _transferObservation(record),
    ];
  }

  List<pw.Widget> _partialBimonthlyPages(
    AcademicRecord? record,
    SchoolTranscriptModel transcript,
  ) {
    final firstPageLimit = _isLandscape ? 30 : 24;
    final firstSubjects = transcript.subjects.take(firstPageLimit).toList();
    final widgets = <pw.Widget>[
      _transferTable(
        record,
        transcript,
        firstSubjects,
        situationLabel: null,
      ),
    ];
    if (transcript.subjects.length > firstPageLimit) {
      widgets.addAll([
        pw.NewPage(),
        _sectionTitle(
          'Continuação das notas bimestrais • ${record?.gradeLevel ?? transcript.classesLabel} • ${transcript.schoolYear}',
        ),
        pw.SizedBox(height: 6),
        _transferTable(
          record,
          transcript,
          transcript.subjects.skip(firstPageLimit).toList(),
          situationLabel: null,
        ),
      ]);
    }
    widgets.addAll([
      pw.SizedBox(height: 10),
      _box(pw.Text(
        'Notas registradas até a data desta emissão. Bimestres ainda não cursados ou sem lançamento permanecem em branco e não representam nota zero.',
        style: pw.TextStyle(font: baseFont, fontSize: 8.5, height: 1.3),
      )),
    ]);
    return widgets;
  }

  pw.Widget _transferTable(AcademicRecord? record,
      SchoolTranscriptModel transcript, List<SchoolTranscriptSubject> subjects,
      {String? situationLabel = 'Transferido'}) {
    final terms =
        List.generate(4, (index) => transcript.termForBimester(index + 1));
    final rows = <List<String>>[
      [
        'Componente curricular',
        'C.H.',
        ...List.generate(4, (index) => '${index + 1}º bim.'),
        'Recup.',
        'Faltas',
        'Situação'
      ],
      ...subjects.map((subject) {
        final historical =
            record == null ? null : _gradeFor(record, subject.subjectName);
        return [
          subject.subjectName,
          historical?.workloadHours?.toStringAsFixed(0) ?? '**',
          ...terms.map((term) =>
              term == null ? '**' : _score(subject.scoresByTerm[term.id])),
          '**',
          '**',
          situationLabel ?? subject.situation,
        ];
      }),
    ];
    return pw.TableHelper.fromTextArray(
      data: rows,
      headerCount: 1,
      border: pw.TableBorder.all(color: PdfColors.grey500, width: .45),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
      headerStyle: pw.TextStyle(
          font: boldFont,
          fontSize: _isLandscape ? 8.1 : 7.3,
          color: PdfColors.white),
      cellStyle:
          pw.TextStyle(font: baseFont, fontSize: _isLandscape ? 8.1 : 7.3),
      cellPadding: _isLandscape
          ? const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3.2)
          : const pw.EdgeInsets.symmetric(horizontal: 1.6, vertical: 3),
      cellAlignment: pw.Alignment.center,
      cellAlignments: {0: pw.Alignment.centerLeft},
      columnWidths: {
        0: const pw.FlexColumnWidth(2.75),
        1: const pw.FlexColumnWidth(.55),
        2: const pw.FlexColumnWidth(.68),
        3: const pw.FlexColumnWidth(.68),
        4: const pw.FlexColumnWidth(.68),
        5: const pw.FlexColumnWidth(.68),
        6: const pw.FlexColumnWidth(.58),
        7: const pw.FlexColumnWidth(.58),
        8: const pw.FlexColumnWidth(1.18),
      },
    );
  }

  pw.Widget _transferObservation(AcademicRecord record) => _box(pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Observações',
              style: pw.TextStyle(font: boldFont, fontSize: 9)),
          pw.Text(
            'O(a) estudante foi transferido(a) durante o ano letivo de ${record.schoolYear}, na série ${record.gradeLevel}. Os campos ** indicam informação não registrada, não aplicável ou período ainda não cursado.'
            '${record.observations.trim().isEmpty ? '' : ' ${record.observations.trim()}'}',
            style: pw.TextStyle(font: baseFont, fontSize: 9, height: 1.3),
          ),
        ],
      ));

  pw.Widget _box(pw.Widget child) => pw.Container(
        width: double.infinity,
        padding: _isLandscape
            ? const pw.EdgeInsets.all(4)
            : const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: .5),
            color: PdfColors.grey50),
        child: child,
      );

  pw.Widget _sectionTitle(String text) => pw.Container(
        width: double.infinity,
        padding: pw.EdgeInsets.symmetric(
            horizontal: 8, vertical: _isLandscape ? 3 : 5),
        color: PdfColors.indigo50,
        child: pw.Text(text,
            style: pw.TextStyle(
                font: boldFont, fontSize: 10, color: PdfColors.indigo900)),
      );

  pw.Widget _infoRow(List<List<dynamic>> fields) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: fields.expand((field) sync* {
          yield pw.Expanded(
            flex: field[2] as int,
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(field[0] as String,
                      style: pw.TextStyle(
                          font: baseFont,
                          fontSize: 8,
                          color: PdfColors.grey700)),
                  pw.Text(_value(field[1] as String?),
                      style: pw.TextStyle(font: boldFont, fontSize: 10)),
                ]),
          );
          yield pw.SizedBox(width: 8);
        }).toList()
          ..removeLast(),
      );

  AcademicRecord? _recordForColumn(
      List<AcademicRecord> records, String column) {
    for (final record in records.reversed) {
      if (_normalize(record.gradeLevel).contains(_normalize(column))) {
        return record;
      }
    }
    return null;
  }

  Grade? _gradeFor(AcademicRecord record, String subject) {
    for (final grade in record.grades) {
      if (_normalize(grade.historicalName) == _normalize(subject)) {
        return grade;
      }
    }
    return null;
  }

  String _metric(List<AcademicRecord> records, String column,
      String? Function(AcademicRecord) read) {
    final record = _recordForColumn(records, column);
    return record == null ? '**' : read(record) ?? '**';
  }

  String _gradeDisplay(Grade grade) {
    if (grade.specialStatus == 'not_taken') return 'NC';
    if (grade.specialStatus == 'not_offered') return 'NO';
    if (grade.concept.trim().isNotEmpty) return grade.concept.trim();
    if (grade.finalGrade != null) return grade.finalGrade!.toStringAsFixed(1);
    return grade.gradeValue;
  }

  String _score(double? value) =>
      value == null ? '**' : value.toStringAsFixed(1);
  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  String _value(String? value) =>
      value == null || value.trim().isEmpty ? 'Não informado' : value.trim();
  String get _enrollment => _value(student.enrollmentNumber);
  String get _responsible {
    final names = student.tutors
        .map((link) => link.tutorInfo.fullName.trim())
        .where((name) => name.isNotEmpty)
        .toList();
    return names.isEmpty ? 'Não informado' : names.join(' / ');
  }
}
