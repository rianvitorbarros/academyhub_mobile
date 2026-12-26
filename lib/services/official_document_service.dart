import 'dart:convert';
import 'dart:typed_data';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class OfficialDocumentService {
  final String _baseUrl = '${ApiConfig.apiUrl}/official-documents';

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

  Map<String, String> _authorizedHeaders(String? token) {
    final normalizedToken = token?.trim();
    if (normalizedToken == null || normalizedToken.isEmpty) {
      throw Exception('Usuário não autenticado.');
    }

    return {
      'Authorization': 'Bearer $normalizedToken',
      'Accept': '*/*',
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

  Map<String, String> _multipartFields(Map<String, dynamic> payload) {
    final cleaned = _sanitizePayload(payload);
    return cleaned.map((key, value) {
      if (value is Map || value is List) {
        return MapEntry(key, jsonEncode(value));
      }
      return MapEntry(key, value.toString());
    });
  }

  String? _extractFileName(String? contentDisposition) {
    if (contentDisposition == null || contentDisposition.trim().isEmpty) {
      return null;
    }

    final utf8Match = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false)
        .firstMatch(contentDisposition);
    if (utf8Match != null) {
      return Uri.decodeComponent(utf8Match.group(1)!);
    }

    final defaultMatch = RegExp(r'filename="?([^";]+)"?', caseSensitive: false)
        .firstMatch(contentDisposition);
    if (defaultMatch != null) {
      return defaultMatch.group(1);
    }

    return null;
  }

  Future<List<OfficialDocumentModel>> listSchoolDocuments(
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
              (item) => OfficialDocumentModel.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList();
      }

      throw Exception(
        _apiMessage(decoded, 'Não foi possível carregar os documentos.'),
      );
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação ao carregar os documentos.',
        ),
      );
    }
  }

  Future<OfficialDocumentModel> getSchoolDocumentById(
    String documentId,
    String? token,
  ) async {
    final uri = _buildUri('/$documentId');

    try {
      final response = await http.get(uri, headers: _jsonHeaders(token));
      final decoded = _decodeBody(response);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OfficialDocumentModel.fromJson(_extractItem(decoded));
      }

      throw Exception(
        _apiMessage(decoded, 'Não foi possível carregar o documento oficial.'),
      );
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação ao carregar o documento oficial.',
        ),
      );
    }
  }

  Future<OfficialDocumentModel> uploadSignedDocument({
    required String? token,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    return _multipartMutation(
      path: '',
      method: 'POST',
      token: token,
      payload: payload,
      fileBytes: fileBytes,
      fileName: fileName,
      fallbackError: 'Não foi possível registrar o PDF assinado.',
    );
  }

  /// Assina no servidor com o certificado A1 da escola e já registra.
  /// É o caminho da versão web (sem o assinador do Windows).
  Future<OfficialDocumentModel> signWithSchoolCertificate({
    required String? token,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    return _multipartMutation(
      path: '/sign-with-school-certificate',
      method: 'POST',
      token: token,
      payload: payload,
      fileBytes: fileBytes,
      fileName: fileName,
      fallbackError:
          'Não foi possível assinar o documento com o certificado da escola.',
    );
  }

  Future<OfficialDocumentModel> replaceDocument({
    required String documentId,
    required String? token,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    return _multipartMutation(
      path: '/$documentId/replace',
      method: 'POST',
      token: token,
      payload: payload,
      fileBytes: fileBytes,
      fileName: fileName,
      fallbackError: 'Não foi possível substituir o documento oficial.',
    );
  }

  Future<OfficialDocumentModel> publishDocument(
    String documentId,
    String? token, {
    required bool isVisibleToGuardian,
    required bool isVisibleToStudent,
    DateTime? publishedAt,
  }) async {
    return _jsonMutation(
      path: '/$documentId/publish',
      method: 'POST',
      token: token,
      payload: {
        'isVisibleToGuardian': isVisibleToGuardian,
        'isVisibleToStudent': isVisibleToStudent,
        if (publishedAt != null) 'publishedAt': publishedAt.toIso8601String(),
      },
      fallbackError: 'Não foi possível publicar o documento.',
    );
  }

  Future<OfficialDocumentModel> updateVisibility(
    String documentId,
    String? token, {
    bool? isVisibleToGuardian,
    bool? isVisibleToStudent,
  }) async {
    return _jsonMutation(
      path: '/$documentId/visibility',
      method: 'PATCH',
      token: token,
      payload: {
        if (isVisibleToGuardian != null)
          'isVisibleToGuardian': isVisibleToGuardian,
        if (isVisibleToStudent != null)
          'isVisibleToStudent': isVisibleToStudent,
      },
      fallbackError: 'Não foi possível atualizar a visibilidade do documento.',
    );
  }

  Future<OfficialDocumentModel> cancelDocument(
    String documentId,
    String? token, {
    String? reason,
  }) async {
    return _jsonMutation(
      path: '/$documentId/cancel',
      method: 'POST',
      token: token,
      payload: {
        if (reason != null) 'reason': reason,
      },
      fallbackError: 'Não foi possível cancelar o documento.',
    );
  }

  Future<OfficialDocumentModel> recordSchoolDownload(
    String documentId,
    String? token,
  ) async {
    return _jsonMutation(
      path: '/$documentId/downloaded',
      method: 'POST',
      token: token,
      payload: const {},
      fallbackError: 'Não foi possível registrar o download do documento.',
    );
  }

  Future<DownloadedOfficialDocumentFile> downloadSchoolFile(
    String documentId,
    String? token,
  ) async {
    final uri = _buildUri('/$documentId/file');

    try {
      final response = await http.get(uri, headers: _authorizedHeaders(token));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return DownloadedOfficialDocumentFile(
          bytes: response.bodyBytes,
          fileName: _extractFileName(
                response.headers['content-disposition'],
              ) ??
              'documento-oficial.pdf',
          mimeType: response.headers['content-type'],
        );
      }

      final decoded = _decodeBody(response);
      throw Exception(
        _apiMessage(decoded, 'Não foi possível baixar o documento oficial.'),
      );
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação ao baixar o documento oficial.',
        ),
      );
    }
  }

  Future<OfficialDocumentModel> _jsonMutation({
    required String path,
    required String method,
    required String? token,
    required Map<String, dynamic> payload,
    required String fallbackError,
  }) async {
    final uri = _buildUri(path);
    final headers = _jsonHeaders(token);
    final body = jsonEncode(_sanitizePayload(payload));

    try {
      late http.Response response;

      switch (method.toUpperCase()) {
        case 'PATCH':
          response = await http.patch(uri, headers: headers, body: body);
          break;
        case 'POST':
        default:
          response = await http.post(uri, headers: headers, body: body);
          break;
      }

      final decoded = _decodeBody(response);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OfficialDocumentModel.fromJson(_extractItem(decoded));
      }

      throw Exception(_apiMessage(decoded, fallbackError));
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação com o fluxo de documentos oficiais.',
        ),
      );
    }
  }

  Future<OfficialDocumentModel> _multipartMutation({
    required String path,
    required String method,
    required String? token,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
    required String fallbackError,
  }) async {
    final uri = _buildUri(path);

    try {
      final request = http.MultipartRequest(method.toUpperCase(), uri);
      request.headers['Authorization'] = _jsonHeaders(token)['Authorization']!;
      request.headers['Accept'] = 'application/json';
      request.fields.addAll(_multipartFields(payload));
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          fileBytes,
          filename: fileName,
          contentType: MediaType('application', 'pdf'),
        ),
      );

      final response = await http.Response.fromStream(await request.send());
      final decoded = _decodeBody(response);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OfficialDocumentModel.fromJson(_extractItem(decoded));
      }

      throw Exception(_apiMessage(decoded, fallbackError));
    } catch (error) {
      throw Exception(
        _friendlyErrorMessage(
          error,
          'Falha na comunicação com o upload de documentos oficiais.',
        ),
      );
    }
  }
}
