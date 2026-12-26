const _units = [
  'zero',
  'um',
  'dois',
  'três',
  'quatro',
  'cinco',
  'seis',
  'sete',
  'oito',
  'nove',
  'dez',
  'onze',
  'doze',
  'treze',
  'catorze',
  'quinze',
  'dezesseis',
  'dezessete',
  'dezoito',
  'dezenove',
];
const _tens = [
  '',
  '',
  'vinte',
  'trinta',
  'quarenta',
  'cinquenta',
  'sessenta',
  'setenta',
  'oitenta',
  'noventa',
];
const _hundreds = [
  '',
  'cento',
  'duzentos',
  'trezentos',
  'quatrocentos',
  'quinhentos',
  'seiscentos',
  'setecentos',
  'oitocentos',
  'novecentos',
];

/// Valor em reais por extenso: "vinte e três mil e quatrocentos reais".
String currencyInWords(int totalCents) {
  final reais = totalCents ~/ 100;
  final cents = totalCents % 100;
  final centsText =
      '${numberInWords(cents)} ${cents == 1 ? 'centavo' : 'centavos'}';
  if (reais == 0 && cents > 0) return centsText;

  final unit = reais == 1
      ? 'real'
      // "um milhão de reais", mas "um milhão e duzentos mil reais".
      : reais >= 1000000 && reais % 1000000 == 0
          ? 'de reais'
          : 'reais';
  final reaisText = '${numberInWords(reais)} $unit';
  return cents == 0 ? reaisText : '$reaisText e $centsText';
}

/// Número inteiro por extenso, de zero a 999.999.999.
String numberInWords(int number) {
  if (number < 1000) return _upTo999(number);

  final millions = number ~/ 1000000;
  final thousands = number ~/ 1000 % 1000;
  final rest = number % 1000;
  final groups = <(int, String)>[
    if (millions > 0)
      (
        millions,
        '${_upTo999(millions)} ${millions == 1 ? 'milhão' : 'milhões'}'
      ),
    if (thousands > 0)
      (thousands, thousands == 1 ? 'mil' : '${_upTo999(thousands)} mil'),
    if (rest > 0) (rest, _upTo999(rest)),
  ];

  final text = StringBuffer(groups.first.$2);
  for (final (index, (value, words)) in groups.indexed.skip(1)) {
    // O "e" liga o último grupo quando ele é menor que cem ou centena exata:
    // "mil e oitenta", "mil e quinhentos", mas "mil novecentos e oitenta".
    final linked =
        index == groups.length - 1 && (value < 100 || value % 100 == 0);
    text.write('${linked ? ' e' : ''} $words');
  }
  return text.toString();
}

String _upTo999(int number) {
  if (number == 100) return 'cem';
  if (number < 20) return _units[number];
  final remainder = number % (number < 100 ? 10 : 100);
  final head = number < 100 ? _tens[number ~/ 10] : _hundreds[number ~/ 100];
  return remainder == 0 ? head : '$head e ${_upTo999(remainder)}';
}
