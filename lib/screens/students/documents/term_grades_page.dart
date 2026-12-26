import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/school_transcript_model.dart';
import 'package:academyhub_mobile/screens/students/documents/record_form_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/report_card_service.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Notas dos boletins do aluno, um bimestre por vez.
class TermGradesPage extends StatefulWidget {
  final StudentFile file;
  const TermGradesPage({super.key, required this.file});

  @override
  State<TermGradesPage> createState() => _TermGradesPageState();
}

class _TermGradesPageState extends State<TermGradesPage> {
  final _service = ReportCardService(baseUrl: ApiConfig.baseUrl);
  late final int _current =
      widget.file.enrollment?.academicYear ?? DateTime.now().year;
  late int _year = _current;
  SchoolTranscriptModel? _transcript;
  Object? _error;
  String? _termId;
  bool _saving = false;
  final Map<String, _ScoreEdit> _edits = {};

  Set<int> get _years => {
        _current,
        for (final record in widget.file.student.academicHistory)
          if (record.usesCurrentSchool) record.schoolYear,
        for (var back = 1; back < 4; back++) _current - back,
      };

  List<SchoolTranscriptTerm> get _terms =>
      (_transcript?.orderedTerms ?? const <SchoolTranscriptTerm>[])
          .where((term) => term.id.isNotEmpty)
          .take(4)
          .toList();

  bool get _dirty => _edits.values.any((edit) => edit.dirty);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _clear() {
    for (final edit in _edits.values) {
      edit.dispose();
    }
    _edits.clear();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _transcript = null;
    });
    final year = _year;
    try {
      final found = await _service.getStudentHistory(
          token: widget.file.token,
          studentId: widget.file.studentId,
          schoolYear: year);
      if (!mounted || year != _year) return;
      setState(() {
        _clear();
        _transcript = found;
        if (!_terms.any((term) => term.id == _termId)) {
          _termId = _terms.firstOrNull?.id;
        }
      });
    } catch (error) {
      if (mounted && year == _year) setState(() => _error = error);
    }
  }

  _ScoreEdit _editOf(
      SchoolTranscriptSubject subject, SchoolTranscriptTerm term) {
    return _edits['${subject.subjectId}|${term.id}'] ??= _ScoreEdit(
        subject,
        term,
        subject.contextsByTerm[term.id] ??
            const SchoolTranscriptScoreContext());
  }

  Future<void> _save() async {
    final changed = _edits.values.where((edit) => edit.dirty).toList();
    for (final edit in changed) {
      final problem = edit.problem;
      if (problem != null) {
        setState(() => _termId = edit.term.id);
        showAppMessage(context,
            '${edit.subject.subjectName}, ${edit.term.label}: $problem',
            error: true);
        return;
      }
    }
    setState(() => _saving = true);
    var saved = 0;
    try {
      for (final edit in changed) {
        try {
          await _saveOne(edit);
          saved++;
        } catch (error) {
          throw ApiFailure([
            if (saved > 0) '$saved já salvas.',
            '${edit.subject.subjectName}, ${edit.term.label}: '
                '${friendlyError(error)}',
          ].join(' '));
        }
      }
      if (mounted) showAppMessage(context, 'Notas salvas.');
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    // O que falhou continua na tela para tentar de novo.
    if (saved == changed.length) await _load();
  }

  Future<void> _saveOne(_ScoreEdit edit) async {
    var target = edit.target;
    if (target.reportCardId.isEmpty) {
      if (edit.empty) return;
      target = await _service.ensureStudentTermSubject(
          token: widget.file.token,
          studentId: widget.file.studentId,
          termId: edit.term.id,
          schoolYear: _transcript!.schoolYear,
          subjectId: edit.subject.subjectId);
    }
    await _service.saveStudentTermScore(
        token: widget.file.token,
        studentId: widget.file.studentId,
        schoolYear: _transcript!.schoolYear,
        termId: edit.term.id,
        subjectId: edit.subject.subjectId,
        target: target,
        testScore: edit.test,
        activityScore: edit.activity,
        participationScore: edit.participation);
    edit.saved(target);
  }

  Future<bool> _mayDiscard() async =>
      !_dirty ||
      await confirmAction(context,
          title: 'Sair sem salvar?',
          message: 'As notas que você mudou e não salvou serão perdidas.',
          confirm: 'Sair sem salvar',
          cancel: 'Continuar editando',
          destructive: true);

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_dirty && !_saving,
        onPopInvokedWithResult: (popped, _) async {
          if (popped || _saving) return;
          if (await _mayDiscard() && context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: AppPage(
          title: 'Notas por bimestre',
          subtitle: widget.file.student.fullName,
          body: _body(context),
          bottom: _transcript == null || _transcript!.subjects.isEmpty
              ? null
              : AppButton('Salvar notas',
                  expand: true,
                  loading: _saving,
                  onPressed: _dirty ? _save : null),
        ),
      );

  Widget _body(BuildContext context) {
    final transcript = _transcript;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppSelect<int>('Ano letivo', value: _year, options: [
        for (final year in _years.toList()..sort((a, b) => b - a))
          AppOption(year, '$year'),
      ], onChanged: (year) async {
        if (year == _year || !await _mayDiscard() || !mounted) return;
        _year = year;
        _load();
      }),
      if (_error != null)
        SizedBox(
            height: 320, child: AppStateView.error(_error!, onRetry: _load))
      else if (transcript == null)
        const AppSkeletonList()
      else if (transcript.subjects.isEmpty || _terms.isEmpty)
        AppNotice('Nenhum boletim em $_year',
            tone: AppTone.neutral,
            text: 'Gere os boletins da turma no computador para poder lançar '
                'as notas aqui.')
      else ...[
        AppChoice<String>(
          options: [for (final term in _terms) (term.id, term.label)],
          value: _termId,
          onChanged: (id) => setState(() => _termId = id),
        ),
        const SizedBox(height: 10),
        Text('A nota do bimestre é a soma das três partes, até 10.',
            style: appText(13.5, AppColors.of(context).textSoft)),
        const SizedBox(height: 14),
        for (final subject in transcript.subjects)
          _subject(context, subject,
              _terms.firstWhere((term) => term.id == _termId)),
      ],
    ]);
  }

  Widget _subject(BuildContext context, SchoolTranscriptSubject subject,
      SchoolTranscriptTerm term) {
    final c = AppColors.of(context);
    if (subject.subjectId.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          child: Row(children: [
            Expanded(
                child: Text(subject.subjectName,
                    style: appText(15.5, c.text, weight: FontWeight.w600))),
            Text(formatGrade(subject.scoresByTerm[term.id]),
                style: appText(15.5, c.text)),
          ]),
        ),
      );
    }
    final edit = _editOf(subject, term);
    final total = edit.total;
    return Padding(
      key: ValueKey('${subject.subjectId}|${term.id}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(subject.subjectName,
                    style: appText(15.5, c.text, weight: FontWeight.w600))),
            const SizedBox(width: 8),
            Text(total == null ? 'Sem nota' : formatGrade(total),
                style: appText(
                    15.5,
                    (total ?? 0) > 10
                        ? c.red
                        : total == null
                            ? c.textSoft
                            : c.green,
                    weight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (index, (label, field)) in [
              ('Prova', edit.testField),
              ('Atividade', edit.activityField),
              ('Particip.', edit.participationField),
            ].indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: AppField(label,
                    controller: field,
                    enabled: !_saving,
                    keyboard:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {})),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// Nota de uma disciplina num bimestre, em edição.
class _ScoreEdit {
  final SchoolTranscriptSubject subject;
  final SchoolTranscriptTerm term;
  SchoolTranscriptScoreContext target;
  final TextEditingController testField;
  final TextEditingController activityField;
  final TextEditingController participationField;
  List<double?> _start;

  _ScoreEdit(this.subject, this.term, this.target)
      : testField = TextEditingController(text: _show(target.testScore)),
        activityField =
            TextEditingController(text: _show(target.activityScore)),
        participationField =
            TextEditingController(text: _show(target.participationScore)),
        _start = [
          target.testScore,
          target.activityScore,
          target.participationScore,
        ];

  /// "7,25" fica com as duas casas; "8.0" vira "8".
  static String _show(double? value) => value == null
      ? ''
      : value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'\.?0+$'), '')
          .replaceAll('.', ',');

  double? get test => parseGrade(testField.text);
  double? get activity => parseGrade(activityField.text);
  double? get participation => parseGrade(participationField.text);
  List<double?> get _values => [test, activity, participation];
  List<TextEditingController> get _fields =>
      [testField, activityField, participationField];

  bool get empty => _fields.every((field) => field.text.trim().isEmpty);

  bool get dirty {
    if (_fields.any((field) =>
        field.text.trim().isNotEmpty && parseGrade(field.text) == null)) {
      return true;
    }
    for (var i = 0; i < 3; i++) {
      final a = _values[i], b = _start[i];
      if ((a == null) != (b == null)) return true;
      if (a != null && (a - b!).abs() > .005) return true;
    }
    return false;
  }

  double? get total => _values.every((value) => value == null)
      ? dirty
          ? null
          : target.score ?? subject.scoresByTerm[term.id]
      : _values.fold<double>(0, (sum, value) => sum + (value ?? 0));

  String? get problem {
    if (_fields.any((field) =>
        field.text.trim().isNotEmpty && optionalGrade(field.text) != null)) {
      return 'cada parte vai de 0 a 10.';
    }
    return (total ?? 0) > 10.001 ? 'a soma passou de 10.' : null;
  }

  void saved(SchoolTranscriptScoreContext context) {
    target = context;
    _start = _values;
  }

  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
  }
}
