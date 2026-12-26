import 'dart:typed_data';

import 'package:academyhub_mobile/model/school_model.dart';
import 'package:academyhub_mobile/services/school_logo_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

void main() {
  final png = Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 4)));

  Future<(Uint8List?, List<String>)> load(
    SchoolModel school,
    http.Response Function(Uri) answer,
  ) async {
    final asked = <String>[];
    final client = MockClient((request) async {
      asked.add(request.url.path);
      return answer(request.url);
    });
    return (await SchoolLogoLoader(client: client).load(school), asked);
  }

  test('sem logoUrl usa a logo enviada pela tela da escola', () async {
    final (logo, asked) = await load(
        SchoolModel(id: 'e1', name: 'Escola', legalName: 'Escola'),
        (_) => http.Response.bytes(png, 200));
    expect(logo, png);
    expect(asked.single, endsWith('/schools/e1/logo'));
  });

  test('endereço quebrado cai para a logo enviada', () async {
    final (logo, asked) = await load(
        SchoolModel(
            id: 'e1',
            name: 'Escola',
            legalName: 'Escola',
            logoUrl: 'https://x.y/logo.png'),
        (url) => url.path == '/logo.png'
            ? http.Response('<html>não achei</html>', 200)
            : http.Response.bytes(png, 200));
    expect(logo, png);
    expect(asked, hasLength(2));
  });

  test('sem logo nenhuma o documento segue sem ela', () async {
    final (logo, _) = await load(
        SchoolModel(id: 'e1', name: 'Escola', legalName: 'Escola'),
        (_) => http.Response('{}', 404));
    expect(logo, isNull);
  });
}
