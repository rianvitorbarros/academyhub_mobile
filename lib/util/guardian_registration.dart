import 'package:academyhub_mobile/model/address_model.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/util/br_format.dart';

/// O que falta no cadastro para a nota sair no nome da pessoa.
///
/// São as mesmas exigências da API ao emitir.
List<String> missingFiscalData(String? number, Address address) {
  bool blank(String text) => text.trim().isEmpty;
  final cpf = number ?? '';
  return [
    if (blank(cpf)) 'CPF' else if (!isValidCpf(cpf)) 'CPF válido',
    if (!isFullCep(address.zipCode)) 'CEP',
    if (blank(address.street)) 'rua',
    if (blank(address.neighborhood)) 'bairro',
    if (blank(address.city) || blank(address.state)) 'cidade e UF',
  ];
}

/// "Falta CEP", "Faltam CPF e CEP"; nulo quando não falta nada.
String? missingLabel(List<String> missing) => switch (missing) {
      [] => null,
      [final only] => 'Falta $only',
      [...final first, final last] => 'Faltam ${first.join(', ')} e $last',
    };

String? missingForNoteLabel(Tutor tutor) =>
    missingLabel(missingFiscalData(tutor.cpf, tutor.address));
