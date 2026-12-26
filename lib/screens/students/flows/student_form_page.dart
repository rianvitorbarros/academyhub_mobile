import 'dart:typed_data';

import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/screens/students/flows/person_fields.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:academyhub_mobile/services/student_photo_cache.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:academyhub_mobile/widgets/kit/student_avatar.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Parte do cadastro que se edita de cada vez.
enum StudentFormSection {
  basic('Informações básicas'),
  address('Endereço e contato'),
  health('Saúde e cuidados');

  final String title;
  const StudentFormSection(this.title);
}

Future<void> openStudentForm(
    BuildContext context, StudentFile file, StudentFormSection section) async {
  final saved = await openAppPage<bool>(
      context, StudentFormPage(file: file, section: section));
  if (saved == true && context.mounted) {
    showAppMessage(context, 'Cadastro atualizado.');
  }
}

class StudentFormPage extends StatefulWidget {
  final StudentFile file;
  final StudentFormSection section;
  const StudentFormPage({super.key, required this.file, required this.section});

  @override
  State<StudentFormPage> createState() => _StudentFormPageState();
}

class _StudentFormPageState extends State<StudentFormPage> {
  static const _races = [
    'Branca', 'Preta', 'Parda', 'Amarela', 'Indígena', 'Prefiro não dizer', //
  ];

  final _form = GlobalKey<FormState>();
  late final Student _student = widget.file.student;
  bool _busy = false;
  bool _tried = false;

  late final _name = TextEditingController(text: _student.fullName);
  late final _birth = TextEditingController(
      text: _student.birthDateOrNull == null
          ? ''
          : formatDay(_student.birthDateOrNull!));
  late final _nationality = TextEditingController(text: _student.nationality);
  late final _birthPlace =
      TextEditingController(text: _student.birthPlace ?? '');
  late final _cpf = TextEditingController(text: formatCpf(_student.cpf));
  late final _rg = TextEditingController(text: _student.rg ?? '');
  late final _mother = TextEditingController(text: _student.motherName ?? '');
  late final _father = TextEditingController(text: _student.fatherName ?? '');
  late final _phone =
      TextEditingController(text: formatPhone(_student.phoneNumber));
  late final _email = TextEditingController(text: _student.email ?? '');
  late final _address = AddressEditor(_student.address);
  late String? _gender =
      genderOptions.any((option) => option.value == _student.gender)
          ? _student.gender
          : null;
  late String? _race = _races.contains(_student.race) ? _student.race : null;
  Uint8List? _photo;

  late final _health = [
    for (final (key, label, hint) in const [
      (
        ('hasMedicationAllergy', 'medicationAllergyDetails'),
        'Alergia a remédio',
        'Quais remédios e qual reação'
      ),
      (
        ('hasAllergy', 'allergyDetails'),
        'Alergia a alimento ou outra',
        'A que é alérgico e o que fazer'
      ),
      (
        ('hasHealthProblem', 'healthProblemDetails'),
        'Problema de saúde',
        'Qual e que cuidado a escola precisa ter'
      ),
      (
        ('takesMedication', 'medicationDetails'),
        'Toma remédio todo dia',
        'Remédio, dose e horário'
      ),
      (
        ('hasDisability', 'disabilityDetails'),
        'Deficiência',
        'Qual e de que apoio precisa'
      ),
      (
        ('hasVisionProblem', 'visionProblemDetails'),
        'Problema de visão',
        'Usa óculos? Precisa sentar na frente?'
      ),
    ])
      _HealthItem(key.$1, key.$2, label, hint, _student.healthInfo.toJson()),
  ];
  late final _fever =
      TextEditingController(text: _student.healthInfo.feverMedication);
  late final _food =
      TextEditingController(text: _student.healthInfo.foodObservations);

  @override
  void dispose() {
    for (final field in [
      _name, _birth, _nationality, _birthPlace, _cpf, _rg, _mother, //
      _father, _phone, _email, _fever, _food,
      for (final item in _health) item.details,
    ]) {
      field.dispose();
    }
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 1600);
      if (picked == null) return;
      final decoded = img.decodeImage(await picked.readAsBytes());
      if (decoded == null) {
        if (mounted) {
          showAppMessage(
              context, 'Esta imagem não pôde ser lida. Use JPG ou PNG.',
              error: true);
        }
        return;
      }
      final upright = img.bakeOrientation(decoded);
      final resized =
          upright.width > 800 ? img.copyResize(upright, width: 800) : upright;
      final jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: 85));
      if (mounted) setState(() => _photo = jpeg);
    } catch (_) {
      if (mounted) {
        showAppMessage(context,
            'Não foi possível abrir as fotos. Libere o acesso nas configurações do aparelho.',
            error: true);
      }
    }
  }

  Future<Student> _send(StudentEditor editor) => switch (widget.section) {
        StudentFormSection.basic => editor.save(_student.id, fields: {
            'fullName': _name.text.trim(),
            'birthDate': apiDay(parseDay(_birth.text)!),
            'gender': _gender,
            'race': _race,
            'nationality': _nationality.text.trim(),
            'birthPlace': _birthPlace.text.trim(),
            'cpf': _cpf.text.trim(),
            'rg': _rg.text.trim(),
            'mother_name': _mother.text.trim(),
            'father_name': _father.text.trim(),
          }),
        StudentFormSection.address => editor.save(_student.id,
            fields: {
              'phoneNumber': _phone.text.trim(),
              'email': _email.text.trim(),
            },
            address: _address.values),
        StudentFormSection.health => editor.save(_student.id, healthInfo: {
            for (final item in _health) ...{
              item.flag: item.on,
              item.text: item.on ? item.details.text.trim() : '',
            },
            'feverMedication': _fever.text.trim(),
            'foodObservations': _food.text.trim(),
          }),
      };

  Future<void> _save() async {
    setState(() => _tried = true);
    final basic = widget.section == StudentFormSection.basic;
    if (!_form.currentState!.validate() ||
        basic && (_gender == null || _race == null)) {
      showAppMessage(context, 'Confira os campos marcados.', error: true);
      return;
    }
    setState(() => _busy = true);
    final editor = StudentEditor(widget.file.token);
    try {
      await _send(editor);
      if (_photo != null) {
        await editor.savePhoto(_student.id, _photo!);
        StudentPhotoCache.instance.put(_student.id, _photo);
      }
      await widget.file.refreshStudent();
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
          title: widget.section.title,
          subtitle: _student.fullName,
          body: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (widget.section) {
                StudentFormSection.basic => _basic(),
                StudentFormSection.address => _contact(),
                StudentFormSection.health => _healthFields(),
              },
            ),
          ),
          bottom: AppButton('Salvar',
              expand: true, loading: _busy, onPressed: _save),
        ),
      );

  List<Widget> _basic() => [
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(children: [
            if (_photo == null)
              StudentAvatar(
                  studentId: _student.id, name: _student.fullName, size: 72)
            else
              ClipOval(
                child: Image.memory(_photo!,
                    width: 72, height: 72, fit: BoxFit.cover),
              ),
            const SizedBox(width: 14),
            Flexible(
              child: AppButton('Trocar foto',
                  icon: PhosphorIcons.camera,
                  compact: true,
                  kind: AppButtonKind.outlined,
                  onPressed: _pickPhoto),
            ),
          ]),
        ),
        AppField('Nome completo',
            controller: _name,
            required: true,
            capitalization: TextCapitalization.words,
            validator: requiredText),
        AppField('Data de nascimento',
            controller: _birth,
            required: true,
            hint: 'dd/mm/aaaa',
            keyboard: TextInputType.number,
            formatters: [DigitMask.day],
            validator: birthDay),
        PairedFields(
          AppSelect<String>('Gênero *',
              hint: 'Escolher',
              value: _gender,
              options: genderOptions,
              error: _tried && _gender == null ? 'Escolha uma opção.' : null,
              onChanged: (value) => setState(() => _gender = value)),
          AppSelect<String>('Raça/Cor *',
              hint: 'Escolher',
              value: _race,
              options: [for (final race in _races) AppOption(race, race)],
              error: _tried && _race == null ? 'Escolha uma opção.' : null,
              onChanged: (value) => setState(() => _race = value)),
        ),
        AppField('Nacionalidade',
            controller: _nationality,
            required: true,
            capitalization: TextCapitalization.words,
            validator: requiredText),
        AppField('Naturalidade',
            controller: _birthPlace,
            hint: 'Cidade e UF onde nasceu',
            capitalization: TextCapitalization.words),
        PairedFields(
          AppField('CPF',
              controller: _cpf,
              hint: '000.000.000-00',
              keyboard: TextInputType.number,
              formatters: [DigitMask.cpf],
              validator: optionalCpf),
          AppField('RG', controller: _rg),
        ),
        AppField('Nome da mãe',
            controller: _mother,
            help: 'Como está na certidão. Sai no histórico e nas declarações.',
            capitalization: TextCapitalization.words),
        AppField('Nome do pai',
            controller: _father, capitalization: TextCapitalization.words),
      ];

  List<Widget> _contact() => [
        AppField('Telefone do aluno',
            controller: _phone,
            hint: '(00) 00000-0000',
            keyboard: TextInputType.phone,
            formatters: [DigitMask.phone],
            validator: optionalPhone),
        AppField('E-mail do aluno',
            controller: _email,
            keyboard: TextInputType.emailAddress,
            validator: optionalEmail),
        AddressFields(_address),
      ];

  List<Widget> _healthFields() => [
        for (final item in _health) ...[
          AppSwitch(item.label,
              value: item.on,
              onChanged: (value) => setState(() => item.on = value)),
          if (item.on)
            AppField('Detalhes',
                controller: item.details,
                hint: item.hint,
                lines: 2,
                capitalization: TextCapitalization.sentences),
        ],
        const SizedBox(height: 12),
        AppField('Remédio em caso de febre',
            controller: _fever,
            hint: 'Remédio e dose autorizados',
            capitalization: TextCapitalization.sentences),
        AppField('Observações sobre alimentação',
            controller: _food,
            lines: 2,
            capitalization: TextCapitalization.sentences),
      ];
}

class _HealthItem {
  final String flag;
  final String text;
  final String label;
  final String hint;
  final TextEditingController details;
  bool on;

  _HealthItem(
      this.flag, this.text, this.label, this.hint, Map<String, dynamic> health)
      : details = TextEditingController(text: health[text]?.toString() ?? ''),
        on = health[flag] == true;
}
