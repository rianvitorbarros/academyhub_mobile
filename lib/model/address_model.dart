/// Endereço do aluno, do responsável ou do funcionário.
///
/// A API troca o endereço inteiro a cada gravação. Por isso o que ela devolveu
/// fica guardado em [raw] e volta no [toJson], mesmo os campos que o app não
/// conhece. Sem isso, salvar o telefone apagava o CEP.
class Address {
  final String street;
  final String neighborhood;
  final String? number;
  final String? block;
  final String? lot;
  final String? zipCode; // Na API o campo se chama "cep".
  final String city;
  final String state;
  final Map<String, dynamic> raw;

  Address({
    required this.street,
    required this.neighborhood,
    this.number,
    this.block,
    this.lot,
    this.zipCode,
    required this.city,
    required this.state,
    this.raw = const {},
  });

  Address copyWith({
    String? street,
    String? neighborhood,
    String? number,
    String? block,
    String? lot,
    String? zipCode,
    String? city,
    String? state,
  }) {
    return Address(
      street: street ?? this.street,
      neighborhood: neighborhood ?? this.neighborhood,
      number: number ?? this.number,
      block: block ?? this.block,
      lot: lot ?? this.lot,
      zipCode: zipCode ?? this.zipCode,
      city: city ?? this.city,
      state: state ?? this.state,
      raw: raw,
    );
  }

  factory Address.fromJson(Map<String, dynamic> json) => Address(
        street: _text(json["street"]) ?? '',
        neighborhood:
            _text(json["neighborhood"]) ?? _text(json["district"]) ?? '',
        number: _text(json["number"]),
        block: _text(json["block"]),
        lot: _text(json["lot"]),
        zipCode: _firstFilled([json["cep"], json["zipCode"]]),
        city: _text(json["city"]) ?? '',
        state: _text(json["state"]) ?? '',
        raw: Map<String, dynamic>.from(json),
      );

  static String? _text(dynamic value) => value?.toString();

  static String? _firstFilled(List<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    final json = Map<String, dynamic>.from(raw)
      ..remove("zipCode")
      ..addAll({
        "street": street,
        "neighborhood": neighborhood,
        "number": number,
        "block": block,
        "lot": lot,
        "cep": zipCode ?? '',
        "city": city,
        "state": state,
      });
    return json;
  }

  bool get isEmpty =>
      street.trim().isEmpty &&
      neighborhood.trim().isEmpty &&
      city.trim().isEmpty;
}
