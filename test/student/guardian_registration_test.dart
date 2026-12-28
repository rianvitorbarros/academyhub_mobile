import 'dart:convert';

import 'package:academyhub_mobile/config/api_client.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/model/user_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/screens/students/flows/issue_note_page.dart';
import 'package:academyhub_mobile/screens/students/student_directory.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/screens/students/student_page.dart';
import 'package:academyhub_mobile/util/guardian_registration.dart';
import 'package:academyhub_mobile/util/student_permissions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = {
  'street': 'Rua A',
  'number': '10',
  'neighborhood': 'Centro',
  'city': 'Parauapebas',
  'state': 'PA',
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

/// API de mentira com um pai sem CEP; grava o PUT do responsável.
class _Api {
  Map<String, dynamic> father = {
    '_id': 'pai',
    'fullName': 'Pedro Exemplo',
    'birthDate': '1985-05-20T00:00:00.000Z',
    'gender': 'Masculino',
    'nationality': 'Brasileira',
    'phoneNumber': '94991112222',
    'cpf': '52998224725',
    'address': {..._address, 'cep': ''},
  };
  final puts = <Map<String, dynamic>>[];
  bool refuse = false;

  Map<String, dynamic> get student => {
        '_id': 'aluna',
        'fullName': 'Aluna Exemplo',
        'birthDate': '2015-04-10T00:00:00.000Z',
        'gender': 'Feminino',
        'race': 'Parda',
        'nationality': 'Brasileira',
        'father_name': 'Pedro Exemplo',
        'address': {..._address, 'cep': '68515-000'},
        'tutors': [
          {'relationship': 'Pai', 'tutorId': father},
        ],
      };

  Future<http.Response> call(http.Request request) async {
    final path = request.url.path;
    Object body = <Object>[];
    if (path.endsWith('/students')) body = [student];
    if (path.endsWith('/students/aluna')) body = student;
    if (path.endsWith('/tutors/pai')) {
      if (refuse) {
        return http.Response(jsonEncode({'message': 'Recusado'}), 400);
      }
      final sent = Map<String, dynamic>.from(jsonDecode(request.body));
      puts.add(sent);
      father = {...father, ...sent};
      body = father;
    }
    if (path.contains('/fiscal/')) body = {'documents': []};
    if (path.endsWith('/preview')) {
      final cep = '${father['address']['cep']}'.isNotEmpty;
      body = {
        'canIssue': cep,
        'taker': {
          'type': 'tutor',
          'tutorId': 'pai',
          'name': 'Pedro Exemplo',
          'relationship': 'Pai',
          'address': _address,
        },
        'takerIssues': [
          if (!cep)
            {
              'code': 'TAKER_ZIPCODE_MISSING',
              'field': 'address.zipCode',
              'message': 'CEP do responsável ausente ou inválido.',
            },
        ],
      };
    }
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _run(
    WidgetTester tester,
    _Api api,
    Widget Function(StudentDirectory) page,
    Future<void> Function() body) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = const Size(360, 3200)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = MockClient(api.call);
  ApiClient.setClientForTesting(client);
  addTearDown(() => ApiClient.setClientForTesting(null));
  await http.runWithClient(() async {
    final directory = StudentDirectory();
    await directory.load('t');
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(),
      child: MaterialApp(home: page(directory)),
    ));
    await _settle(tester);
    await body();
    await tester.pump(const Duration(seconds: 6));
  }, () => client);
}

void main() {
  test('o que falta para a nota segue as exigências da API', () {
    Tutor tutor(Map<String, dynamic> edits) =>
        Tutor.fromJson({..._Api().father, ...edits});
    expect(missingForNoteLabel(tutor({})), 'Falta CEP');
    expect(missingForNoteLabel(tutor({'cpf': null})), 'Faltam CPF e CEP');
    expect(missingForNoteLabel(tutor({'cpf': '11111111111'})),
        'Faltam CPF válido e CEP');
    expect(missingForNoteLabel(tutor({'address': <String, dynamic>{}})),
        'Faltam CEP, rua, bairro e cidade e UF');
    expect(
        missingForNoteLabel(tutor({
          'address': {..._address, 'cep': '68515000'},
        })),
        isNull);
  });

  testWidgets('a aba Dados mostra o responsável e deixa completar o CEP',
      (tester) async {
    final api = _Api();
    await _run(tester, api,
        (directory) => StudentPage(directory: directory, studentId: 'aluna'),
        () async {
      await _tap(tester, find.text('Dados').first);
      expect(find.text('Pedro Exemplo'), findsWidgets);
      expect(find.text('Falta CEP'), findsOneWidget);

      await _tap(tester, find.byTooltip('Editar Pedro Exemplo'));
      expect(find.text('Editar responsável'), findsOneWidget);
      await _tap(tester, find.text('Usar o endereço do aluno'));
      await _tap(tester, find.text('Salvar'));

      expect(api.puts.single['address']['cep'], '68515-000');
      expect(find.text('Falta CEP'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Informações básicas leva ao cadastro do responsável',
      (tester) async {
    final api = _Api();
    await _run(tester, api,
        (directory) => StudentPage(directory: directory, studentId: 'aluna'),
        () async {
      await _tap(tester, find.text('Dados').first);
      await _tap(tester, find.text('Editar').at(1));
      expect(find.text('Nome do pai'), findsOneWidget);
      await _tap(tester, find.text('Completar Pedro (pai)'));
      await tester.enterText(
          find.widgetWithText(TextFormField, '00000-000'), '68515000');
      await _tap(tester, find.text('Salvar').last);
      expect(api.puts.single['address']['cep'], '68515-000');

      // Completo, o botão passa a abrir o cadastro inteiro.
      await _tap(tester, find.text('Editar Pedro (pai)'));
      expect(find.text('Editar responsável'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('na emissão, completar o cadastro exige o CEP e libera a nota',
      (tester) async {
    final api = _Api();
    late StudentFile file;
    await _run(tester, api, (directory) {
      file = StudentFile(
          directory: directory,
          studentId: 'aluna',
          token: 't',
          can: const StudentPermissions(['Admin']));
      return IssueNotePage(file: file, invoiceIds: const ['m1']);
    }, () async {
      // O painel abre sozinho, por cima da emissão.
      expect(
          find.text('CEP do responsável ausente ou inválido.'), findsOneWidget);
      expect(find.text('CEP *'), findsOneWidget);
      expect(find.text('Rua *'), findsNothing);
      await _tap(tester, find.text('Salvar'));
      expect(find.text('Preencha este campo.'), findsOneWidget);
      expect(api.puts, isEmpty);

      api.refuse = true;
      await _tap(tester, find.text('Usar o CEP do aluno (68515-000)'));
      await _tap(tester, find.text('Salvar'));
      expect(find.text('Não foi salvo'), findsOneWidget);

      api.refuse = false;
      await _tap(tester, find.text('Salvar'));
      expect(find.text('CEP *'), findsNothing);
      expect(api.puts.single.keys, ['address']);
      expect(api.puts.single['address'], {..._address, 'cep': '68515-000'});
      expect(find.text('Completar cadastro'), findsNothing);
      expect(find.text('Dados completos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    file.dispose();
  });

  testWidgets('fechar o painel mantém a emissão, e dá para abrir de novo',
      (tester) async {
    final api = _Api();
    late StudentFile file;
    await _run(tester, api, (directory) {
      file = StudentFile(
          directory: directory,
          studentId: 'aluna',
          token: 't',
          can: const StudentPermissions(['Admin']));
      return IssueNotePage(file: file, invoiceIds: const ['m1']);
    }, () async {
      await _tap(tester, find.byTooltip('Fechar'));
      expect(find.text('CEP *'), findsNothing);
      expect(find.text('Emitir nota fiscal'), findsOneWidget);
      expect(api.puts, isEmpty);

      await _tap(tester, find.text('Completar cadastro'));
      await _tap(tester, find.text('Abrir cadastro completo'));
      expect(find.text('Editar responsável'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    file.dispose();
  });

  testWidgets('endereço incompleto pede o endereço inteiro', (tester) async {
    final api = _Api();
    api.father['cpf'] = '';
    api.father['address'] = {'street': '', 'cep': ''};
    await _run(tester, api,
        (directory) => StudentPage(directory: directory, studentId: 'aluna'),
        () async {
      await _tap(tester, find.text('Completar cadastro'));
      expect(find.text('CPF *'), findsOneWidget);
      expect(find.text('Rua *'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextFormField, '000.000.000-00'), '52998224725');
      await _tap(tester, find.text('Usar o endereço do aluno'));
      await _tap(tester, find.text('Salvar'));
      expect(api.puts.single['cpf'], '529.982.247-25');
      expect(api.puts.single['address']['street'], 'Rua A');
      expect(find.text('Completar cadastro'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
