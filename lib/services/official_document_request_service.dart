import 'dart:convert';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:http/http.dart' as http;

class OfficialDocumentRequestService {
  final String _baseUrl = '${ApiConfig.apiUrl}/official-document-requests';

  Map<String, String> _jsonHeaders(String? token) {
    final normalizedToken = token?.trim();
    if (normalizedToken == null || normalizedToken.isEmpty) {
      throw Exception('Usuário não autenticado.');
    }

    return {
      'Authorization': 'Bearer $normalizedToken',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Uri _buildUri(String path, {Map<String, String>? queryParameters}) {
    final filteredQuery = <String, String>{};
    queryParameters?.forEach((key, value) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) filteredQuery[key] = trimmed;
    });

    return Uri.parse('$_baseUrl$path').replace(
      queryParameters: filteredQuery.isEmpty ? null : filteredQuery,
    );
  }

  dynamic _decodeBody(http.Response response) {
    final responseBody = utf8.decode(response.bodyBytes);
    if (responseBody.trim().isEmpty) return null;
    return jsonDecode(responseBody);
  }

  dynamic _unwrapData(dynamic decoded) {
    if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
      return decoded['data'];
    }
    return decoded;
  }

  String _apiMessage(dynamic decoded, String fallback) {
    final data = decoded is Map<String, dynamic> ? decoded : null;
    final message = data?['message'];
    if (message != null && message.toString().trim().isNotEmpty) {
      return message.toString().trim();
    }
    return fallback;
  }

  String _friendlyErrorMessage(Object error, String fallback) {
    var message = error.toString().trim();
    while (message.startsWith('Exception: ')) {
      message = message.substring('Exception: '.length).trim();
    }

    if (message.isEmpty || message == 'null') return fallback;

    const technicalMarkers = [
      'SocketException',
      'ClientException',
      'HandshakeException',
      'TimeoutException',
      'FormatException',
      'HttpException',
    ];

    if (technicalMarkers.any((marker) => message.contains(marker))) {
      return fallback;
    }

    return message;
  }

  List<dynamic> _extractList(dynamic decoded) {
    final unwrapped = _unwrapData(decoded);
    if (unwrapped is List) return unwrapped;
    return const <dynamic>[];
  }

  Map<String, dynamic> _extractItem(dynamic decoded) {
    final unwrapped = _unwrapData(decoded);
    if (unwrapped is Map<String, dynamic>) return unwrapped;
    if (unwrapped is Map) return Map<String, dynamic>.from(unwrapped);
    throw const FormatException('Resposta inválida da API.');
  }

  Map<String, dynamic> _sanitizePayload(Map<String, dynamic> payload) {
    final cleaned = <String, dynamic>{};

    payload.forEach((key, value) {
      if (value == null) return;

      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isEmpty) return;
        cleaned[key] = trimmed;
        return;
      }

      if (value is Iterable) {
        final normalized = value
            .map((item) => item?.toString().trim())
            .whereType<String>()
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
        if (normalized.isEmpty) return;
        cleaned[key] = normalized;
        return;
      }

      cleaned[key] = value;
    });

    return cleaned;
  }

  Future<List<OfficialDocumentRequestModel>> listSchoolRequests(
    String? token, {
    Map<String, String>? filter,
  }) async {
    final uri = _buildUri('', queryParameters: filter);

    try {
      final response = await http.get(uri, headers: _jsonHeaders(token));
      final decoded = _decodeBody(response);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return _extractList(decoded)
            .whereType<Map>()
            .map(
              (item) => OfficialDocumentRequestModel.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList();
      }

      throw Exception(
        _apiMessage(decoded, 'Não foi possível carregar as solicitações.'),
      );
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação ao carregar as solicitações.',
        ),
      );
    }
  }

  Future<OfficialDocumentRequestModel> getSchoolRequestById(
    String requestId,
    String? token,
  ) async {
    final uri = _buildUri('/$requestId');

    try {
      final response = await http.get(uri, headers: _jsonHeaders(token));
      final decoded = _decodeBody(response);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OfficialDocumentRequestModel.fromJson(_extractItem(decoded));
      }

      throw Exception(
        _apiMessage(decoded, 'Não foi possível carregar a solicitação.'),
      );
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação ao carregar a solicitação.',
        ),
      );
    }
  }

  Future<OfficialDocumentRequestModel> createSchoolRequest(
    Map<String, dynamic> payload,
    String? token,
  ) async {
    return _postRequest(
      path: '',
      payload: payload,
      token: token,
      fallbackError: 'Não foi possível criar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> approveRequest(
    String requestId,
    String? token, {
    String? notes,
  }) async {
    return _postRequest(
      path: '/$requestId/approve',
      payload: {
        if (notes != null) 'notes': notes,
      },
      token: token,
      fallbackError: 'Não foi possível aprovar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> rejectRequest(
    String requestId,
    String? token, {
    required String rejectionReason,
  }) async {
    return _postRequest(
      path: '/$requestId/reject',
      payload: {
        'rejectionReason': rejectionReason,
      },
      token: token,
      fallbackError: 'Não foi possível rejeitar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> cancelSchoolRequest(
    String requestId,
    String? token, {
    String? cancellationReason,
  }) async {
    return _postRequest(
      path: '/$requestId/cancel',
      payload: {
        if (cancellationReason != null)
          'cancellationReason': cancellationReason,
      },
      token: token,
      fallbackError: 'Não foi possível cancelar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> updateSchoolRequestStatus(
    String requestId,
    String status,
    String? token, {
    String? notes,
  }) async {
    final uri = _buildUri('/$requestId/status');

    try {
      final response = await http.patch(
        uri,
        headers: _jsonHeaders(token),
        body: jsonEncode(
          _sanitizePayload({
            'status': status,
            if (notes != null) 'notes': notes,
          }),
        ),
      );
      final decoded = _decodeBody(response);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OfficialDocumentRequestModel.fromJson(_extractItem(decoded));
      }

      throw Exception(
        _apiMessage(
          decoded,
          'Não foi possível atualizar o status da solicitação.',
        ),
      );
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação ao atualizar o status da solicitação.',
        ),
      );
    }
  }

  Future<OfficialDocumentRequestModel> _postRequest({
    required String path,
    required Map<String, dynamic> payload,
    required String? token,
    required String fallbackError,
  }) async {
    final uri = _buildUri(path);

    try {
      final response = await http.post(
        uri,
        headers: _jsonHeaders(token),
        body: jsonEncode(_sanitizePayload(payload)),
      );
      final decoded = _decodeBody(response);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OfficialDocumentRequestModel.fromJson(_extractItem(decoded));
      }

      throw Exception(_apiMessage(decoded, fallbackError));
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação com o fluxo de solicitações.',
        ),
      );
    }
  }
}
