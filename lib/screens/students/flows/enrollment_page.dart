import 'package:academyhub_mobile/model/class_model.dart';
import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/class_service.dart';
import 'package:academyhub_mobile/services/enrollment_service.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Matricular numa turma, ou trocar de turma quando [current] é informada.
/// Devolve a mensagem de sucesso.
class EnrollmentPage extends StatefulWidget {
  final Student student;
  final Enrollment? current;
  const EnrollmentPage({super.key, required this.student, this.current});

  @override
  State<EnrollmentPage> createState() => _EnrollmentPageState();
}

class _EnrollmentPageState extends State<EnrollmentPage> {
  final _form = GlobalKey<FormState>();
  final _fee = TextEditingController();
  late int _year = widget.current?.classInfo.schoolYear ?? DateTime.now().year;
  List<ClassModel>? _classes;
  Object? _error;
  String? _classId;
  bool _saving = false;

  bool get _changing => widget.current != null;
  ClassModel? get _chosen =>
      _classes?.where((item) => item.id == _classId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final year = _year;
    setState(() {
      _classes = null;
      _error = null;
      _classId = null;
    });
    try {
      final classes = await ClassService().getAllClasses(
          context.read<AuthProvider>().token,
          filter: {'schoolYear': '$year', 'status': 'Ativa'});
      if (!mounted || year != _year) return;
      setState(() => _classes = classes
          .where((item) => item.id != widget.current?.classInfo.id)
          .toList()
        ..sort((a, b) => foldText(a.name).compareTo(foldText(b.name))));
    } catch (error) {
      if (mounted && year == _year) setState(() => _error = error);
    }
  }

  bool _full(ClassModel item) =>
      (item.capacity ?? 0) > 0 && item.studentCount >= item.capacity!;

  String _seats(ClassModel item) {
    final capacity = item.capacity ?? 0;
    if (capacity <= 0) return item.shift;
    final free = capacity - item.studentCount;
    return [
      item.shift,
      free <= 0
          ? 'Lotada'
          : free == 1
              ? '1 vaga livre'
              : '$free vagas livres',
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  Future<void> _save() async {
    final chosen = _chosen;
    if (chosen == null) {
      showAppMessage(context, 'Escolha uma turma.', error: true);
      return;
    }
    if (!_changing && !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final token = context.read<AuthProvider>().token!;
    final service = EnrollmentService();
    try {
      if (_changing) {
        await service.updateEnrollment(
            widget.current!.id, {'classId': chosen.id}, token);
      } else {
        await service.createEnrollment(
            studentId: widget.student.id,
            classId: chosen.id,
            agreedFee: parseAmount(_fee.text)!,
            token: token);
      }
      if (!mounted) return;
      Navigator.of(context).pop(_changing
          ? 'Turma trocada para ${chosen.name}.'
          : 'Matrícula feita em ${chosen.name}.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().year;
    final classes = _classes;
    return PopScope(
      canPop: !_saving,
      child: AppPage(
        title: _changing ? 'Trocar de turma' : 'Matricular',
        subtitle: widget.student.fullName,
        body: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_changing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: AppNotice('Hoje no ${widget.current!.classInfo.name}',
                      tone: AppTone.neutral,
                      text: 'A mensalidade combinada e as cobranças já '
                          'criadas não mudam com a troca.'),
                )
              else
                AppLabeled(
                  'Ano letivo',
                  child: AppChoice<int>(
                    options: [
                      for (var year = now - 1; year <= now + 2; year++)
                        (year, '$year'),
                    ],
                    value: _year,
                    onChanged: (year) {
                      _year = year;
                      _load();
                    },
                  ),
                ),
              AppLabeled(
                _changing ? 'Nova turma' : 'Turma',
                child: _error != null
                    ? AppNotice('Não foi possível carregar as turmas',
                        tone: AppTone.red,
                        text: 'Confira a internet e tente de novo.',
                        action: AppButton('Tentar de novo',
                            compact: true,
                            kind: AppButtonKind.outlined,
                            onPressed: _load))
                    : classes == null
                        ? const AppSkeletonList(height: 58)
                        : classes.isEmpty
                            ? AppNotice(
                                _changing
                                    ? 'Não há outra turma ativa em $_year'
                                    : 'Nenhuma turma ativa em $_year',
                                tone: AppTone.neutral,
                                text: 'As turmas são criadas no AcademyHub '
                                    'do computador.')
                            : AppRows([
                                for (final item in classes)
                                  AppRadioRow(
                                    title: item.name,
                                    subtitle: _seats(item),
                                    selected: item.id == _classId,
                                    onTap: _full(item)
                                        ? null
                                        : () => setState(() {
                                              _classId = item.id;
                                              _fee.text = item.monthlyFee > 0
                                                  ? formatAmount(
                                                      item.monthlyFee)
                                                  : '';
                                            }),
                                  ),
                              ]),
              ),
              if (!_changing && _chosen != null)
                AppField('Mensalidade combinada',
                    controller: _fee,
                    prefix: 'R\$ ',
                    required: true,
                    keyboard:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (text) => parseAmount(text) == null
                        ? 'Informe um valor, como 560,00.'
                        : null),
            ],
          ),
        ),
        bottom: AppButton(_changing ? 'Trocar de turma' : 'Matricular',
            expand: true,
            loading: _saving,
            onPressed: _chosen == null ? null : _save),
      ),
    );
  }
}
