import 'package:academyhub_mobile/util/api_error.dart';
import 'dart:typed_data';
import 'dart:convert';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/fiscal_document_model.dart';
import 'package:http/http.dart' as http;

/// NFS-e das mensalidades do aluno (rotas /api/fiscal), usada na ficha.
///
/// A área fiscal do app usa o FiscalService e o fiscal_model; esta classe usa o
/// fiscal_document_model, com pagamentos por fora e meses antes do sistema.
class StudentFiscalService {
  StudentFiscalService({http.Client? client}) : _client = client;

  final http.Client? _client;

  String get _baseUrl => '${ApiConfig.apiUrl}/fiscal';

  Future<http.Response> _send(
    String method,
    Uri uri,
    Map<String, String> headers, [
    Object? body,
  ]) {
    final client = _client;
    final encoded = body == null ? null : jsonEncode(body);
    switch (method) {
      case 'POST':
        return client != null
            ? client.post(uri, headers: headers, body: encoded)
            : http.post(uri, headers: headers, body: encoded);
      case 'PATCH':
        return client != null
            ? client.patch(uri, headers: headers, body: encoded)
            : http.patch(uri, headers: headers, body: encoded);
      case 'PUT':
        return client != null
            ? client.put(uri, headers: headers, body: encoded)
            : http.put(uri, headers: headers, body: encoded);
      case 'DELETE':
        return client != null
            ? client.delete(uri, headers: headers, body: encoded)
            : http.delete(uri, headers: headers, body: encoded);
      default:
        return client != null
            ? client.get(uri, headers: headers)
            : http.get(uri, headers: headers);
    }
  }

  Map<String, String> _headers(String? token) {
    final normalized = token?.trim();
    if (normalized == null || normalized.isEmpty) {
      throw const FiscalApiException('Usuário não autenticado.');
    }
    return {
      'Authorization': 'Bearer $normalized',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Uri _uri(String path, [Map<String, String?> query = const {}]) {
    final filtered = <String, String>{
      for (final entry in query.entries)
        if ((entry.value ?? '').trim().isNotEmpty)
          entry.key: entry.value!.trim(),
    };
    return Uri.parse('$_baseUrl$path')
        .replace(queryParameters: filtered.isEmpty ? null : filtered);
  }

  dynamic _decode(http.Response response) {
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (text.trim().isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  dynamic _handle(http.Response response, String fallback) {
    final decoded = _decode(response);
    if (response.statusCode >= 200 && response.statusCode < 300) return decoded;
    final map = decoded is Map ? decoded : const {};
    if (response.statusCode == 403) {
      throw const FiscalApiException(permissionDeniedMessage, statusCode: 403);
    }
    final message = map['message']?.toString().trim();
    throw FiscalApiException(
      (message == null || message.isEmpty) ? fallback : message,
      code: map['code']?.toString(),
      blockingReasons: map['blockingReasons'] is List
          ? (map['blockingReasons'] as List).map((e) => e.toString()).toList()
          : const [],
      statusCode: response.statusCode,
    );
  }

  Future<T> _guard<T>(Future<T> Function() run, String fallback) async {
    try {
      return await run();
    } on FiscalApiException {
      rethrow;
    } catch (_) {
      throw FiscalApiException(fallback);
    }
  }

  Map<String, dynamic> _selection({
    required String studentId,
    required List<String> invoiceIds,
    required String grouping,
    String? takerTutorId,
    List<FiscalExternalPayment> externalPayments = const [],
    List<FiscalManualItem> manualItems = const [],
  }) =>
      {
        'studentId': studentId,
        'invoiceIds': invoiceIds,
        'grouping': grouping,
        if (takerTutorId != null && takerTutorId.isNotEmpty)
          'takerTutorId': takerTutorId,
        if (externalPayments.isNotEmpty)
          'externalPayments': externalPayments.map((e) => e.toJson()).toList(),
        if (manualItems.isNotEmpty)
          'manualItems': manualItems.map((e) => e.toJson()).toList(),
      };

  Future<FiscalPreview> preview({
    required String? token,
    required String studentId,
    required List<String> invoiceIds,
    String grouping = 'per_invoice',
    String? takerTutorId,
    List<FiscalExternalPayment> externalPayments = const [],
    List<FiscalManualItem> manualItems = const [],
  }) =>
      _guard(() async {
        final response = await _send(
          'POST',
          _uri('/documents/preview'),
          _headers(token),
          _selection(
            studentId: studentId,
            invoiceIds: invoiceIds,
            grouping: grouping,
            takerTutorId: takerTutorId,
            externalPayments: externalPayments,
            manualItems: manualItems,
          ),
        );
        return FiscalPreview.fromJson(
          _handle(response, 'Não foi possível montar a prévia da nota.'),
        );
      }, 'Não foi possível montar a prévia da nota.');

  /// PDF da prévia (modelo DANFSe com a tarja PRÉVIA), antes de emitir.
  Future<Uint8List> previewPdf({
    required String? token,
    required String studentId,
    required List<String> invoiceIds,
    String grouping = 'per_invoice',
    String? takerTutorId,
    List<FiscalExternalPayment> externalPayments = const [],
    List<FiscalManualItem> manualItems = const [],
    int documentIndex = 0,
  }) =>
      _guard(() async {
        final headers = {..._headers(token), 'Accept': 'application/pdf'};
        final response = await _send(
          'POST',
          _uri('/documents/preview-pdf'),
          headers,
          {
            ..._selection(
              studentId: studentId,
              invoiceIds: invoiceIds,
              grouping: grouping,
              takerTutorId: takerTutorId,
              externalPayments: externalPayments,
              manualItems: manualItems,
            ),
            'documentIndex': documentIndex,
          },
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response.bodyBytes;
        }
        _handle(response, 'Não foi possível gerar a prévia em PDF.');
        throw const FiscalApiException('Não foi possível gerar a prévia em PDF.');
      }, 'Não foi possível gerar a prévia em PDF.');

  Future<FiscalIssueResult> issue({
    required String? token,
    required String studentId,
    required List<String> invoiceIds,
    String grouping = 'per_invoice',
    String? takerTutorId,
    List<FiscalExternalPayment> externalPayments = const [],
    List<FiscalManualItem> manualItems = const [],
    required String requesterType,
    String? requesterName,
    required String channel,
    String? note,
    List<String> deliveryChannels = const [],
  }) =>
      _guard(() async {
        final response = await _send(
          'POST',
          _uri('/documents'),
          _headers(token),
          {
            ..._selection(
              studentId: studentId,
              invoiceIds: invoiceIds,
              grouping: grouping,
              takerTutorId: takerTutorId,
              externalPayments: externalPayments,
              manualItems: manualItems,
            ),
            'request': {
              'requesterType': requesterType,
              if ((requesterName ?? '').trim().isNotEmpty)
                'requesterName': requesterName!.trim(),
              'channel': channel,
              if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
            },
            'delivery': {'channels': deliveryChannels},
          },
        );
        return FiscalIssueResult.fromJson(
          _handle(response, 'Não foi possível emitir a nota fiscal.'),
        );
      }, 'Não foi possível emitir a nota fiscal.');

  Future<List<FiscalDocument>> listByStudent({
    required String? token,
    required String studentId,
    String? year,
  }) =>
      _guard(() async {
        final response = await _send(
          'GET',
          _uri('/documents',
              {'studentId': studentId, 'year': year, 'limit': '200'}),
          _headers(token),
        );
        final decoded =
            _handle(response, 'Não foi possível carregar as notas fiscais.');
        final items = decoded is Map ? decoded['items'] : decoded;
        return items is List
            ? items.map(FiscalDocument.fromJson).toList()
            : <FiscalDocument>[];
      }, 'Não foi possível carregar as notas fiscais.');

  Future<FiscalDocument> getById(
          {required String? token, required String id}) =>
      _guard(() async {
        final response =
            await _send('GET', _uri('/documents/$id'), _headers(token));
        return FiscalDocument.fromJson(
          _handle(response, 'Não foi possível abrir a nota fiscal.'),
        );
      }, 'Não foi possível abrir a nota fiscal.');

  /// PDF da nota (DANFSe) gerado pela API para notas do Emissor Nacional.
  Future<Uint8List> getPdf({required String? token, required String id}) =>
      _guard(() async {
        final headers = {..._headers(token), 'Accept': 'application/pdf'};
        final response =
            await _send('GET', _uri('/documents/$id/pdf'), headers);
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response.bodyBytes;
        }
        _handle(response, 'Não foi possível baixar o PDF da nota.');
        throw const FiscalApiException('Não foi possível baixar o PDF da nota.');
      }, 'Não foi possível baixar o PDF da nota.');

  Future<String> getXml({required String? token, required String id}) =>
      _guard(() async {
        final headers = {..._headers(token), 'Accept': 'application/xml'};
        final response =
            await _send('GET', _uri('/documents/$id/xml'), headers);
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return utf8.decode(response.bodyBytes);
        }
        _handle(response, 'Não foi possível baixar o XML.');
        return '';
      }, 'Não foi possível baixar o XML.');

  Future<FiscalDocument> cancel({
    required String? token,
    required String id,
    required String reason,
    int reasonCode = 9,
  }) =>
      _guard(() async {
        final response = await _send(
          'POST',
          _uri('/documents/$id/cancel'),
          _headers(token),
          {'reason': reason.trim(), 'reasonCode': reasonCode},
        );
        return FiscalDocument.fromJson(
          _handle(response, 'Não foi possível cancelar a nota.'),
        );
      }, 'Não foi possível cancelar a nota.');

  Future<FiscalDocument> retry({required String? token, required String id}) =>
      _guard(() async {
        final response = await _send(
          'POST',
          _uri('/documents/$id/retry'),
          _headers(token),
          const {},
        );
        return FiscalDocument.fromJson(
          _handle(response, 'Não foi possível reenviar a nota.'),
        );
      }, 'Não foi possível reenviar a nota.');
}

/// Quem pode emitir / cancelar, espelhando fiscalPermission.util.js da API.
class FiscalPermissions {
  static const _manageRoles = {
    'admin',
    'coordenador',
    'coordenacao',
    'gestor',
    'diretor',
    'direcao',
  };
  static const _issueRoles = {
    ..._manageRoles,
    'staff',
    'secretaria',
    'secretario',
    'financeiro',
  };

  static String _norm(String role) => role
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[ãâá]'), 'a')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp('[éê]'), 'e')
      .replaceAll(RegExp('[õóô]'), 'o');

  static bool canIssue(List<String> roles) =>
      roles.map(_norm).any(_issueRoles.contains);

  static bool canManage(List<String> roles) =>
      roles.map(_norm).any(_manageRoles.contains);
}
