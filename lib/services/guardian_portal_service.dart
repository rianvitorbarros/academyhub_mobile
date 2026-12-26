import 'dart:convert';

import 'package:academyhub_mobile/config/api_client.dart';
import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/util/api_error.dart';

/// Conta de um responsável no portal dos pais.
class GuardianPortalAccess {
  final String tutorId;
  final String? accountId;

  /// active, pending, blocked, inactive.
  final String status;
  final bool temporaryActive;
  final DateTime? temporaryExpiresAt;

  const GuardianPortalAccess({
    required this.tutorId,
    this.accountId,
    this.status = 'pending',
    this.temporaryActive = false,
    this.temporaryExpiresAt,
  });

  factory GuardianPortalAccess.fromJson(Map<String, dynamic> json) {
    final temporary = json['temporaryAccess'];
    return GuardianPortalAccess(
      tutorId: json['tutorId']?.toString() ?? '',
      accountId: json['accountId']?.toString(),
      status: json['status']?.toString() ?? 'pending',
      temporaryActive: temporary is Map && temporary['active'] == true,
      temporaryExpiresAt: temporary is Map
          ? DateTime.tryParse(temporary['expiresAt']?.toString() ?? '')
          : null,
    );
  }

  bool get active => status == 'active';

  String get label => switch (status) {
        'active' => 'Portal ativo',
        'blocked' => 'Portal bloqueado',
        'inactive' => 'Portal desativado',
        _ => 'Portal pendente',
      };
}

class GuardianPortalService {
  Map<String, String> _headers(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  Uri _account(String accountId, String path) => Uri.parse(
      '${ApiConfig.apiUrl}/guardian-access-accounts/$accountId/$path');

  /// Acesso de cada responsável do aluno, por id do responsável.
  Future<Map<String, GuardianPortalAccess>> accessesOf(
      String studentId, String token) async {
    final response = await ApiClient.get(
        Uri.parse('${ApiConfig.apiUrl}/students/$studentId/guardian-accesses'),
        headers: _headers(token));
    if (response.statusCode != 200) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível consultar o acesso ao portal.');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return {
      for (final item in (body['accesses'] as List? ?? const []))
        if (item is Map)
          item['tutorId'].toString():
              GuardianPortalAccess.fromJson(Map<String, dynamic>.from(item)),
    };
  }

  /// A senha só é devolvida nesta resposta.
  Future<({String password, DateTime? expiresAt})> createTemporary(
      String accountId, String token) async {
    final response = await ApiClient.post(
        _account(accountId, 'temporary-access'),
        headers: _headers(token));
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível gerar o acesso temporário.');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return (
      password: body['temporaryPassword']?.toString() ?? '',
      expiresAt: DateTime.tryParse(body['expiresAt']?.toString() ?? ''),
    );
  }

  Future<void> revokeTemporary(String accountId, String token) async {
    final response = await ApiClient.post(
        _account(accountId, 'temporary-access/revoke'),
        headers: _headers(token));
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw ApiFailure.fromResponse(
          response, 'Não foi possível revogar o acesso temporário.');
    }
  }
}
