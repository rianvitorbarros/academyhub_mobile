import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Painel de filtros. Devolve os filtros escolhidos, ou nulo se fechou sem
/// aplicar.
Future<StudentFilters?> showStudentFilters(
  BuildContext context, {
  required StudentFilters filters,
  required List<(String, String)> classes,
  required int Function(StudentFilters filters) count,
}) {
  final draft = ValueNotifier(filters);
  return showAppSheet<StudentFilters>(
    context,
    title: 'Filtros',
    builder: (_) => _FilterFields(draft: draft, classes: classes),
    footer: (context) => ValueListenableBuilder(
      valueListenable: draft,
      builder: (context, value, _) {
        final total = count(value);
        return Row(children: [
          AppButton('Limpar',
              kind: AppButtonKind.outlined,
              onPressed: () => draft.value = const StudentFilters()),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(
                total == 0
                    ? 'Nenhum aluno'
                    : total == 1
                        ? 'Ver 1 aluno'
                        : 'Ver $total alunos',
                expand: true,
                onPressed: () => Navigator.of(context).pop(value)),
          ),
        ]);
      },
    ),
  );
}

class _FilterFields extends StatefulWidget {
  final ValueNotifier<StudentFilters> draft;
  final List<(String, String)> classes;
  const _FilterFields({required this.draft, required this.classes});

  @override
  State<_FilterFields> createState() => _FilterFieldsState();
}

class _FilterFieldsState extends State<_FilterFields> {
  late final _min =
      TextEditingController(text: widget.draft.value.minAge?.toString() ?? '');
  late final _max =
      TextEditingController(text: widget.draft.value.maxAge?.toString() ?? '');

  @override
  void initState() {
    super.initState();
    widget.draft.addListener(_changed);
  }

  void _changed() {
    // "Limpar" também esvazia os campos de idade.
    final value = widget.draft.value;
    if (value.minAge == null && _min.text.isNotEmpty) _min.clear();
    if (value.maxAge == null && _max.text.isNotEmpty) _max.clear();
    setState(() {});
  }

  @override
  void dispose() {
    widget.draft.removeListener(_changed);
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  Widget _group(String title, Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: appText(14, AppColors.of(context).text,
                  weight: FontWeight.w600)),
          const SizedBox(height: 8),
          child,
        ]),
      );

  Widget _age(TextEditingController controller, String label,
          void Function(int? value) apply) =>
      SizedBox(
        width: 74,
        child: Semantics(
          label: label,
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            style: appText(15.5, AppColors.of(context).text),
            decoration: appInput(context),
            onChanged: (text) => apply(int.tryParse(text)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final value = draft.value;
    final soft = appText(14.5, AppColors.of(context).textSoft);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _group(
        'Matrícula',
        AppChoice<bool?>(
          options: const [
            (null, 'Todos'),
            (true, 'Matriculados'),
            (false, 'Sem matrícula'),
          ],
          value: value.enrolled,
          onChanged: (picked) =>
              draft.value = value.copyWith(enrolled: () => picked),
        ),
      ),
      if (widget.classes.isNotEmpty)
        _group(
          'Turma',
          AppChoice<String?>(
            options: [(null, 'Todas'), ...widget.classes],
            value: value.classId,
            onChanged: (picked) =>
                draft.value = value.copyWith(classId: () => picked),
          ),
        ),
      _group(
        'Saúde',
        AppChoice<bool?>(
          options: const [
            (null, 'Todos'),
            (true, 'Com alerta'),
            (false, 'Sem alerta'),
          ],
          value: value.healthAlert,
          onChanged: (picked) =>
              draft.value = value.copyWith(healthAlert: () => picked),
        ),
      ),
      _group(
        'Idade',
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Text('De', style: soft),
            _age(_min, 'Idade mínima',
                (age) => draft.value = draft.value.copyWith(minAge: () => age)),
            Text('até', style: soft),
            _age(_max, 'Idade máxima',
                (age) => draft.value = draft.value.copyWith(maxAge: () => age)),
            Text('anos', style: soft),
          ],
        ),
      ),
      _group(
        'Ordenar por',
        AppChoice<StudentOrder>(
          options: [
            for (final order in StudentOrder.values) (order, order.label),
          ],
          value: value.order,
          onChanged: (picked) => draft.value = value.copyWith(order: picked),
        ),
      ),
    ]);
  }
}
