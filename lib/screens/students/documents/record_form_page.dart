import 'package:academyhub_mobile/model/academic_history_context_model.dart';
import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/model/grade_model.dart';
import 'package:academyhub_mobile/model/subject_model.dart';
import 'package:academyhub_mobile/screens/students/flows/person_fields.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/academic_history_service.dart';
import 'package:academyhub_mobile/services/student_service.dart';
import 'package:academyhub_mobile/services/subject_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const brazilianStates = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', //
  'MG', 'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', //
  'SP', 'SE', 'TO',
];

const _gradeLevels = [
  'Maternal', 'Jardim I', 'Jardim II', '1º Ano', '2º Ano', '3º Ano', //
  '4º Ano', '5º Ano', '6º Ano', '7º Ano', '8º Ano', '9º Ano',
  '1ª Série do Ensino Médio',
  '2ª Série do Ensino Médio',
  '3ª Série do Ensino Médio',
];

const _results = [
  'Aprovado', 'Reprovado', 'Transferido', 'Em andamento', 'Outro', //
];

double? parseGrade(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

String formatGrade(double? value) =>
    value == null ? '' : value.toStringAsFixed(1).replaceAll('.', ',');

/// Vazio, ou um número de 0 a 10.
String? optionalGrade(String text) {
  if (text.trim().isEmpty) return null;
  final value = parseGrade(text);
  return value == null || value < 0 || value > 10 ? 'De 0 a 10' : null;
}

/// Um ano do histórico, novo ou já cadastrado. Devolve true quando salvou.
class RecordFormPage extends StatefulWidget {
  final StudentFile file;
  final AcademicRecord? record;
  const RecordFormPage({super.key, required this.file, this.record});

  @override
  State<RecordFormPage> createState() => _RecordFormPageState();
}

class _RecordFormPageState extends State<RecordFormPage> {
  final _form = GlobalKey<FormState>();
  final _history = AcademicHistoryService();

  AcademicRecord? get _record => widget.record;
  late final _school = _text(_record?.schoolName);
  late final _inep = _text(_record?.inepCode);
  late final _city = _text(_record?.city);
  late final _workload = _text(_record?.annualWorkload);
  late final _frequency = _text(_record?.annualFrequency?.toString());
  late final _days = _text(_record?.schoolDays?.toString());
  late final _criterion = _text(_record?.approvalCriterion);
  late final _notes = _text(_record?.observations);

  late int _year = _record?.schoolYear ??
      widget.file.enrollment?.academicYear ??
      DateTime.now().year;
  late String? _level = _record?.gradeLevel;
  late String _state =
      brazilianStates.contains(_record?.state) ? _record!.state : 'PA';
  late String _result = (_record?.finalResult ?? '').isEmpty
      ? 'Em andamento'
      : _record!.finalResult;
  late DateTime? _transferDate = _record?.transferDate;
  late bool _here = _record == null ||
      _record!.institutionType == AcademicRecord.institutionCurrentSchool;
  late String _mode =
      _record?.gradeEntryMode ?? AcademicRecord.gradeEntryFinalOnly;
  late final List<_GradeRow> _grades = [
    for (final grade in _record?.grades ?? const <Grade>[]) _GradeRow(grade),
  ];

  AcademicHistoryContext? _context;
  bool _loading = true;
  bool _filling = false;
  bool _saving = false;
  bool _dirty = false;

  /// Preenchido pelos boletins: a API marca o registro como importado.
  bool _imported = false;

  bool get _bimonthly => _mode == AcademicRecord.gradeEntryBimonthly;

  static TextEditingController _text(String? value) =>
      TextEditingController(text: value ?? '');

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  @override
  void dispose() {
    for (final field in [
      _school, _inep, _city, _workload, _frequency, _days, _criterion, //
      _notes,
    ]) {
      field.dispose();
    }
    for (final grade in _grades) {
      grade.dispose();
    }
    super.dispose();
  }

  Future<void> _loadContext() async {
    try {
      final found = await _history.getContext(
          token: widget.file.token,
          studentId: widget.file.studentId,
          schoolYear: _year);
      if (!mounted) return;
      setState(() {
        _context = found;
        if (_record == null) {
          final grade = found.enrollment?.grade ?? '';
          if (grade.isNotEmpty) _level = grade;
          _useSchool();
          for (final subject in found.curriculumSubjects) {
            _add(subject);
          }
        } else if (_record!.institutionType ==
            AcademicRecord.institutionLegacy) {
          _here = _sameSchool(_record!, found.school);
        }
      });
    } catch (_) {
      // O formulário funciona sem as sugestões; só não vem preenchido.
    }
    if (mounted) setState(() => _loading = false);
  }

  static bool _sameSchool(
      AcademicRecord record, AcademicHistoryInstitution? school) {
    if (school == null) return false;
    if (record.inepCode.isNotEmpty && school.inepCode.isNotEmpty) {
      return record.inepCode == school.inepCode;
    }
    return foldText(record.schoolName) == foldText(school.name) &&
        foldText(record.city) == foldText(school.city);
  }

  void _useSchool() {
    final school = _context?.school;
    if (school == null) return;
    _school.text = school.name;
    _inep.text = school.inepCode;
    _city.text = school.city;
    if (brazilianStates.contains(school.state)) _state = school.state;
  }

  /// Verdadeiro se a disciplina ainda não estava na lista.
  bool _add(Grade grade) {
    final repeated = _grades.any((row) =>
        (grade.subjectId ?? '').isNotEmpty &&
            row.grade.subjectId == grade.subjectId ||
        foldText(row.name.text) == foldText(grade.historicalName));
    if (!repeated) _grades.add(_GradeRow(grade));
    return !repeated;
  }

  void _touch(VoidCallback change) => setState(() {
        change();
        _dirty = true;
      });

  Future<void> _addSubject() async {
    final List<SubjectModel> subjects;
    try {
      subjects = await SubjectService().getAllSubjects(widget.file.token);
    } catch (error) {
      if (mounted) showAppError(context, error);
      return;
    }
    if (!mounted) return;
    subjects.sort((a, b) => a.name.compareTo(b.name));
    final picked = await pickOption<String>(context,
        title: 'Adicionar disciplina',
        options: [
          const AppOption('', 'Outra disciplina', 'Escrever o nome'),
          for (final subject in subjects)
            AppOption(subject.id, subject.name, subject.level),
        ]);
    if (picked == null || !mounted) return;
    if (picked.isEmpty) {
      _touch(() => _grades.add(_GradeRow(const Grade(
          subjectName: '',
          historicalName: '',
          gradeValue: '',
          origin: 'manual'))));
      return;
    }
    final subject = subjects.firstWhere((item) => item.id == picked);
    var added = false;
    _touch(() => added = _add(Grade(
        subjectId: subject.id,
        subjectName: subject.name,
        historicalName: subject.name,
        gradeValue: '',
        origin: 'manual')));
    if (!added) showAppMessage(context, 'Esta disciplina já está na lista.');
  }

  /// Traz as notas dos boletins do ano. Só preenche; quem salva é a pessoa.
  Future<void> _fillFromReportCards() async {
    setState(() => _filling = true);
    try {
      final preview = await _history.previewImport(
          token: widget.file.token,
          studentId: widget.file.studentId,
          schoolYear: _year);
      if (!mounted) return;
      if (preview.subjects.isEmpty) {
        showAppMessage(context, 'Não há notas lançadas nos boletins de $_year.',
            error: true);
        return;
      }
      _touch(() {
        if (preview.gradeLevel.isNotEmpty) _level = preview.gradeLevel;
        _mode = AcademicRecord.gradeEntryBimonthly;
        _imported = _record == null;
        for (final subject in preview.subjects) {
          final scores = subject['scoresByTerm'] is Map
              ? subject['scoresByTerm'] as Map
              : const {};
          final terms = List<double?>.filled(4, null);
          for (final term in preview.terms) {
            final order = (term['order'] as num?)?.toInt() ?? 0;
            if (order < 1 || order > 4) continue;
            terms[order - 1] = (scores[term['id']] as num?)?.toDouble();
          }
          final id = subject['subjectId']?.toString();
          final name = subject['subjectName']?.toString() ?? 'Disciplina';
          var row = _grades
              .where((row) =>
                  (id ?? '').isNotEmpty && row.grade.subjectId == id ||
                  foldText(row.name.text) == foldText(name))
              .firstOrNull;
          if (row == null) {
            row = _GradeRow(Grade(
                subjectId: id,
                subjectName: name,
                historicalName: name,
                gradeValue: '',
                origin: 'system_import'));
            _grades.add(row);
          }
          row.fill(terms);
        }
      });
      showAppMessage(context, 'Notas preenchidas. Confira antes de salvar.');
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _filling = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final moved = _result == 'Transferido';
    if (!_form.currentState!.validate() ||
        _level == null ||
        moved && _transferDate == null) {
      setState(() => _tried = true);
      showAppMessage(context, 'Confira os campos marcados.', error: true);
      return;
    }
    setState(() => _saving = true);
    final old = _record;
    // A matrícula sugerida só vale para o ano dela.
    final found = _context?.enrollment;
    final enrollment = found?.academicYear == _year ? found : null;
    final record = AcademicRecord(
      raw: old?.raw ?? const {},
      id: old?.id ?? '',
      gradeLevel: _level!,
      schoolYear: _year,
      schoolName: _school.text.trim(),
      inepCode: _inep.text.trim(),
      city: _city.text.trim(),
      state: _state,
      enrollmentId: old?.enrollmentId ?? enrollment?.id,
      classId: old?.classId ?? enrollment?.classId,
      grades: [for (final row in _grades) row.result(_bimonthly)],
      annualWorkload: _workload.text.trim(),
      annualFrequency: parseGrade(_frequency.text),
      schoolDays: int.tryParse(_days.text.trim()),
      completedWorkloadHours: old?.completedWorkloadHours,
      completedFrequency: old?.completedFrequency,
      completedSchoolDays: old?.completedSchoolDays,
      transferDate: moved ? _transferDate : null,
      metricsMeasuredThrough: old?.metricsMeasuredThrough,
      metricsSource: old?.metricsSource,
      finalResult: _result,
      observations: _notes.text.trim(),
      approvalCriterion: _criterion.text.trim(),
      institutionType: _here
          ? AcademicRecord.institutionCurrentSchool
          : AcademicRecord.institutionExternalSchool,
      gradeEntryMode: _mode,
      origin: old?.origin ?? 'manual',
      gradingFormulaSnapshot: old?.gradingFormulaSnapshot,
    );
    final file = widget.file;
    try {
      if (old != null) {
        await StudentService()
            .updateHistoryRecord(file.token, file.studentId, old.id, record);
      } else if (_imported) {
        await _history.importRecord(
            token: file.token, studentId: file.studentId, record: record);
      } else {
        await StudentService()
            .addHistoryRecord(file.token, file.studentId, record);
      }
      await file.refreshStudent();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppError(context, error);
    }
  }

  bool _tried = false;

  Future<void> _leave() async {
    final discard = await confirmAction(context,
        title: 'Sair sem salvar?',
        message: 'O que você mudou neste ano do histórico será perdido.',
        confirm: 'Sair sem salvar',
        cancel: 'Continuar editando',
        destructive: true);
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_dirty && !_saving,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !_saving) _leave();
        },
        child: AppPage(
          title: _record == null
              ? 'Adicionar ano'
              : '${_record!.gradeLevel} de ${_record!.schoolYear}',
          subtitle: widget.file.student.fullName,
          body: _loading
              ? const AppSkeletonList()
              : Form(
                  key: _form,
                  onChanged: () => _dirty = true,
                  child: _fields(context)),
          bottom: AppButton('Salvar histórico',
              expand: true,
              loading: _saving,
              onPressed: _loading ? null : _save),
        ),
      );

  Widget _fields(BuildContext context) {
    final c = AppColors.of(context);
    final now = DateTime.now().year;
    final moved = _result == 'Transferido';
    final results = _context?.finalResults.isNotEmpty == true
        ? _context!.finalResults
        : _results;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSelect<String>('Série',
          value: _level,
          hint: 'Escolher série',
          error: _tried && _level == null ? 'Escolha a série.' : null,
          options: [
            for (final level in {
              ..._gradeLevels,
              if ((_level ?? '').isNotEmpty) _level!,
            })
              AppOption(level, level),
          ],
          onChanged: (value) => _touch(() => _level = value)),
      AppSelect<int>('Ano letivo',
          value: _year,
          options: [
            for (final year in {
              for (var year = now + 1; year > now - 38; year--) year,
              _year,
            })
              AppOption(year, '$year'),
          ],
          onChanged: (value) => _touch(() => _year = value)),
      AppSelect<String>('Resultado final',
          value: _result,
          options: [
            for (final result in {...results, _result})
              AppOption(result, result),
          ],
          onChanged: (value) => _touch(() => _result = value)),
      if (moved)
        AppTapField('Data da transferência',
            text: _transferDate == null ? null : formatDay(_transferDate!),
            hint: 'Escolher data',
            error: _tried && _transferDate == null ? 'Escolha a data.' : null,
            help: 'A carga horária e a frequência saem das presenças até essa '
                'data.',
            icon: PhosphorIcons.calendar_blank, onTap: () async {
          final day = await showDatePicker(
              context: context,
              initialDate: _transferDate ?? DateTime.now(),
              firstDate: DateTime(_year - 1),
              lastDate: DateTime(_year + 2),
              locale: const Locale('pt', 'BR'));
          if (day != null) _touch(() => _transferDate = day);
        }),
      const AppSectionTitle('Escola'),
      AppSwitch('Cursou nesta escola',
          value: _here,
          onChanged: (value) => _touch(() {
                _here = value;
                if (value) _useSchool();
              })),
      const SizedBox(height: 8),
      if (_here)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
              [
                _school.text,
                [_city.text, _state]
                    .where((part) => part.trim().isNotEmpty)
                    .join('/'),
                if (_inep.text.trim().isNotEmpty) 'INEP ${_inep.text}',
              ].where((part) => part.trim().isNotEmpty).join(' · '),
              style: appText(14.5, c.textMid)),
        )
      else ...[
        AppField('Nome da escola',
            controller: _school,
            required: true,
            validator: requiredText,
            capitalization: TextCapitalization.words),
        AppField('Cidade',
            controller: _city,
            required: true,
            validator: requiredText,
            capitalization: TextCapitalization.words),
        AppSelect<String>('Estado',
            value: _state,
            options: [
              for (final state in brazilianStates) AppOption(state, state),
            ],
            onChanged: (value) => _touch(() => _state = value)),
        AppField('Código INEP (opcional)',
            controller: _inep,
            keyboard: TextInputType.number,
            formatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ]),
      ],
      const AppSectionTitle('Notas'),
      if (_here)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppButton('Preencher com os boletins de $_year',
              icon: PhosphorIcons.download_simple,
              kind: AppButtonKind.outlined,
              loading: _filling,
              onPressed: _fillFromReportCards),
        ),
      AppLabeled('Como lançar',
          child: AppChoice<String>(
            options: const [
              (AcademicRecord.gradeEntryFinalOnly, 'Só a nota final'),
              (AcademicRecord.gradeEntryBimonthly, 'Por bimestre'),
            ],
            value: _mode,
            onChanged: (value) => _touch(() => _mode = value),
          )),
      for (final row in _grades)
        Padding(
          key: ObjectKey(row),
          padding: const EdgeInsets.only(bottom: 12),
          child: _gradeCard(row, c),
        ),
      AppButton('Adicionar disciplina',
          icon: PhosphorIcons.plus,
          kind: AppButtonKind.outlined,
          onPressed: _addSubject),
      const SizedBox(height: 16),
      const AppSectionTitle('Dados do ano'),
      if (!moved) ...[
        AppField('Carga horária (horas)',
            controller: _workload, keyboard: TextInputType.number),
        AppField('Frequência (%)',
            controller: _frequency,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
            validator: (text) {
          if (text.trim().isEmpty) return null;
          final value = parseGrade(text);
          return value == null || value < 0 || value > 100
              ? 'Informe de 0 a 100.'
              : null;
        }),
        AppField('Dias letivos',
            controller: _days,
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly]),
      ],
      AppField('Critério de aprovação (opcional)',
          controller: _criterion, capitalization: TextCapitalization.sentences),
      AppField('Observações (opcional)',
          controller: _notes,
          lines: 3,
          capitalization: TextCapitalization.sentences),
    ]);
  }

  Widget _gradeCard(_GradeRow row, AppColors c) {
    final average = Grade.averageOf(row.termValues);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: row.custom
                ? Padding(
                    padding: const EdgeInsets.only(top: 8, right: 4),
                    child: AppField('Disciplina',
                        controller: row.name,
                        required: true,
                        validator: requiredText,
                        capitalization: TextCapitalization.words),
                  )
                : Text(row.name.text,
                    style: appText(15.5, c.text, weight: FontWeight.w600)),
          ),
          AppIconButton(PhosphorIcons.trash,
              label: 'Tirar ${row.name.text}',
              onPressed: () => _touch(() => _grades.remove(row))),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _bimonthly
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: AppField('${i + 1}º bim.',
                          controller: row.terms[i],
                          keyboard: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setState(() {}),
                          validator: optionalGrade),
                    ),
                  ],
                ])
              : AppField('Nota final ou conceito',
                  controller: row.finalGrade,
                  validator: (text) =>
                      parseGrade(text) == null ? null : optionalGrade(text)),
        ),
        if (_bimonthly)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
                average == null
                    ? 'A média sai com os quatro bimestres.'
                    : 'Média ${formatGrade(average)}',
                style: appText(13.5, c.textSoft)),
          ),
      ]),
    );
  }
}

/// Uma disciplina em edição. Só muda no registro o que a pessoa mudou aqui.
class _GradeRow {
  final Grade grade;
  final bool custom;
  final TextEditingController name;
  final TextEditingController finalGrade;
  final List<TextEditingController> terms;
  final List<String> _startTerms;

  _GradeRow(this.grade)
      : custom = (grade.subjectId ?? '').isEmpty,
        name = TextEditingController(text: grade.historicalName),
        finalGrade = TextEditingController(text: grade.gradeValue),
        terms = [
          for (var i = 0; i < 4; i++)
            TextEditingController(text: _term(grade, i)),
        ],
        _startTerms = [for (var i = 0; i < 4; i++) _term(grade, i)];

  static String _term(Grade grade, int index) =>
      formatGrade(index < grade.bimonthlyGrades.length
          ? grade.bimonthlyGrades[index]
          : null);

  List<double?> get termValues =>
      [for (final field in terms) parseGrade(field.text)];

  void fill(List<double?> values) {
    for (var i = 0; i < 4; i++) {
      if (values[i] != null) terms[i].text = formatGrade(values[i]);
    }
  }

  Grade result(bool bimonthly) {
    final title = name.text.trim();
    var result = custom && title != grade.historicalName
        ? grade.copyWith(subjectName: title, historicalName: title)
        : grade;
    if (bimonthly) {
      for (var i = 0; i < 4; i++) {
        if (terms[i].text.trim() != _startTerms[i]) {
          result = result.withBimonthlyGrade(i, terms[i].text);
        }
      }
    } else if (finalGrade.text.trim() != grade.gradeValue.trim()) {
      result = result.withFinalGrade(finalGrade.text.trim());
    }
    return result;
  }

  void dispose() {
    name.dispose();
    finalGrade.dispose();
    for (final field in terms) {
      field.dispose();
    }
  }
}
