import 'package:academyhub_mobile/model/address_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/flows/guardian_form_page.dart';
import 'package:academyhub_mobile/screens/students/flows/person_fields.dart';
import 'package:academyhub_mobile/screens/students/flows/student_form_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/util/guardian_registration.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Painel para completar, sem sair da tela, o que a nota fiscal exige do
/// responsável; sem [link], do próprio aluno.
///
/// Mostra só o que falta. Com o cadastro completo, ou com [rejection] (a
/// prefeitura recusou os dados), mostra o CPF e o endereço inteiros.
/// Verdadeiro quando o cadastro foi salvo.
Future<bool> openQuickFix(BuildContext context, StudentFile file,
    {TutorInStudent? link, String? rejection}) async {
  final student = file.student;
  final tutor = link?.tutorInfo;
  final name = tutor?.fullName ?? student.fullName;
  final editor = StudentEditor(file.token);

  Future<void> send(
      Map<String, dynamic> fields, Map<String, dynamic> address) async {
    if (link == null) {
      await editor.save(file.studentId, fields: fields, address: address);
      await file.refreshStudent();
    } else {
      file.directory.putStudent(await editor.saveTutor(
          file.studentId, tutor!.id,
          fields: fields, address: address, relationship: link.relationship));
    }
  }

  // Fechar o painel não desfaz uma gravação que já saiu.
  Future<void>? running;
  final outcome = await showAppSheet<_Outcome>(
    context,
    title: rejection == null ? 'Completar cadastro' : 'Corrigir cadastro',
    subtitle: '$name · ${link?.relationship ?? 'Aluno'}',
    builder: (_) => _QuickFixForm(
      cpf: tutor == null ? student.cpf : tutor.cpf,
      address: tutor == null ? student.address : tutor.address,
      studentAddress: tutor == null ? null : student.address,
      rejection: rejection,
      onSave: (fields, address) async {
        final job = send(fields, address);
        running = job;
        try {
          await job;
        } catch (_) {
          running = null;
          rethrow;
        }
      },
    ),
  );
  if (!context.mounted) return false;
  if (outcome == _Outcome.full) {
    return link == null
        ? openStudentForm(context, file, StudentFormSection.address)
        : openGuardianForm(context, file, link: link, forNote: true);
  }
  if (outcome == null) {
    if (running == null) return false;
    try {
      await running;
    } catch (error) {
      if (context.mounted) showAppError(context, error);
      return false;
    }
  }
  if (context.mounted) {
    showAppMessage(
        context, 'Cadastro de ${name.trim().split(' ').first} atualizado.');
  }
  return true;
}

enum _Outcome { saved, full }

class _QuickFixForm extends StatefulWidget {
  final String? cpf;
  final Address address;

  /// De onde copiar o endereço; nulo quando o cadastro é o do aluno.
  final Address? studentAddress;
  final String? rejection;
  final Future<void> Function(
      Map<String, dynamic> fields, Map<String, dynamic> address) onSave;

  const _QuickFixForm(
      {required this.cpf,
      required this.address,
      required this.studentAddress,
      required this.rejection,
      required this.onSave});

  @override
  State<_QuickFixForm> createState() => _QuickFixFormState();
}

class _QuickFixFormState extends State<_QuickFixForm> {
  final _form = GlobalKey<FormState>();
  late final _cpf = TextEditingController(text: formatCpf(widget.cpf));
  late final _address = AddressEditor(widget.address);

  late final _missing = missingFiscalData(widget.cpf, widget.address);
  late final _everything = widget.rejection != null || _missing.isEmpty;
  late final _askCpf =
      _everything || _missing.any((item) => item.startsWith('CPF'));
  late final _askAddress =
      _everything || _missing.any((item) => !item.startsWith('CPF'));

  /// Com o resto do endereço preenchido, basta pedir o CEP.
  late bool _cepOnly = !_everything &&
      _missing.where((item) => !item.startsWith('CPF')).join() == 'CEP';
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _cpf.dispose();
    _address.dispose();
    super.dispose();
  }

  bool get _livesWithStudent {
    final other = widget.studentAddress;
    if (other == null) return false;
    String key(Address a) => [a.street, a.number ?? '', a.neighborhood, a.city]
        .map((part) => part.trim().toLowerCase())
        .join('|');
    return key(other) == key(widget.address);
  }

  void _copyFromStudent() => setState(() {
        final other = widget.studentAddress!;
        if (_cepOnly && _livesWithStudent) {
          _address.cep.text = formatCep(other.zipCode);
        } else {
          // Tudo o que vai mudar fica à vista antes de salvar.
          _address.fill(other);
          _cepOnly = false;
        }
      });

  Future<void> _save() async {
    if (!validateForm(_form)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(
          {if (_askCpf) 'cpf': _cpf.text.trim()},
          !_askAddress
              ? const {}
              : _cepOnly
                  ? {'cep': _address.cep.text.trim()}
                  : _address.values);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(context).pop(_Outcome.saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final a = widget.address;
    final other = widget.studentAddress;
    final canCopy = _askAddress &&
        other != null &&
        isFullCep(other.zipCode) &&
        !isFullCep(_address.cep.text);
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.rejection != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AppNotice('A nota foi recusada',
                tone: AppTone.red, text: widget.rejection),
          )
        else if (_missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
                '${missingLabel(_missing)}. Preencha para a nota '
                'fiscal sair no nome desta pessoa.',
                style: appText(15, c.textMid, height: 1.4)),
          ),
        if (_askCpf)
          AppField('CPF',
              controller: _cpf,
              required: true,
              enabled: !_busy,
              hint: '000.000.000-00',
              keyboard: TextInputType.number,
              formatters: [DigitMask.cpf],
              validator: optionalCpf),
        if (canCopy)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                  _cepOnly && _livesWithStudent
                      ? 'Usar o CEP do aluno (${formatCep(other.zipCode)})'
                      : 'Usar o endereço do aluno',
                  icon: PhosphorIcons.copy,
                  compact: true,
                  kind: AppButtonKind.outlined,
                  onPressed: _busy ? null : _copyFromStudent),
            ),
          ),
        if (_askAddress)
          AddressFields(_address,
              cepRequired: true,
              cepOnly: _cepOnly,
              cepHelp: _cepOnly
                  ? [
                      [a.street, a.number ?? '']
                          .where((part) => part.trim().isNotEmpty)
                          .join(', '),
                      a.neighborhood,
                      '${a.city}/${a.state}',
                    ].join(' · ')
                  : null),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AppNotice('Não foi salvo',
                tone: AppTone.red, text: friendlyError(_error!)),
          ),
        AppButton('Salvar', expand: true, loading: _busy, onPressed: _save),
        const SizedBox(height: 4),
        AppButton('Abrir cadastro completo',
            expand: true,
            kind: AppButtonKind.text,
            onPressed:
                _busy ? null : () => Navigator.of(context).pop(_Outcome.full)),
      ]),
    );
  }
}
