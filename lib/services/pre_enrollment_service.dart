import 'dart:convert';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/pre_enrollment_model.dart';
import 'package:http/http.dart' as http;

class PreEnrollmentException implements Exception {
  final String message;
  final String? code;
  const PreEnrollmentException(this.message, {this.code});

  /// A vaga ou a situação mudou enquanto a tela estava aberta.
  bool get isStale => const {
        'TARGET_CLASS_FULL',
        'PRE_ENROLLMENT_CHANGED',
        'PRE_ENROLLMENT_NOT_FOUND',
        'INVALID_TARGET_CLASS',
        'TARGET_CLASS_NOT_FOUND',
        'TARGET_YEAR_INVOICES',
      }.contains(code);

  @override
  String toString() => message;
}

class PreEnrollmentService {
  PreEnrollmentService({http.Client? client})
      : _client = client ?? http.Client();
  final http.Client _client;

  Future<PreEnrollment> _send(String method, String token, String path,
      [Map<String, dynamic>? body]) async {
    final request = http.Request(
        method, Uri.parse('${ApiConfig.apiUrl}/pre-enrollments/$path'))
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      });
    if (body != null) request.body = jsonEncode(body);
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client
          .send(request)
          .timeout(const Duration(seconds: 30)));
    } catch (_) {
      throw const PreEnrollmentException(
          'Sem resposta do servidor. Verifique a conexão e tente novamente.');
    }
    Object? data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {}
    final json = data is Map ? Map<String, dynamic>.from(data) : null;
    if (response.statusCode == 200 && json != null) {
      return PreEnrollment.fromJson(json);
    }
    throw PreEnrollmentException(
      json?['message']?.toString() ??
          'Não foi possível concluir. Tente novamente.',
      code: json?['code']?.toString(),
    );
  }

  Future<PreEnrollment> status(String token, String studentId) =>
      _send('GET', token, studentId);

  Future<PreEnrollment> options(String token, String studentId) =>
      _send('GET', token, '$studentId/options');

  /// [expectedClassId] é a turma que a tela mostrava: se outra pessoa mudou
  /// antes, a API recusa em vez de sobrescrever.
  Future<PreEnrollment> confirm(
    String token,
    String studentId, {
    required int targetYear,
    required String targetClassId,
    String? expectedClassId,
    String? guardianId,
    String notes = '',
    String gradeChangeReason = '',
  }) =>
      _send('PUT', token, studentId, {
        'targetYear': targetYear,
        'targetClassId': targetClassId,
        'expectedClassId': expectedClassId,
        'guardianId': guardianId,
        'notes': notes,
        'gradeChangeReason': gradeChangeReason,
      });

  Future<PreEnrollment> cancel(
    String token,
    String studentId, {
    required int targetYear,
    String reason = '',
    bool acknowledgeInvoices = false,
  }) =>
      _send('POST', token, '$studentId/cancel', {
        'targetYear': targetYear,
        'reason': reason,
        'acknowledgeInvoices': acknowledgeInvoices,
      });
}
