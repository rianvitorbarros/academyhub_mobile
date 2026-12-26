import 'dart:convert';
import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/re_enrollment_request_model.dart';
import 'package:http/http.dart' as http;

class ReEnrollmentRequestService {
  Map<String, dynamic>? _jsonObject(http.Response response) {
    final contentType = response.headers['content-type'] ?? '';
    if (!contentType.contains('application/json')) return null;
    final decoded = jsonDecode(response.body.isEmpty ? '{}' : response.body);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  Future<List<ReEnrollmentRequest>> list(String token,
      {Map<String, String>? filters}) async {
    final uri = Uri.parse('${ApiConfig.apiUrl}/re-enrollment-requests')
        .replace(queryParameters: filters);
    final response = await http.get(uri, headers: {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token'
    });
    final contentType = response.headers['content-type'] ?? '';
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        contentType.contains('application/json')) {
      final decoded = jsonDecode(response.body);
      if (decoded is! List)
        throw Exception(
            'Não foi possível carregar as solicitações de rematrícula.');
      final data = decoded;
      return data
          .whereType<Map>()
          .map((item) =>
              ReEnrollmentRequest.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }
    final payload = _jsonObject(response);
    throw Exception(payload?['message']?.toString() ??
        'Não foi possível carregar as solicitações de rematrícula.');
  }

  Future<ReEnrollmentRequest> get(String token, String id) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.apiUrl}/re-enrollment-requests/$id'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    final payload = _jsonObject(response);
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        payload != null) {
      return ReEnrollmentRequest.fromJson(payload);
    }
    throw Exception(payload?['message']?.toString() ??
        'Não foi possível carregar os detalhes da rematrícula.');
  }

  Future<void> approve(String token, String id, {String? targetClassId}) =>
      _decision(token, id, 'approve',
          targetClassId == null ? {} : {'targetClassId': targetClassId});
  Future<void> reject(String token, String id, String reason) =>
      _decision(token, id, 'reject', {'reason': reason});
  Future<void> effectivate(String token, String id, String targetClassId) =>
      _decision(token, id, 'effectivate', {'targetClassId': targetClassId});
  Future<void> _decision(
      String token, String id, String action, Map<String, dynamic> body) async {
    final response = await http.post(
        Uri.parse('${ApiConfig.apiUrl}/re-enrollment-requests/$id/$action'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token'
        },
        body: jsonEncode(body));
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final payload = _jsonObject(response);
    throw Exception(payload?['message']?.toString() ??
        'Não foi possível atualizar a solicitação.');
  }
}
