import 'package:academyhub_mobile/model/address_model.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/flows/guardian_form_page.dart';
import 'package:academyhub_mobile/screens/students/flows/person_fields.dart';
import 'package:academyhub_mobile/screens/students/flows/portal_access.dart';
import 'package:academyhub_mobile/screens/students/flows/quick_fix_sheet.dart';
import 'package:academyhub_mobile/screens/students/flows/student_form_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/tabs/tab_view.dart';
import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/guardian_registration.dart';
import 'package:academyhub_mobile/util/student_directory_rules.dart';
import 'package:academyhub_mobile/util/student_health.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Dados: saúde primeiro, depois básicos, responsáveis, endereço e autorizados
/// a buscar.
class DataTab extends StatelessWidget {
  final StudentFile file;
  const DataTab({super.key, required this.file});

  Future<void> _refresh(BuildContext context) async {
    try {
      await file.refreshStudent();
    } catch (error) {
      if (context.mounted) showAppError(context, error);
    }
  }

  Future<void> _savePickups(BuildContext context, List<AuthorizedPickup> people,
      String message) async {
    try {
      await StudentEditor(file.token)
          .save(file.studentId, authorizedPickups: people);
      await file.refreshStudent();
      if (context.mounted) showAppMessage(context, message);
    } catch (error) {
      if (context.mounted) showAppError(context, error);
    }
  }

  Future<void> _editPickup(BuildContext context, [int? index]) async {
    final people = file.student.authorizedPickups;
    final person = await openAppPage<AuthorizedPickup>(
        context,
        _PickupPage(
            student: file.student,
            person: index == null ? null : people[index]));
    if (person == null || !context.mounted) return;
    await _savePickups(
        context,
        [
          for (final (i, item) in people.indexed) i == index ? person : item,
          if (index == null) person,
        ],
        index == null ? 'Pessoa autorizada incluída.' : 'Dados atualizados.');
  }

  Future<void> _removePickup(BuildContext context, int index) async {
    final people = file.student.authorizedPickups;
    final confirmed = await confirmAction(context,
        title: 'Tirar da lista?',
        message: '${people[index].fullName} deixa de estar na lista de '
            'pessoas que podem buscar o aluno.',
        confirm: 'Tirar da lista',
        destructive: true);
    if (!confirmed || !context.mounted) return;
    await _savePickups(
        context,
        [
          for (final (i, item) in people.indexed)
            if (i != index) item,
        ],
        'Pessoa retirada da lista.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: file,
        builder: (context, _) {
          final student = file.student;
          return TabScroll(onRefresh: () => _refresh(context), children: [
            _health(context, student),
            const SizedBox(height: 14),
            _basic(context, student),
            const SizedBox(height: 14),
            _guardians(context, student),
            const SizedBox(height: 14),
            _contact(context, student),
            const SizedBox(height: 14),
            _pickups(context, student),
          ]);
        },
      );

  Widget _health(BuildContext context, Student student) {
    final c = AppColors.of(context);
    final items = healthItems(student.healthInfo);
    final alerts = items.where((item) => item.alert).length;
    return _Section(
      'Saúde e cuidados',
      pill: AppPill(
          alerts == 0
              ? 'Sem alertas'
              : alerts == 1
                  ? '1 alerta'
                  : '$alerts alertas',
          tone: alerts == 0
              ? AppTone.green
              : items.any((item) => item.severe)
                  ? AppTone.red
                  : AppTone.amber),
      action: 'Editar',
      onAction: () => openStudentForm(context, file, StudentFormSection.health),
      children: [
        if (items.isEmpty)
          Text('Nenhuma restrição registrada.',
              style: appText(14.5, c.textSoft)),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(item.alert ? PhosphorIcons.warning : PhosphorIcons.info,
                    size: 20,
                    color: item.severe
                        ? c.red
                        : item.alert
                            ? c.amber
                            : c.textSoft),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title,
                          style: appText(15, item.severe ? c.red : c.text,
                              weight: FontWeight.w600)),
                      Text(item.details, style: appText(14.5, c.textMid)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _basic(BuildContext context, Student student) {
    final birth = student.birthDateOrNull;
    return _Section(
      'Informações básicas',
      action: 'Editar',
      onAction: () => openStudentForm(context, file, StudentFormSection.basic),
      children: [
        _Facts([
          _Fact('Nascimento', birth == null ? null : formatDay(birth)),
          _Fact('Gênero', student.gender),
          _Fact('Nacionalidade', student.nationality),
          _Fact('Raça/Cor', student.race),
          _Fact('CPF', maskCpf(student.cpf),
              copy: formatCpf(student.cpf), copied: 'CPF copiado.'),
          _Fact('RG', _maskEnd(student.rg),
              copy: student.rg, copied: 'RG copiado.'),
          _Fact('Naturalidade', student.birthPlace),
          _Fact('Matrícula', student.enrollmentNumber),
          _Fact('Mãe', student.motherName,
              wide: (student.motherName ?? '').length > 24),
          _Fact('Pai', student.fatherName,
              wide: (student.fatherName ?? '').length > 24),
        ]),
      ],
    );
  }

  Widget _guardians(BuildContext context, Student student) {
    final c = AppColors.of(context);
    return _Section(
      'Responsáveis',
      action: 'Vincular',
      onAction: () => openGuardianForm(context, file),
      children: [
        if (student.tutors.isEmpty)
          Text('Nenhum responsável vinculado.',
              style: appText(14.5, c.textSoft)),
        for (final (index, link) in student.tutors.indexed) ...[
          if (index > 0) Divider(height: 25, thickness: 1, color: c.divider),
          _guardian(context, student, link),
        ],
      ],
    );
  }

  Widget _guardian(BuildContext context, Student student, TutorInStudent link) {
    final c = AppColors.of(context);
    final tutor = link.tutorInfo;
    final birth = tutor.birthDateOrNull;
    final phone = formatPhone(tutor.phoneNumber);
    final pays = financialGuardian(student)?.tutorInfo.id == tutor.id;
    final missing = missingForNoteLabel(tutor);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text(tutor.fullName,
              style: appText(15.5, c.text, weight: FontWeight.w700)),
        ),
        AppIconButton(PhosphorIcons.pencil_simple,
            label: 'Editar ${tutor.fullName}',
            onPressed: () => openGuardianForm(context, file, link: link)),
      ]),
      Wrap(spacing: 6, runSpacing: 6, children: [
        AppPill(link.relationship, tone: AppTone.neutral),
        if (pays) const AppPill('Financeiro', tone: AppTone.green),
        if (missing != null) AppPill(missing, tone: AppTone.amber),
      ]),
      if (missing != null) ...[
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton('Completar cadastro',
              icon: PhosphorIcons.pencil_simple,
              compact: true,
              kind: AppButtonKind.outlined,
              onPressed: () => openQuickFix(context, file, link: link)),
        ),
      ],
      const SizedBox(height: 14),
      _Facts([
        _Fact('Telefone', phone,
            copy: phone, copied: 'Telefone copiado.', wide: true),
        _Fact('E-mail', tutor.email,
            copy: tutor.email, copied: 'E-mail copiado.', wide: true),
        _Fact('CPF', maskCpf(tutor.cpf),
            copy: formatCpf(tutor.cpf), copied: 'CPF copiado.'),
        _Fact('RG', _maskEnd(tutor.rg), copy: tutor.rg, copied: 'RG copiado.'),
        _Fact('Nascimento', birth == null ? null : formatDay(birth)),
        _Fact('Profissão', tutor.profession),
        ..._addressFacts(tutor.address),
      ]),
    ]);
  }

  static List<_Fact> _addressFacts(Address a) {
    final street = [a.street, a.number ?? '']
        .where((part) => part.trim().isNotEmpty)
        .join(', ');
    final lot = [
      if ((a.block ?? '').trim().isNotEmpty) 'Qd. ${a.block}',
      if ((a.lot ?? '').trim().isNotEmpty) 'Lt. ${a.lot}',
    ].join(' ');
    return [
      _Fact('Endereço',
          [street, lot].where((part) => part.isNotEmpty).join(' · '),
          wide: true),
      _Fact('Bairro', a.neighborhood),
      _Fact('Cidade/UF',
          [a.city, a.state].where((part) => part.trim().isNotEmpty).join('/')),
      _Fact('CEP', formatCep(a.zipCode)),
    ];
  }

  Widget _contact(BuildContext context, Student student) {
    final phone = formatPhone(student.phoneNumber);
    return _Section(
      'Endereço e contato',
      action: 'Editar',
      onAction: () =>
          openStudentForm(context, file, StudentFormSection.address),
      children: [
        _Facts([
          _Fact('Telefone', phone,
              copy: phone, copied: 'Telefone copiado.', wide: true),
          _Fact('E-mail', student.email,
              copy: student.email, copied: 'E-mail copiado.', wide: true),
          ..._addressFacts(student.address),
        ]),
      ],
    );
  }

  Widget _pickups(BuildContext context, Student student) {
    final c = AppColors.of(context);
    final people = student.authorizedPickups;
    return _Section(
      'Autorizados a buscar',
      action: 'Adicionar',
      onAction: () => _editPickup(context),
      children: [
        if (people.isEmpty)
          Text('Nenhuma pessoa cadastrada.', style: appText(14.5, c.textSoft)),
        for (final (index, person) in people.indexed)
          Row(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person.fullName,
                        style: appText(15, c.text, weight: FontWeight.w600)),
                    Text(
                        [person.relationship, formatPhone(person.phoneNumber)]
                            .where((part) => part.trim().isNotEmpty)
                            .join(' · '),
                        style: appText(14, c.textSoft)),
                  ],
                ),
              ),
            ),
            AppIconButton(PhosphorIcons.pencil_simple,
                label: 'Editar ${person.fullName}',
                onPressed: () => _editPickup(context, index)),
            AppIconButton(PhosphorIcons.trash,
                label: 'Tirar ${person.fullName} da lista',
                color: c.red,
                onPressed: () => _removePickup(context, index)),
          ]),
      ],
    );
  }
}

/// "•••••00": só os dois últimos caracteres.
String? _maskEnd(String? text) {
  final value = (text ?? '').trim();
  if (value.isEmpty) return null;
  return value.length <= 2
      ? value
      : '•••••${value.substring(value.length - 2)}';
}

class _Section extends StatelessWidget {
  final String title;
  final Widget? pill;
  final String action;
  final VoidCallback onAction;
  final List<Widget> children;
  const _Section(this.title,
      {this.pill,
      required this.action,
      required this.onAction,
      required this.children});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 14, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(title,
                      style: appText(17, c.text, weight: FontWeight.w700)),
                ),
                if (pill != null) pill!,
              ],
            ),
          ),
          AppButton(action,
              kind: AppButtonKind.text, compact: true, onPressed: onAction),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      ]),
    );
  }
}

class _Fact {
  final String label;
  final String? value;
  final String? copy;
  final String? copied;

  /// Ocupa a linha inteira, para textos que não cabem em meia coluna.
  final bool wide;
  const _Fact(this.label, this.value,
      {this.copy, this.copied, this.wide = false});
}

/// Rótulo em cima e valor embaixo, em duas colunas.
class _Facts extends StatelessWidget {
  final List<_Fact> facts;
  const _Facts(this.facts);

  @override
  Widget build(BuildContext context) {
    final single = largeText(context);
    return LayoutBuilder(builder: (context, box) {
      final width = single ? box.maxWidth : (box.maxWidth - 12) / 2;
      return Wrap(spacing: 12, runSpacing: 14, children: [
        for (final fact in facts)
          SizedBox(
              width: fact.wide ? box.maxWidth : width,
              child: _fact(context, fact)),
      ]);
    });
  }

  Widget _fact(BuildContext context, _Fact fact) {
    final c = AppColors.of(context);
    final empty = (fact.value ?? '').trim().isEmpty;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(fact.label, style: appText(13, c.textSoft)),
        const SizedBox(height: 2),
        Row(children: [
          Flexible(
            child: Text(empty ? 'Não informado' : fact.value!.trim(),
                style: appText(15, empty ? c.textSoft : c.text,
                    weight: empty ? FontWeight.w400 : FontWeight.w600)),
          ),
          if (!empty && fact.copy != null) ...[
            const SizedBox(width: 6),
            Icon(PhosphorIcons.copy, size: 16, color: c.textSoft),
          ],
        ]),
      ],
    );
    if (empty || fact.copy == null) return content;
    return Semantics(
      button: true,
      hint: 'Toque para copiar',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => copyText(context, fact.copy!, fact.copied!),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44), child: content),
      ),
    );
  }
}

class _PickupPage extends StatefulWidget {
  final Student student;
  final AuthorizedPickup? person;
  const _PickupPage({required this.student, this.person});

  @override
  State<_PickupPage> createState() => _PickupPageState();
}

class _PickupPageState extends State<_PickupPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.person?.fullName);
  late final _relationship =
      TextEditingController(text: widget.person?.relationship);
  late final _phone =
      TextEditingController(text: formatPhone(widget.person?.phoneNumber));

  @override
  void dispose() {
    _name.dispose();
    _relationship.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    if (!validateForm(_form)) return;
    Navigator.of(context).pop(AuthorizedPickup(
      fullName: _name.text.trim(),
      relationship: _relationship.text.trim(),
      phoneNumber: _phone.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.person == null ? 'Autorizar pessoa' : 'Editar autorizado',
        subtitle: 'Pode buscar ${widget.student.fullName}',
        body: Form(
          key: _form,
          child: Column(children: [
            AppField('Nome completo',
                controller: _name,
                required: true,
                capitalization: TextCapitalization.words,
                validator: requiredText),
            AppField('Parentesco ou relação',
                controller: _relationship,
                required: true,
                hint: 'Tia, vizinho, motorista da van…',
                capitalization: TextCapitalization.sentences,
                validator: requiredText),
            AppField('Telefone',
                controller: _phone,
                required: true,
                hint: '(00) 00000-0000',
                keyboard: TextInputType.phone,
                formatters: [DigitMask.phone],
                validator: (text) => text.trim().isEmpty
                    ? 'Informe um telefone.'
                    : optionalPhone(text)),
          ]),
        ),
        bottom: AppButton('Salvar', expand: true, onPressed: _save),
      );
}
