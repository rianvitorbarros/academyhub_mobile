import 'package:academyhub_mobile/model/address_model.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

const genderOptions = [
  AppOption('Feminino', 'Feminino'),
  AppOption('Masculino', 'Masculino'),
  AppOption('Outro', 'Outro'),
];

const raceOptions = [
  'Branca', 'Preta', 'Parda', 'Amarela', 'Indígena', 'Prefiro não dizer', //
];

const guardianRelationships = [
  'Mãe', 'Pai', 'Avó/Avô', 'Tio/Tia', 'Cônjuge', 'Outro', //
];

String? requiredText(String text) =>
    text.trim().isEmpty ? 'Preencha este campo.' : null;

/// Aceita vazio; preenchido, tem que ser um CPF que existe.
String? optionalCpf(String text) => text.trim().isEmpty || isValidCpf(text)
    ? null
    : 'CPF inválido. Confira os números.';

String? optionalEmail(String text) {
  final value = text.trim();
  return value.isEmpty || RegExp(r'^\S+@\S+\.\S+$').hasMatch(value)
      ? null
      : 'E-mail incompleto. Exemplo: nome@email.com';
}

String? optionalPhone(String text) {
  final digits = text.replaceAll(RegExp(r'\D'), '').length;
  return digits == 0 || digits >= 10
      ? null
      : 'Telefone incompleto. Use o DDD e o número.';
}

String? birthDay(String text) {
  final day = parseDay(text);
  if (day == null) return 'Informe uma data que existe, como 14/03/2012.';
  return day.isAfter(DateTime.now()) || day.year < 1900
      ? 'Confira o ano.'
      : null;
}

/// Data de nascimento no formato da API, sem depender do fuso do aparelho.
String apiDay(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day, 12).toIso8601String();

/// Campos do endereço, iguais no aluno e no responsável.
class AddressEditor {
  final TextEditingController cep, street, number, neighborhood;
  final TextEditingController block, lot, city, state;

  AddressEditor(Address? address)
      : cep = TextEditingController(text: formatCep(address?.zipCode)),
        street = TextEditingController(text: address?.street ?? ''),
        number = TextEditingController(text: address?.number ?? ''),
        neighborhood = TextEditingController(text: address?.neighborhood ?? ''),
        block = TextEditingController(text: address?.block ?? ''),
        lot = TextEditingController(text: address?.lot ?? ''),
        city = TextEditingController(text: address?.city ?? ''),
        state = TextEditingController(text: address?.state ?? '');

  void fill(Address address) {
    cep.text = formatCep(address.zipCode);
    street.text = address.street;
    number.text = address.number ?? '';
    neighborhood.text = address.neighborhood;
    block.text = address.block ?? '';
    lot.text = address.lot ?? '';
    city.text = address.city;
    state.text = address.state;
  }

  Map<String, dynamic> get values => {
        'cep': cep.text.trim(),
        'street': street.text.trim(),
        'number': number.text.trim(),
        'neighborhood': neighborhood.text.trim(),
        'block': block.text.trim(),
        'lot': lot.text.trim(),
        'city': city.text.trim(),
        'state': state.text.trim().toUpperCase(),
      };

  void dispose() {
    for (final field in [
      cep, street, number, neighborhood, block, lot, city, state, //
    ]) {
      field.dispose();
    }
  }
}

class AddressFields extends StatelessWidget {
  final AddressEditor editor;

  /// Usado quando o endereço vai sair em uma nota fiscal.
  final bool cepRequired;
  final String? cepHelp;

  /// O resto do endereço já está certo.
  final bool cepOnly;
  const AddressFields(this.editor,
      {super.key,
      this.cepRequired = false,
      this.cepHelp,
      this.cepOnly = false});

  @override
  Widget build(BuildContext context) => Column(children: [
        AppField('CEP',
            controller: editor.cep,
            required: cepRequired,
            hint: '00000-000',
            help: cepHelp,
            keyboard: TextInputType.number,
            formatters: [DigitMask.cep],
            validator: (text) =>
                isFullCep(text) ? null : 'O CEP tem 8 números.'),
        if (!cepOnly) ..._rest,
      ]);

  List<Widget> get _rest => [
        AppField('Rua',
            controller: editor.street,
            required: true,
            capitalization: TextCapitalization.words,
            validator: requiredText),
        PairedFields(
          AppField('Número', controller: editor.number),
          AppField('Bairro',
              controller: editor.neighborhood,
              required: true,
              capitalization: TextCapitalization.words,
              validator: requiredText),
        ),
        PairedFields(
          AppField('Quadra', controller: editor.block),
          AppField('Lote', controller: editor.lot),
        ),
        PairedFields(
          AppField('Cidade',
              controller: editor.city,
              required: true,
              capitalization: TextCapitalization.words,
              validator: requiredText),
          AppField('UF',
              controller: editor.state,
              required: true,
              capitalization: TextCapitalization.characters,
              validator: (text) =>
                  RegExp(r'^[A-Za-z]{2}$').hasMatch(text.trim())
                      ? null
                      : 'Use 2 letras, como PA.'),
          firstFlex: 2,
        ),
      ];
}

/// Dois campos lado a lado; um embaixo do outro quando a letra é grande.
class PairedFields extends StatelessWidget {
  final Widget first;
  final Widget second;
  final int firstFlex;
  const PairedFields(this.first, this.second, {super.key, this.firstFlex = 1});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(10) > 12) {
      return Column(children: [first, second]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: firstFlex, child: first),
      const SizedBox(width: 12),
      Expanded(child: second),
    ]);
  }
}
