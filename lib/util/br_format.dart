import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final _money = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
final _amount =
    NumberFormat.currency(locale: 'pt_BR', symbol: '', decimalDigits: 2);

/// "R$ 560,00" a partir de centavos.
String formatCents(int cents) => _money.format(cents / 100);

/// "560,00", para preencher um campo.
String formatAmount(num reais) => _amount.format(reais).trim();

/// Aceita "560", "560,00", "1.200,50" e "1200.5". Nulo quando não é valor.
double? parseAmount(String text) {
  var value = text.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (value.contains(',')) {
    value = value.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(value)) {
    value = value.replaceAll('.', '');
  }
  return double.tryParse(value);
}

int? parseCents(String text) {
  final value = parseAmount(text);
  return value == null ? null : (value * 100).round();
}

String formatDay(DateTime date) => DateFormat('dd/MM/yyyy').format(date);
String formatShortDay(DateTime date) => DateFormat('dd/MM').format(date);

/// "dd/MM/aaaa" para data; nulo se o dia não existe.
DateTime? parseDay(String text) {
  final match =
      RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(text.trim());
  if (match == null) return null;
  final [day, month, year] = [for (var i = 1; i < 4; i++) int.parse(match[i]!)];
  final date = DateTime(year, month, day);
  return date.day == day && date.month == month ? date : null;
}

String _digits(String text) => text.replaceAll(RegExp(r'\D'), '');

String formatCpf(String? text) {
  final d = _digits(text ?? '');
  return d.length == 11
      ? '${d.substring(0, 3)}.${d.substring(3, 6)}.${d.substring(6, 9)}-${d.substring(9)}'
      : (text ?? '').trim();
}

/// "•••.460.877-••": dá para conferir sem expor o número inteiro.
String maskCpf(String? text) {
  final d = _digits(text ?? '');
  return d.length == 11
      ? '•••.${d.substring(3, 6)}.${d.substring(6, 9)}-••'
      : (text ?? '').trim();
}

String formatPhone(String? text) {
  var d = _digits(text ?? '');
  if (d.length > 11 && d.startsWith('55')) d = d.substring(2);
  if (d.length != 10 && d.length != 11) return (text ?? '').trim();
  final cut = d.length - 4;
  return '(${d.substring(0, 2)}) ${d.substring(2, cut)}-${d.substring(cut)}';
}

String formatCep(String? text) {
  final d = _digits(text ?? '');
  return d.length == 8
      ? '${d.substring(0, 5)}-${d.substring(5)}'
      : (text ?? '').trim();
}

bool isFullCep(String? text) => _digits(text ?? '').length == 8;

bool isValidCpf(String text) {
  final d = _digits(text);
  if (d.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(d)) return false;
  int check(int size) {
    var sum = 0;
    for (var i = 0; i < size; i++) {
      sum += int.parse(d[i]) * (size + 1 - i);
    }
    final rest = sum * 10 % 11;
    return rest == 10 ? 0 : rest;
  }

  return check(9) == int.parse(d[9]) && check(10) == int.parse(d[10]);
}

/// Aplica uma máscara ("###.###.###-##") enquanto se digita.
class DigitMask extends TextInputFormatter {
  final String Function(int length) _mask;
  DigitMask(String mask) : _mask = ((_) => mask);
  DigitMask._(this._mask);

  static DigitMask get cpf => DigitMask('###.###.###-##');
  static DigitMask get cep => DigitMask('#####-###');
  static DigitMask get day => DigitMask('##/##/####');
  static DigitMask get phone => DigitMask._(
      (length) => length > 10 ? '(##) #####-####' : '(##) ####-####');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = _digits(newValue.text);
    final mask = _mask(digits.length);
    final text = StringBuffer();
    var used = 0;
    for (final slot in mask.split('')) {
      if (used == digits.length) break;
      text.write(slot == '#' ? digits[used++] : slot);
    }
    // Cursor depois do mesmo número de dígitos em que estava.
    final cursor = newValue.selection.end.clamp(0, newValue.text.length);
    var wanted = _digits(newValue.text.substring(0, cursor)).length;
    final result = text.toString();
    var offset = 0;
    while (offset < result.length && wanted > 0) {
      if (RegExp(r'\d').hasMatch(result[offset])) wanted--;
      offset++;
    }
    return TextEditingValue(
        text: result, selection: TextSelection.collapsed(offset: offset));
  }
}
