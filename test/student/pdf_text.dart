import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Texto que aparece no PDF gerado pelo app, na ordem em que foi desenhado.
///
/// As fontes embutidas gravam números de glifo no lugar das letras; a tabela
/// ToUnicode de cada fonte diz qual letra é qual.
String pdfText(Uint8List bytes) {
  final source = latin1.decode(bytes);
  final objects = <String, String>{
    for (final match
        in RegExp(r'(?:^|\n)(\d+) 0 obj\s*(.*?)endobj', dotAll: true)
            .allMatches(source))
      match.group(1)!: match.group(2)!,
  };

  String? stream(String object) {
    final start = object.indexOf('stream');
    if (start < 0) return null;
    var from = start + 'stream'.length;
    while (object.codeUnitAt(from) == 13 || object.codeUnitAt(from) == 10) {
      from++;
    }
    final data =
        latin1.encode(object.substring(from, object.lastIndexOf('endstream')));
    if (!object.substring(0, start).contains('/FlateDecode')) {
      return latin1.decode(data);
    }
    try {
      final decoder = ZLibDecoder();
      return latin1.decode(decoder.convert(data));
    } on FormatException {
      return null;
    }
  }

  final fonts = <String, Map<int, String>>{};
  objects.forEach((id, object) {
    final unicode = RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(object);
    if (unicode == null) return;
    final table = <int, String>{};
    final map = stream(objects[unicode.group(1)!]!) ?? '';
    for (final match in RegExp(r'<([0-9A-Fa-f]{4})>\s*<([0-9A-Fa-f]{4,})>')
        .allMatches(map)) {
      table[int.parse(match.group(1)!, radix: 16)] =
          String.fromCharCode(int.parse(match.group(2)!, radix: 16));
    }
    fonts['F$id'] = table;
  });

  final text = StringBuffer();
  for (final object in objects.values) {
    if (object.contains('/ToUnicode')) continue;
    final content = stream(object);
    if (content == null || !content.contains(' Tf')) continue;
    Map<int, String>? font;
    for (final match in RegExp(r'/(F\d+) [\d.]+ Tf|<([0-9A-Fa-f]+)>|\bET\b')
        .allMatches(content)) {
      if (match.group(1) != null) {
        font = fonts[match.group(1)];
      } else if (match.group(2) != null) {
        final hex = match.group(2)!;
        for (var i = 0; i + 4 <= hex.length; i += 4) {
          text.write(
              font?[int.parse(hex.substring(i, i + 4), radix: 16)] ?? '');
        }
      } else {
        text.write(' ');
      }
    }
    text.write('\n');
  }
  return text.toString().replaceAll(RegExp(r'[ \t]+'), ' ');
}
