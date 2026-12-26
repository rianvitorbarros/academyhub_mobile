import 'dart:convert';

import 'package:academyhub_mobile/config/api_client.dart';
import 'package:academyhub_mobile/model/enrollment_model.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';

/// Matrículas. A recusa da API ("turma lotada", "já possui matrícula") chega à
/// tela como [ApiFailure], com o texto dela.
class EnrollmentService {
  final String _baseUrl = '${ApiConfig.apiUrl}/enrollments';

  Map<String, String> _getHeaders(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  dynamic _body(http.Response response) =>
      json.decode(utf8.decode(response.bodyBytes));

  Future<Enrollment> createEnrollment({
    required String studentId,
    required String classId,
    required double agreedFee,
    required String token,
  }) async {
    final response = await ApiClient.post(Uri.parse(_baseUrl),
        headers: _getHeaders(token),
        body: json.encode({
          'studentId': studentId,
          'classId': classId,
          'agreedFee': agreedFee,
        }));
    if (response.statusCode != 201) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível criar a matrícula.');
    }
    return Enrollment.fromJson(_body(response));
  }

  Future<List<Enrollment>> getEnrollments(String token,
      {Map<String, String>? filter}) async {
    final response = await ApiClient.get(
        Uri.parse(_baseUrl).replace(queryParameters: filter),
        headers: _getHeaders(token));
    if (response.statusCode != 200) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível buscar as matrículas.');
    }
    return [
      for (final item in _body(response) as List) Enrollment.fromJson(item),
    ];
  }

  Future<Enrollment> updateEnrollment(String enrollmentId,
      Map<String, dynamic> updateData, String token) async {
    final response = await ApiClient.patch(Uri.parse('$_baseUrl/$enrollmentId'),
        headers: _getHeaders(token), body: json.encode(updateData));
    if (response.statusCode != 200) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível atualizar a matrícula.');
    }
    return Enrollment.fromJson(_body(response));
  }

  Future<void> deleteEnrollment(String enrollmentId, String token) async {
    final response = await ApiClient.delete(Uri.parse('$_baseUrl/$enrollmentId'),
        headers: _getHeaders(token));
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível desmatricular o aluno.');
    }
  }
}
