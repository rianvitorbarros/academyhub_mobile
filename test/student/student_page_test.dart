import 'dart:convert';

import 'package:academyhub_mobile/config/api_client.dart';
import 'package:academyhub_mobile/model/user_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/screens/students/student_directory.dart';
import 'package:academyhub_mobile/screens/students/student_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _student = {
  '_id': 'aluna',
  'fullName': 'Aluna Exemplo',
  'birthDate': '2015-04-10T00:00:00.000Z',
  'address': {'street': 'Rua A', 'city': 'Parauapebas', 'state': 'PA'},
  'tutors': [
    {
      'relationship': 'Mãe',
      'tutorId': {'_id': 'mae', 'fullName': 'Mãe Exemplo'},
    },
  ],
};

class _Auth extends AuthProvider {
  @override
  String? get token => 't';
  @override
  User? get user => User.fromJson({
        '_id': 'u',
        'fullName': 'Direção',
        'roles': ['Admin'],
      });
}

/// Responde o cadastro e derruba o que casar com [down].
http.Client _api(RegExp? down) => MockClient((request) async {
      final path = request.url.path;
      if (down != null && down.hasMatch(path)) {
        throw http.ClientException('sem internet');
      }
      Object body = <Object>[];
      if (path.endsWith('/students')) body = [_student];
      if (path.endsWith('/students/aluna')) body = _student;
      if (path.contains('/fiscal/')) body = {'documents': []};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    });

/// Abre a ficha com a API respondendo por [body]; tudo roda nesta zona.
Future<void> _withStudentPage(WidgetTester tester,
    {RegExp? down, required Future<void> Function() body}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = const Size(360, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = _api(down);
  ApiClient.setClientForTesting(client);
  addTearDown(() => ApiClient.setClientForTesting(null));
  await http.runWithClient(() async {
    final directory = StudentDirectory();
    await directory.load('t');
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(),
      child: MaterialApp(
          home: StudentPage(directory: directory, studentId: 'aluna')),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await body();
  }, () => client);
}

void main() {
  testWidgets('sem internet, a ficha abre e mostra o que não carregou',
      (tester) async {
    await _withStudentPage(tester,
        down: RegExp('invoices|fiscal|official|enrollments/pre|re-?enroll'),
        body: () async {
      expect(find.text('Aluna Exemplo'), findsOneWidget);
      expect(find.text('Não carregou'), findsWidgets);
      for (final tab in ['Financeiro', 'Documentos', 'Notas']) {
        await tester.tap(find.text(tab).first);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: tab);
        expect(find.text('Tentar de novo'), findsWidgets, reason: tab);
      }
    });
  });
}
