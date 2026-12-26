import 'dart:convert';
import 'dart:typed_data';

import 'package:academyhub_mobile/config/api_client.dart';
import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/model_alunos.dart';
import 'package:academyhub_mobile/model/tutor_model.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:academyhub_mobile/util/br_format.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// Grava a ficha do aluno por partes.
///
/// A API troca por inteiro os objetos que recebe (endereço, saúde,
/// responsáveis). Por isso cada gravação lê o cadastro atual, muda só o que foi
/// editado e devolve o resto como veio.
class StudentEditor {
  final String token;

  const StudentEditor(this.token);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  Uri _url(String path) => Uri.parse('${ApiConfig.apiUrl}$path');

  /// Devolve CPF, telefone e nascimento como estavam gravados quando só a
  /// escrita mudou ("12345678901" e "123.456.789-01"). A API procura o
  /// responsável pelo texto exato do CPF.
  static Map<String, dynamic> keepUnchanged(
      Map<String, dynamic> current, Map<String, dynamic> edits) {
    String digits(Object? value) =>
        (value ?? '').toString().replaceAll(RegExp(r'\D'), '');
    String day(Object? value) {
      final text = (value ?? '').toString();
      return text.length < 10 ? text : text.substring(0, 10);
    }

    return {
      for (final MapEntry(:key, :value) in edits.entries)
        key: switch (key) {
          'cpf' ||
          'phoneNumber'
              when digits(value).isNotEmpty &&
                  digits(value) == digits(current[key]) =>
            current[key],
          'birthDate' when day(value) == day(current[key]) => current[key],
          _ => value,
        },
    };
  }

  Future<Map<String, dynamic>> _json(
    Future<http.Response> request,
    String fallback,
  ) async {
    final response = await request.timeout(const Duration(seconds: 40));
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw ApiFailure.fromResponse(response, fallback);
    }
    return Map<String, dynamic>.from(
        jsonDecode(utf8.decode(response.bodyBytes)));
  }

  Future<Student> load(String studentId) async => Student.fromJson(await _json(
      ApiClient.get(_url('/students/$studentId'), headers: _headers),
      'Não foi possível abrir o cadastro do aluno.'));

  /// Grava campos soltos e, se vierem, as partes de endereço e de saúde.
  Future<Student> save(
    String studentId, {
    Map<String, dynamic> fields = const {},
    Map<String, dynamic>? address,
    Map<String, dynamic>? healthInfo,
    List<AuthorizedPickup>? authorizedPickups,
  }) async {
    Map<String, dynamic> current = const {};
    if (address != null || healthInfo != null || fields.isNotEmpty) {
      current = (await load(studentId)).raw;
    }
    return _put(studentId, {
      ...keepUnchanged(current, fields),
      if (address != null) 'address': merge(current['address'], address),
      if (healthInfo != null)
        'healthInfo': merge(current['healthInfo'], healthInfo),
      if (authorizedPickups != null)
        'authorizedPickups': [
          for (final person in authorizedPickups) person.toJson(),
        ],
    });
  }

  static Map<String, dynamic> merge(
          Object? current, Map<String, dynamic> edits) =>
      {if (current is Map) ...Map<String, dynamic>.from(current), ...edits};

  Future<Student> _put(String studentId, Map<String, dynamic> body) async =>
      Student.fromJson(await _json(
          ApiClient.put(_url('/students/$studentId'),
              headers: _headers, body: jsonEncode(body)),
          'Não foi possível salvar o cadastro do aluno.'));

  Future<Student> savePhoto(String studentId, Uint8List jpeg) async {
    final request = http.MultipartRequest('PUT', _url('/students/$studentId'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(http.MultipartFile.fromBytes('photo', jpeg,
          filename: 'foto.jpg', contentType: MediaType('image', 'jpeg')));
    return Student.fromJson(await _json(
        request.send().then(http.Response.fromStream),
        'Não foi possível salvar a foto.'));
  }

  /// Cadastra o aluno com os responsáveis. A turma é escolhida depois.
  Future<Student> create(Map<String, dynamic> student) async {
    final request = http.MultipartRequest('POST', _url('/students'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields.addAll({
        for (final MapEntry(:key, :value) in student.entries)
          if (value != null)
            key: value is Map || value is List
                ? jsonEncode(value)
                : value.toString(),
      });
    return Student.fromJson(await _json(
        request.send().then(http.Response.fromStream),
        'Não foi possível cadastrar o aluno.'));
  }

  /// Procura pelo CPF com e sem pontos: cadastros antigos guardam só números.
  Future<Tutor?> searchTutor(String cpf) async {
    final digits = cpf.replaceAll(RegExp(r'\D'), '');
    return await findTutorByCpf(formatCpf(digits)) ??
        await findTutorByCpf(digits);
  }

  /// Responsável já cadastrado na escola com este CPF; nulo se não houver.
  Future<Tutor?> findTutorByCpf(String cpf) async {
    final response = await ApiClient.get(
            _url('/tutors/cpf/${Uri.encodeComponent(cpf)}'),
            headers: _headers)
        .timeout(const Duration(seconds: 25));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível procurar o responsável.');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return body is Map ? Tutor.fromJson(Map<String, dynamic>.from(body)) : null;
  }

  /// Muda os dados de um responsável e, se preciso, o parentesco.
  Future<Student> saveTutor(
    String studentId,
    String tutorId, {
    required Map<String, dynamic> fields,
    required Map<String, dynamic> address,
    required String relationship,
  }) async {
    final student = await load(studentId);
    final link = student.tutors
        .where((item) => item.tutorInfo.id == tutorId)
        .firstOrNull;
    if (link == null) {
      throw const ApiFailure(
          'Este responsável não está mais vinculado ao aluno. Atualize a ficha.');
    }
    await _json(
        ApiClient.put(_url('/tutors/$tutorId'),
            headers: _headers,
            body: jsonEncode({
              ...keepUnchanged(link.tutorInfo.raw, fields),
              'address': merge(link.tutorInfo.raw['address'], address),
            })),
        'Não foi possível salvar o responsável.');
    if (link.relationship != relationship) {
      await _json(
          ApiClient.put(_url('/students/$studentId/tutors/$tutorId'),
              headers: _headers,
              body: jsonEncode({'relationship': relationship})),
          'Os dados foram salvos, mas o parentesco não mudou.');
    }
    return load(studentId);
  }

  /// Vincula um responsável novo, ou um já cadastrado na escola, mantendo os
  /// que o aluno já tem exatamente como estão.
  Future<Student> linkTutor(
    String studentId, {
    Tutor? existing,
    required Map<String, dynamic> fields,
    required Map<String, dynamic> address,
    required String relationship,
  }) async {
    final student = await load(studentId);
    if (existing != null &&
        student.tutors.any((link) => link.tutorInfo.id == existing.id)) {
      throw const ApiFailure('Este responsável já está vinculado ao aluno.');
    }
    await _put(studentId, {
      'tutors': [
        for (final link in student.tutors) link.toBackendJson(),
        {
          ...?existing?.toBackendJson(),
          ...keepUnchanged(existing?.raw ?? const {}, fields),
          'address': merge(existing?.raw['address'], address),
          'relationship': relationship,
        },
      ],
    });
    return load(studentId);
  }
}
