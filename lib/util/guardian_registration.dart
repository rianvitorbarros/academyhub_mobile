import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/util/br_format.dart';

/// O que falta no cadastro do responsável para a nota sair no nome dele.
///
/// São as mesmas exigências da API ao emitir.
List<String> missingForNote(Tutor tutor) {
  final address = tutor.address;
  bool blank(String text) => text.trim().isEmpty;
  final cpf = tutor.cpf ?? '';
  return [
    if (blank(cpf)) 'CPF' else if (!isValidCpf(cpf)) 'CPF válido',
    if (!isFullCep(address.zipCode)) 'CEP',
    if (blank(address.street)) 'rua',
    if (blank(address.neighborhood)) 'bairro',
    if (blank(address.city) || blank(address.state)) 'cidade e UF',
  ];
}

/// "Falta CEP", "Faltam CPF e CEP"; nulo com o cadastro completo.
String? missingForNoteLabel(Tutor tutor) {
  final missing = missingForNote(tutor);
  if (missing.isEmpty) return null;
  if (missing.length == 1) return 'Falta ${missing.single}';
  final last = missing.removeLast();
  return 'Faltam ${missing.join(', ')} e $last';
}
