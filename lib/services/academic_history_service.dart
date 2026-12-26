import 'dart:convert';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/academic_history_context_model.dart';
import 'package:academyhub_mobile/model/academic_record_model.dart';
import 'package:http/http.dart' as http;

class AcademicHistoryService {
  final http.Client _client;

  AcademicHistoryService({http.Client? client})
      : _client = client ?? http.Client();

  Map<String, String> _headers(String token) => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  dynamic _decode(http.Response response) {
    final body = utf8.decode(response.bodyBytes);
    final decoded = body.trim().isEmpty ? null : jsonDecode(body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? decoded['message']?.toString()
          : 'Falha na operação do histórico escolar.';
      throw Exception(message ?? 'Falha na operação do histórico escolar.');
    }
    return decoded;
  }

  Future<AcademicHistoryContext> getContext({
    required String token,
    required String studentId,
    required int schoolYear,
    String? enrollmentId,
  }) async {
    final query = <String, String>{'schoolYear': '$schoolYear'};
    if (enrollmentId?.isNotEmpty == true) query['enrollmentId'] = enrollmentId!;
    final uri =
        Uri.parse('${ApiConfig.apiUrl}/students/$studentId/history/context')
            .replace(queryParameters: query);
    final response = await _client.get(uri, headers: _headers(token));
    return AcademicHistoryContext.fromJson(
      Map<String, dynamic>.from(_decode(response)),
    );
  }

  Future<AcademicHistoryImportPreview> previewImport({
    required String token,
    required String studentId,
    required int schoolYear,
    String? enrollmentId,
  }) async {
    final response = await _client.post(
      Uri.parse(
          '${ApiConfig.apiUrl}/students/$studentId/history/import-preview'),
      headers: _headers(token),
      body: jsonEncode({
        'schoolYear': schoolYear,
        if (enrollmentId?.isNotEmpty == true) 'enrollmentId': enrollmentId,
      }),
    );
    return AcademicHistoryImportPreview.fromJson(
      Map<String, dynamic>.from(_decode(response)),
    );
  }

  Future<List<AcademicRecord>> importRecord({
    required String token,
    required String studentId,
    required AcademicRecord record,
  }) async {
    final response = await _client.post(
      Uri.parse('${ApiConfig.apiUrl}/students/$studentId/history/import'),
      headers: _headers(token),
      body: jsonEncode(record.toJson()),
    );
    return (List<dynamic>.from(_decode(response)))
        .map((item) => AcademicRecord.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }
}
