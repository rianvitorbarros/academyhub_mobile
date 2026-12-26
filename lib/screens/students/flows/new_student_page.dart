import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/screens/students/flows/health_fields.dart';
import 'package:academyhub_mobile/screens/students/flows/person_fields.dart';
import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Cadastro de aluno em três etapas: aluno, responsáveis e saúde.
///
/// Fecha devolvendo o aluno criado, ainda sem turma.
class NewStudentPage extends StatefulWidget {
  final String token;
  const NewStudentPage({super.key, required this.token});

  @override
  State<NewStudentPage> createState() => _NewStudentPageState();
}

class _NewStudentPageState extends State<NewStudentPage> {
  static const _steps = ['Aluno', 'Responsáveis', 'Saúde e retirada'];
  static const _maxGuardians = 2;
  static const _maxPickups = 3;

  final _forms = [for (final _ in _steps) GlobalKey<FormState>()];
  final _scroll = ScrollController();

  final _name = TextEditingController();
  final _birth = TextEditingController();
  final _nationality = TextEditingController(text: 'Brasileira');
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _cpf = TextEditingController();
  final _rg = TextEditingController();
  final _address = AddressEditor(null);
  final _guardians = [_Guardian()];
  final _health = HealthEditor();
  final _pickups = <_Pickup>[];

  String? _gender;
  String? _race;
  bool _paysOwn = false;
  int _step = 0;
  bool _tried = false;
  bool _busy = false;

  bool get _adult {
    final birth = parseDay(_birth.text);
    if (birth == null) return false;
    final today = DateTime.now();
    return !DateTime(birth.year + 18, birth.month, birth.day).isAfter(today);
  }

  /// Quem já é maior pode responder pelo próprio contrato.
  bool get _ownResponsible => _adult && _paysOwn;

  bool get _touched =>
      _step > 0 || _name.text.trim().isNotEmpty || _birth.text.isNotEmpty;

  @override
  void dispose() {
    for (final field in [
      _name, _birth, _nationality, _phone, _email, _cpf, _rg, //
    ]) {
      field.dispose();
    }
    _address.dispose();
    _health.dispose();
    _scroll.dispose();
    for (final item in _guardians) {
      item.dispose();
    }
    for (final item in _pickups) {
      item.dispose();
    }
    super.dispose();
  }

  bool _choicesOk() => switch (_step) {
        0 => _gender != null && _race != null,
        1 => _guardians
            .every((item) => item.gender != null && item.relationship != null),
        _ => true,
      };

  void _go(int step) {
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _step = step;
      _tried = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _next() async {
    setState(() => _tried = true);
    if (!validateForm(_forms[_step]) || !_choicesOk()) {
      showAppMessage(context, 'Confira os campos marcados.', error: true);
      return;
    }
    if (_step < _steps.length - 1) {
      _go(_step + 1);
    } else {
      await _save();
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final student = await StudentEditor(widget.token).create({
        'fullName': _name.text.trim(),
        'birthDate': apiDay(parseDay(_birth.text)!),
        'gender': _gender,
        'race': _race,
        'nationality': _nationality.text.trim(),
        'phoneNumber': _phone.text.trim(),
        'email': _email.text.trim(),
        'rg': _rg.text.trim(),
        'cpf': _cpf.text.trim(),
        'address': _address.values,
        'tutors': [for (final item in _guardians) item.toJson(_address.values)],
        'financialResp': _ownResponsible ? 'STUDENT' : 'TUTOR',
        'healthInfo': _health.values,
        'authorizedPickups': [for (final item in _pickups) item.toJson()],
      });
      if (mounted) Navigator.of(context).pop(student);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppError(context, error);
    }
  }

  Future<void> _back() async {
    if (_busy) return;
    if (_step > 0) return _go(_step - 1);
    if (_touched) {
      final leave = await confirmAction(context,
          title: 'Sair do cadastro?',
          message: 'O que você preencheu não será salvo.',
          confirm: 'Sair sem salvar',
          destructive: true);
      if (!leave || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  /// Completa os dados quando o CPF já é de alguém da escola.
  Future<void> _lookUp(_Guardian guardian) async {
    final cpf = guardian.cpf.text;
    if (!isValidCpf(cpf) || cpf == guardian.searched) return;
    guardian.searched = cpf;
    try {
      final found = await StudentEditor(widget.token).searchTutor(cpf);
      if (!mounted || guardian.cpf.text != cpf) return;
      setState(() => guardian.use(found));
    } catch (_) {
      // Sem a consulta, a pessoa continua digitando; o CPF volta a ser
      // procurado se ela mexer nele.
      guardian.searched = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _step == _steps.length - 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: AppPage(
        title: 'Cadastrar aluno',
        subtitle: 'Etapa ${_step + 1} de ${_steps.length}: ${_steps[_step]}',
        scroll: false,
        body: SingleChildScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Form(
            key: _forms[_step],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (_step) {
                0 => _studentFields(),
                1 => _guardianFields(),
                _ => _lastFields(),
              },
            ),
          ),
        ),
        bottom: AppButton(last ? 'Cadastrar aluno' : 'Continuar',
            expand: true, loading: _busy, onPressed: _next),
      ),
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Semantics(
          header: true,
          child: Text(text, style: appTitle(20, AppColors.of(context).text)),
        ),
      );

  String? _missing(Object? value) =>
      _tried && value == null ? 'Escolha uma opção.' : null;

  List<Widget> _studentFields() => [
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
              error: _missing(_gender),
              onChanged: (value) => setState(() => _gender = value)),
          AppSelect<String>('Raça/Cor *',
              hint: 'Escolher',
              value: _race,
              options: [for (final race in raceOptions) AppOption(race, race)],
              error: _missing(_race),
              onChanged: (value) => setState(() => _race = value)),
        ),
        AppField('Nacionalidade',
            controller: _nationality,
            required: true,
            capitalization: TextCapitalization.words,
            validator: requiredText),
        PairedFields(
          AppField('CPF',
              controller: _cpf,
              hint: '000.000.000-00',
              keyboard: TextInputType.number,
              formatters: [DigitMask.cpf],
              validator: optionalCpf),
          AppField('RG', controller: _rg),
        ),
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
        _heading('Endereço'),
        AddressFields(_address),
      ];

  List<Widget> _guardianFields() => [
        if (_adult) ...[
          AppSwitch('O aluno paga as próprias mensalidades',
              help: 'Ele assina o contrato e recebe as cobranças. O '
                  'responsável deixa de ser obrigatório.',
              value: _paysOwn,
              onChanged: (value) => setState(() {
                    _paysOwn = value;
                    if (!value && _guardians.isEmpty) {
                      _guardians.add(_Guardian());
                    }
                  })),
          const SizedBox(height: 16),
        ],
        for (final (index, guardian) in _guardians.indexed)
          KeyedSubtree(
            key: ObjectKey(guardian),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _oneGuardian(index, guardian),
            ),
          ),
        if (_guardians.length < _maxGuardians)
          AppButton(
              _guardians.isEmpty
                  ? 'Incluir responsável'
                  : 'Incluir outro responsável',
              icon: PhosphorIcons.plus,
              kind: AppButtonKind.outlined,
              expand: true,
              onPressed: () => setState(() => _guardians.add(_Guardian()))),
      ];

  List<Widget> _oneGuardian(int index, _Guardian guardian) {
    final needsCpf = index == 0 && !_ownResponsible;
    return [
      Row(children: [
        Expanded(
            child: _heading(
                index == 0 ? 'Responsável principal' : 'Outro responsável')),
        if (index > 0 || _ownResponsible)
          AppButton('Tirar',
              kind: AppButtonKind.text,
              compact: true,
              onPressed: () => setState(() {
                    _guardians.removeAt(index);
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => guardian.dispose());
                  })),
      ]),
      AppField('CPF',
          controller: guardian.cpf,
          required: needsCpf,
          hint: '000.000.000-00',
          help: 'Se a pessoa já estiver na escola, os dados vêm preenchidos.',
          keyboard: TextInputType.number,
          formatters: [DigitMask.cpf],
          onChanged: (_) => _lookUp(guardian),
          validator: (text) => needsCpf && text.trim().isEmpty
              ? 'Necessário para cobrar as mensalidades.'
              : optionalCpf(text)),
      if (guardian.existing != null)
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: AppNotice('Já cadastrado na escola',
              tone: AppTone.green,
              text: 'O que você mudar aqui vale para todos os alunos desta '
                  'pessoa.'),
        ),
      AppLabeled(
        'Parentesco *',
        error: _missing(guardian.relationship),
        child: AppChoice<String>(
          options: [for (final item in guardianRelationships) (item, item)],
          value: guardian.relationship,
          onChanged: (value) => setState(() => guardian.relationship = value),
        ),
      ),
      AppField('Nome completo',
          controller: guardian.name,
          required: true,
          capitalization: TextCapitalization.words,
          validator: requiredText),
      PairedFields(
        AppField('Nascimento',
            controller: guardian.birth,
            required: true,
            hint: 'dd/mm/aaaa',
            keyboard: TextInputType.number,
            formatters: [DigitMask.day],
            validator: birthDay),
        AppSelect<String>('Gênero *',
            hint: 'Escolher',
            value: guardian.gender,
            options: genderOptions,
            error: _missing(guardian.gender),
            onChanged: (value) => setState(() => guardian.gender = value)),
      ),
      AppField('Telefone',
          controller: guardian.phone,
          hint: '(00) 00000-0000',
          keyboard: TextInputType.phone,
          formatters: [DigitMask.phone],
          validator: optionalPhone),
      AppField('E-mail',
          controller: guardian.email,
          keyboard: TextInputType.emailAddress,
          validator: optionalEmail),
      PairedFields(
        AppField('Nacionalidade',
            controller: guardian.nationality,
            required: true,
            capitalization: TextCapitalization.words,
            validator: requiredText),
        AppField('RG', controller: guardian.rg),
      ),
      AppSwitch('Mora no endereço do aluno',
          value: guardian.sameAddress,
          onChanged: (value) => setState(() => guardian.sameAddress = value)),
      const SizedBox(height: 14),
      if (!guardian.sameAddress) AddressFields(guardian.address),
    ];
  }

  List<Widget> _lastFields() => [
        HealthFields(_health),
        const SizedBox(height: 6),
        _heading('Autorizados a buscar'),
        for (final (index, person) in _pickups.indexed)
          KeyedSubtree(
            key: ObjectKey(person),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppField('Nome completo',
                        controller: person.name,
                        required: true,
                        capitalization: TextCapitalization.words,
                        validator: requiredText),
                    PairedFields(
                      AppField('Quem é',
                          controller: person.relationship,
                          required: true,
                          hint: 'Avó, motorista…',
                          capitalization: TextCapitalization.sentences,
                          validator: requiredText),
                      AppField('Telefone',
                          controller: person.phone,
                          required: true,
                          hint: '(00) 00000-0000',
                          keyboard: TextInputType.phone,
                          formatters: [DigitMask.phone],
                          validator: (text) =>
                              requiredText(text) ?? optionalPhone(text)),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppButton('Tirar da lista',
                          kind: AppButtonKind.text,
                          compact: true,
                          onPressed: () => setState(() {
                                _pickups.removeAt(index);
                                WidgetsBinding.instance.addPostFrameCallback(
                                    (_) => person.dispose());
                              })),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_pickups.length < _maxPickups)
          AppButton('Incluir pessoa',
              icon: PhosphorIcons.plus,
              kind: AppButtonKind.outlined,
              expand: true,
              onPressed: () => setState(() => _pickups.add(_Pickup()))),
      ];
}

class _Guardian {
  final cpf = TextEditingController();
  final name = TextEditingController();
  final birth = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final nationality = TextEditingController(text: 'Brasileira');
  final rg = TextEditingController();
  final address = AddressEditor(null);
  String? gender;
  String? relationship;
  bool sameAddress = true;

  /// Pessoa já cadastrada na escola com este CPF.
  Tutor? existing;
  String? searched;

  void use(Tutor? tutor) {
    existing = tutor;
    if (tutor == null) return;
    final day = tutor.birthDateOrNull;
    name.text = tutor.fullName;
    birth.text = day == null ? '' : formatDay(day);
    phone.text = formatPhone(tutor.phoneNumber);
    email.text = tutor.email ?? '';
    nationality.text = tutor.nationality;
    rg.text = tutor.rg ?? '';
    gender = genderOptions.any((option) => option.value == tutor.gender)
        ? tutor.gender
        : null;
    address.fill(tutor.address);
    sameAddress = false;
  }

  Map<String, dynamic> toJson(Map<String, dynamic> studentAddress) {
    final fields = {
      'fullName': name.text.trim(),
      'birthDate': apiDay(parseDay(birth.text)!),
      'gender': gender,
      'nationality': nationality.text.trim(),
      'phoneNumber': phone.text.trim(),
      'email': email.text.trim(),
      'rg': rg.text.trim(),
      'cpf': cpf.text.trim(),
    };
    return {
      ...?existing?.toBackendJson(),
      ...StudentEditor.keepUnchanged(existing?.raw ?? const {}, fields),
      'address': StudentEditor.merge(existing?.raw['address'],
          sameAddress ? studentAddress : address.values),
      'relationship': relationship,
    };
  }

  void dispose() {
    for (final field in [cpf, name, birth, phone, email, nationality, rg]) {
      field.dispose();
    }
    address.dispose();
  }
}

class _Pickup {
  final name = TextEditingController();
  final relationship = TextEditingController();
  final phone = TextEditingController();

  Map<String, dynamic> toJson() => AuthorizedPickup(
          fullName: name.text.trim(),
          relationship: relationship.text.trim(),
          phoneNumber: phone.text.trim())
      .toJson();

  void dispose() {
    name.dispose();
    relationship.dispose();
    phone.dispose();
  }
}
