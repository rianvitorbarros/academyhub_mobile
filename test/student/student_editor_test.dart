import 'dart:convert';

import 'package:academyhub_mobile/config/api_client.dart';
import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:academyhub_mobile/services/student_editor.dart';
import 'package:academyhub_mobile/services/student_service.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _student() => {
      '_id': 'aluna',
      'fullName': 'Aluna Exemplo',
      'birthDate': '2015-04-10T00:00:00.000Z',
      'address': {
        'street': 'Rua A',
        'cep': '68515-000',
        'neighborhood': 'Centro',
        'city': 'Parauapebas',
        'state': 'PA',
        'complement': 'Casa dos fundos',
      },
      'healthInfo': {
        'hasAllergy': false,
        'allergyDetails': '',
        'needsFrontSeat': true,
        'emergencyContact': {'name': 'Vizinha', 'phoneNumber': '94 0000'},
      },
      'tutors': [
        {
          'relationship': 'Mãe',
          'tutorId': {
            '_id': 'mae',
            'fullName': 'Mãe Exemplo',
            'birthDate': '1985-05-20T00:00:00.000Z',
            'gender': 'Feminino',
            'nationality': 'Brasileira',
            'phoneNumber': '94 1111',
            'workplace': 'Hospital',
            'financialScore': {'value': 700},
            'address': {
              'street': 'Rua A',
              'cep': '68515-000',
              'complement': 'X'
            },
          },
        },
      ],
    };

/// API de mentira: guarda o que foi gravado e aplica o PUT como a de verdade,
/// trocando os objetos inteiros.
class _Api {
  final saved = <String, Map<String, dynamic>>{};
  Map<String, dynamic> student = _student();

  Future<http.Response> call(http.Request request) async {
    final path = request.url.path.replaceFirst('/api', '');
    if (request.method == 'PUT') {
      final body = Map<String, dynamic>.from(jsonDecode(request.body));
      saved[path] = body;
      if (path == '/students/aluna') student = {...student, ...body};
    }
    return http.Response.bytes(utf8.encode(jsonEncode(student)), 200);
  }
}

void main() {
  late _Api api;
  setUp(() {
    api = _Api();
    ApiClient.setClientForTesting(MockClient(api.call));
  });
  tearDown(() => ApiClient.setClientForTesting(null));

  test('editar o endereço do aluno mantém o CEP e o que o app não conhece',
      () async {
    final student = await const StudentEditor('t')
        .save('aluna', address: {'street': 'Rua Nova', 'number': '10'});
    final sent = api.saved['/students/aluna']!;
    expect(sent.keys, ['address'], reason: 'só a seção editada vai para a API');
    expect(sent['address'], {
      'street': 'Rua Nova',
      'number': '10',
      'cep': '68515-000',
      'neighborhood': 'Centro',
      'city': 'Parauapebas',
      'state': 'PA',
      'complement': 'Casa dos fundos',
    });
    expect(student.address.zipCode, '68515-000');
  });

  test('o CEP digitado vai no campo que a API lê', () async {
    await const StudentEditor('t').save('aluna', address: {'cep': '68500-111'});
    expect(api.saved['/students/aluna']!['address']['cep'], '68500-111');
  });

  test('editar a saúde mantém contato de emergência e demais campos', () async {
    await const StudentEditor('t').save('aluna',
        healthInfo: {'hasAllergy': true, 'allergyDetails': 'Amendoim'});
    final health = api.saved['/students/aluna']!['healthInfo'] as Map;
    expect(health['allergyDetails'], 'Amendoim');
    expect(health['needsFrontSeat'], true);
    expect(health['emergencyContact']['name'], 'Vizinha');
  });

  test('editar o responsável mantém CEP e complemento do endereço dele',
      () async {
    await const StudentEditor('t').saveTutor('aluna', 'mae',
        fields: {'fullName': 'Mãe Nova'},
        address: {'street': 'Rua B'},
        relationship: 'Mãe');
    expect(api.saved['/tutors/mae'], {
      'fullName': 'Mãe Nova',
      'address': {'street': 'Rua B', 'cep': '68515-000', 'complement': 'X'},
    });
    expect(api.saved.keys, isNot(contains('/students/aluna/tutors/mae')));
  });

  test('vincular outro responsável devolve os atuais como vieram', () async {
    await const StudentEditor('t').linkTutor('aluna',
        fields: {'fullName': 'Pai Exemplo'},
        address: {'cep': '68515-222'},
        relationship: 'Pai');
    final tutors = api.saved['/students/aluna']!['tutors'] as List;
    expect(tutors, hasLength(2));
    expect(tutors.first['_id'], 'mae');
    expect(tutors.first['workplace'], 'Hospital');
    expect(tutors.first['address']['cep'], '68515-000');
    expect(tutors.first['address']['complement'], 'X');
    expect(tutors.first, isNot(contains('financialScore')));
    expect(tutors.last['relationship'], 'Pai');
    expect(tutors.last['address']['cep'], '68515-222');
  });

  test('salvar uma nota do histórico mantém os demais campos da disciplina',
      () async {
    final record = AcademicRecord.fromJson({
      '_id': 'ano',
      'gradeLevel': '7º Ano',
      'schoolYear': 2025,
      'schoolName': 'Escola',
      'city': 'Parauapebas',
      'state': 'PA',
      'finalResult': 'Aprovado',
      'completedFrequency': 97,
      'enrollmentId': 'mat',
      'grades': [
        {
          'subjectId': 's1',
          'subjectName': 'Matemática',
          'gradeValue': '7',
          'finalGrade': 7,
          'concept': 'B',
          'workloadHours': 160,
          'specialStatus': '',
          'historicalName': 'Matemática Básica',
          'curriculumCategory': 'BNCC',
          'origin': 'system_import',
        },
        {
          'subjectId': 's2',
          'subjectName': 'Inglês',
          'gradeValue': '',
          'specialStatus': 'exempt',
          'workloadHours': 40,
        },
      ],
    });
    final edited = record.toJson()
      ..['grades'] = [
        record.grades.first.withFinalGrade('8,5').toJson(),
        record.grades.last.toJson(),
      ];
    final first = (edited['grades'] as List).first as Map;
    expect(first['finalGrade'], 8.5);
    expect(first['subjectId'], 's1');
    expect(first['concept'], 'B');
    expect(first['workloadHours'], 160);
    expect(first['historicalName'], 'Matemática Básica');
    expect(first['curriculumCategory'], 'BNCC');
    expect(first['origin'], 'system_import');
    final second = (edited['grades'] as List).last as Map;
    expect(second['specialStatus'], 'exempt');
    expect(second['workloadHours'], 40);
    expect(edited['completedFrequency'], 97);
    expect(edited['enrollmentId'], 'mat');

    late Map<String, dynamic> body;
    ApiClient.setClientForTesting(MockClient((request) async {
      body = jsonDecode(request.body);
      return http.Response('[]', 200);
    }));
    await StudentService().updateHistoryRecord(
        't', 'aluna', 'ano', AcademicRecord.fromJson(edited));
    expect((body['grades'] as List).first['workloadHours'], 160);
    expect((body['grades'] as List).last['subjectId'], 's2');
  });

  test('recusa por permissão vira mensagem clara', () async {
    ApiClient.setClientForTesting(MockClient((_) async => http.Response(
        '{"message":"academic_history_permission_denied"}', 403)));
    await expectLater(
        const StudentEditor('t').load('aluna'),
        throwsA(isA<ApiFailure>()
            .having((e) => e.message, 'mensagem', permissionDeniedMessage)));
  });
}
