import 'dart:convert';
import 'dart:typed_data';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/fiscal_model.dart';
import 'package:http/http.dart' as http;

/// Nota fiscal das mensalidades (rotas /api/fiscal): configuracao,
/// certificado, emissao, PDF e cancelamento.
class FiscalService {
  final String _baseUrl = '${ApiConfig.apiUrl}/fiscal';
  final http.Client _client;

  FiscalService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> _headers(String token) => {
        'Content-Type': 'application/json; charset=UTF-8',
        'Authorization': 'Bearer $token',
      };

  Uri _uri(String path, [Map<String, String?> query = const {}]) {
    final params = Map<String, String>.fromEntries(
      query.entries.where((e) => e.value != null && e.value!.isNotEmpty).map((e) => MapEntry(e.key, e.value!)),
    );
    return Uri.parse('$_baseUrl$path').replace(queryParameters: params.isEmpty ? null : params);
  }

  dynamic _decode(http.Response response) {
    dynamic body;
    try {
      body = response.body.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      body = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    final map = body is Map ? body : const {};
    final reasons = (map['blockingReasons'] as List?)?.map((e) => '$e').where((e) => e.isNotEmpty).toList() ?? const <String>[];
    throw FiscalApiException(
      (map['message'] ?? 'Não foi possível concluir (HTTP ${response.statusCode}).').toString(),
      code: map['code']?.toString(),
      reasons: reasons,
    );
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on FiscalApiException {
      rethrow;
    } catch (_) {
      throw const FiscalApiException('Sem conexão com o servidor. Confira a internet e tente de novo.');
    }
  }

  // ── Configuracao ──

  Future<FiscalConfig> getConfig(String token) => _guard(() async {
        final r = await _client.get(_uri('/config'), headers: _headers(token));
        return FiscalConfig.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  Future<FiscalConfig> updateConfig(String token, Map<String, dynamic> changes) => _guard(() async {
        final r = await _client.patch(_uri('/config'), headers: _headers(token), body: jsonEncode(changes));
        return FiscalConfig.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  Future<FiscalConfig> uploadCertificate(String token, {required Uint8List pfx, required String password}) =>
      _guard(() async {
        final r = await _client.put(
          _uri('/config/certificate'),
          headers: _headers(token),
          body: jsonEncode({'pfxBase64': base64Encode(pfx), 'password': password}),
        );
        return FiscalConfig.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  Future<FiscalConfig> removeCertificate(String token) => _guard(() async {
        final r = await _client.delete(_uri('/config/certificate'), headers: _headers(token));
        return FiscalConfig.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  Future<FiscalConnectionCheck> checkConnection(String token) => _guard(() async {
        final r = await _client.post(_uri('/config/check-connection'), headers: _headers(token));
        return FiscalConnectionCheck.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  // ── Notas ──

  Future<FiscalPreview> preview(String token, {required String studentId, required List<String> invoiceIds}) =>
      _guard(() async {
        final r = await _client.post(
          _uri('/documents/preview'),
          headers: _headers(token),
          body: jsonEncode({'studentId': studentId, 'invoiceIds': invoiceIds, 'grouping': 'per_invoice'}),
        );
        return FiscalPreview.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  /// Emite e devolve as notas criadas (uma por cobranca).
  Future<List<FiscalDocument>> issue(String token, {required String studentId, required List<String> invoiceIds}) =>
      _guard(() async {
        final r = await _client.post(
          _uri('/documents'),
          headers: _headers(token),
          body: jsonEncode({
            'studentId': studentId,
            'invoiceIds': invoiceIds,
            'grouping': 'per_invoice',
            'request': {'requesterType': 'school', 'channel': 'app'},
          }),
        );
        final body = Map<String, dynamic>.from(_decode(r));
        final docs = (body['documents'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => FiscalDocument.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        final conflicts = (body['conflicts'] as List? ?? const []).whereType<Map>().toList();
        if (docs.isEmpty && conflicts.isNotEmpty) {
          final error = Map<String, dynamic>.from(conflicts.first['error'] as Map? ?? const {});
          throw FiscalApiException((error['message'] ?? 'Esta cobrança já tem nota.').toString(), code: error['code']?.toString());
        }
        return docs;
      });

  Future<List<FiscalDocument>> list(String token, {String? studentId, String? invoiceId, int limit = 50}) =>
      _guard(() async {
        final r = await _client.get(
          _uri('/documents', {'studentId': studentId, 'invoiceId': invoiceId, 'limit': '$limit'}),
          headers: _headers(token),
        );
        final body = Map<String, dynamic>.from(_decode(r));
        return (body['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => FiscalDocument.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<FiscalDocument> getById(String token, String id) => _guard(() async {
        final r = await _client.get(_uri('/documents/$id'), headers: _headers(token));
        return FiscalDocument.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  Future<Uint8List> downloadPdf(String token, String id) => _guard(() async {
        final r = await _client.get(_uri('/documents/$id/pdf'), headers: {'Authorization': 'Bearer $token'});
        if (r.statusCode != 200) _decode(r);
        return r.bodyBytes;
      });

  Future<FiscalDocument> cancel(String token, String id, {required String reason, int reasonCode = 9}) =>
      _guard(() async {
        final r = await _client.post(
          _uri('/documents/$id/cancel'),
          headers: _headers(token),
          body: jsonEncode({'reason': reason, 'reasonCode': reasonCode}),
        );
        return FiscalDocument.fromJson(Map<String, dynamic>.from(_decode(r)));
      });

  Future<FiscalDocument> retry(String token, String id) => _guard(() async {
        final r = await _client.post(_uri('/documents/$id/retry'), headers: _headers(token));
        return FiscalDocument.fromJson(Map<String, dynamic>.from(_decode(r)));
      });
}
