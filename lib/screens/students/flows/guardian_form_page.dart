import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/flows/person_fields.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/guardian_registration.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Vincular um responsável ou, com [link], editar um já vinculado.
///
/// Com [forNote], CPF e CEP passam a ser obrigatórios: a pessoa chegou aqui
/// porque a nota não sai sem eles.
Future<bool> openGuardianForm(BuildContext context, StudentFile file,
    {TutorInStudent? link, bool forNote = false}) async {
  final saved = await openAppPage<bool>(
      context, GuardianFormPage(file: file, link: link, forNote: forNote));
  if (saved != true) return false;
  file.loadPortal();
  if (context.mounted) {
    showAppMessage(context,
        link == null ? 'Responsável vinculado.' : 'Responsável atualizado.');
  }
  return true;
}

class GuardianFormPage extends StatefulWidget {
  final StudentFile file;
  final TutorInStudent? link;
  final bool forNote;
  const GuardianFormPage(
      {super.key, required this.file, this.link, this.forNote = false});

  @override
  State<GuardianFormPage> createState() => _GuardianFormPageState();
}

class _GuardianFormPageState extends State<GuardianFormPage> {
  final _form = GlobalKey<FormState>();
  final _cpfForm = GlobalKey<FormState>();
  final _cpf = TextEditingController();
  final _name = TextEditingController();
  final _birth = TextEditingController();
  final _nationality = TextEditingController(text: 'Brasileira');
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _rg = TextEditingController();
  final _profession = TextEditingController();
  late final AddressEditor _address;
  String? _gender;
  String? _relationship;
  bool _tried = false;
  bool _busy = false;

  /// Vincular começa pelo CPF, para não cadastrar a mesma pessoa duas vezes.
  late bool _asking = widget.link == null;
  Tutor? _existing;

  bool get _editing => widget.link != null;

  /// O CEP do aluno resolve quando o responsável mora com ele e está sem CEP.
  bool get _canCopyAddress =>
      isFullCep(widget.file.student.address.zipCode) &&
      !isFullCep(_address.cep.text);

  @override
  void initState() {
    super.initState();
    final tutor = widget.link?.tutorInfo;
    _address = AddressEditor(
        tutor?.address ?? (_editing ? null : widget.file.student.address));
    if (tutor != null) {
      _fill(tutor);
      final relationship = widget.link!.relationship;
      _relationship =
          guardianRelationships.contains(relationship) ? relationship : null;
    }
  }

  void _fill(Tutor tutor) {
    _cpf.text = formatCpf(tutor.cpf);
    _name.text = tutor.fullName;
    final birth = tutor.birthDateOrNull;
    _birth.text = birth == null ? '' : formatDay(birth);
    _nationality.text = tutor.nationality;
    _phone.text = formatPhone(tutor.phoneNumber);
    _email.text = tutor.email ?? '';
    _rg.text = tutor.rg ?? '';
    _profession.text = tutor.profession ?? '';
    _gender = genderOptions.any((option) => option.value == tutor.gender)
        ? tutor.gender
        : null;
  }

  @override
  void dispose() {
    for (final field in [
      _cpf, _name, _birth, _nationality, _phone, _email, _rg, _profession, //
    ]) {
      field.dispose();
    }
    _address.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (!validateForm(_cpfForm)) return;
    if (_cpf.text.trim().isEmpty) {
      setState(() => _asking = false);
      return;
    }
    setState(() => _busy = true);
    final editor = StudentEditor(widget.file.token);
    try {
      final found = await editor.searchTutor(_cpf.text);
      if (!mounted) return;
      if (found != null &&
          widget.file.student.tutors
              .any((link) => link.tutorInfo.id == found.id)) {
        setState(() => _busy = false);
        showAppMessage(
            context, '${found.fullName} já está vinculado a este aluno.',
            error: true);
        return;
      }
      setState(() {
        _busy = false;
        _asking = false;
        _existing = found;
        if (found != null) {
          _fill(found);
          _address.fill(found.address);
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppError(context, error);
    }
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (!validateForm(_form) || _gender == null || _relationship == null) {
      showAppMessage(context, 'Confira os campos marcados.', error: true);
      return;
    }
    setState(() => _busy = true);
    final fields = {
      'fullName': _name.text.trim(),
      'birthDate': apiDay(parseDay(_birth.text)!),
      'gender': _gender,
      'nationality': _nationality.text.trim(),
      'phoneNumber': _phone.text.trim(),
      'email': _email.text.trim(),
      'cpf': _cpf.text.trim(),
      'rg': _rg.text.trim(),
      'profession': _profession.text.trim(),
    };
    final editor = StudentEditor(widget.file.token);
    try {
      final student = _editing
          ? await editor.saveTutor(
              widget.file.studentId, widget.link!.tutorInfo.id,
              fields: fields,
              address: _address.values,
              relationship: _relationship!)
          : await editor.linkTutor(widget.file.studentId,
              existing: _existing,
              fields: fields,
              address: _address.values,
              relationship: _relationship!);
      widget.file.directory.putStudent(student);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AppPage(
          title: _editing ? 'Editar responsável' : 'Vincular responsável',
          subtitle: widget.file.student.fullName,
          body: _asking ? _askCpf() : _fields(),
          bottom: _asking
              ? AppButton('Continuar',
                  expand: true, loading: _busy, onPressed: _search)
              : AppButton(_editing ? 'Salvar' : 'Vincular',
                  expand: true, loading: _busy, onPressed: _save),
        ),
      );

  Widget _askCpf() => Form(
        key: _cpfForm,
        child: AppField('CPF do responsável',
            controller: _cpf,
            hint: '000.000.000-00',
            help: 'Se a pessoa já estiver cadastrada na escola, os dados '
                'dela são usados. Sem CPF, deixe em branco e continue.',
            keyboard: TextInputType.number,
            formatters: [DigitMask.cpf],
            validator: optionalCpf),
      );

  Widget _fields() {
    final c = AppColors.of(context);
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child:
              Text(text, style: appText(17, c.text, weight: FontWeight.w700)),
        );
    final missing =
        _editing ? missingForNoteLabel(widget.link!.tutorInfo) : null;
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (missing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AppNotice(missing,
                text: 'Sem isso, a nota fiscal não sai no nome desta pessoa.'),
          ),
        if (_existing != null)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: AppNotice('Já cadastrado na escola',
                tone: AppTone.green,
                text: 'Confira os dados e diga o parentesco. O que você '
                    'mudar aqui vale para todos os alunos desta pessoa.'),
          ),
        AppLabeled(
          'Parentesco *',
          error: _tried && _relationship == null ? 'Escolha uma opção.' : null,
          child: AppChoice<String>(
            options: [for (final item in guardianRelationships) (item, item)],
            value: _relationship,
            onChanged: (value) => setState(() => _relationship = value),
          ),
        ),
        AppField('Nome completo',
            controller: _name,
            required: true,
            capitalization: TextCapitalization.words,
            validator: requiredText),
        AppField('CPF',
            controller: _cpf,
            required: widget.forNote,
            hint: '000.000.000-00',
            help: 'Necessário para cobrar e emitir nota no nome desta pessoa.',
            keyboard: TextInputType.number,
            formatters: [DigitMask.cpf],
            validator: optionalCpf),
        AppField('Telefone',
            controller: _phone,
            hint: '(00) 00000-0000',
            keyboard: TextInputType.phone,
            formatters: [DigitMask.phone],
            validator: optionalPhone),
        AppField('E-mail',
            controller: _email,
            keyboard: TextInputType.emailAddress,
            validator: optionalEmail),
        PairedFields(
          AppField('Nascimento',
              controller: _birth,
              required: true,
              hint: 'dd/mm/aaaa',
              keyboard: TextInputType.number,
              formatters: [DigitMask.day],
              validator: birthDay),
          AppSelect<String>('Gênero *',
              hint: 'Escolher',
              value: _gender,
              options: genderOptions,
              error: _tried && _gender == null ? 'Escolha uma opção.' : null,
              onChanged: (value) => setState(() => _gender = value)),
        ),
        PairedFields(
          AppField('Nacionalidade',
              controller: _nationality,
              required: true,
              capitalization: TextCapitalization.words,
              validator: requiredText),
          AppField('RG', controller: _rg),
        ),
        AppField('Profissão',
            controller: _profession,
            capitalization: TextCapitalization.sentences),
        heading('Endereço'),
        if (_canCopyAddress)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppButton('Usar o endereço do aluno',
                  icon: PhosphorIcons.copy,
                  compact: true,
                  kind: AppButtonKind.outlined,
                  onPressed: () => setState(
                      () => _address.fill(widget.file.student.address))),
            ),
          ),
        AddressFields(_address,
            cepRequired: widget.forNote,
            cepHelp: 'Necessário para emitir nota no nome desta pessoa.'),
      ]),
    );
  }
}
