import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const permissionDeniedMessage =
    'Seu perfil não tem permissão para fazer isso. Fale com a direção da escola.';
const _offlineMessage =
    'Sem resposta do servidor. Confira a internet e tente de novo.';

/// Recusa da API com a mensagem que ela deu e o código HTTP.
class ApiFailure implements Exception {
  final String message;
  final int statusCode;
  final String? code;

  const ApiFailure(this.message, {this.statusCode = 0, this.code});

  factory ApiFailure.fromResponse(http.Response response, String fallback) {
    if (response.statusCode == 403) {
      return const ApiFailure(permissionDeniedMessage, statusCode: 403);
    }
    String? message;
    String? code;
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map) {
        // "Erro ao atualizar aluno" com o motivo de verdade em `error`.
        final details = [body['message'], body['error']]
            .whereType<String>()
            .map((text) => text.trim())
            .where((text) => text.isNotEmpty)
            .toSet();
        if (details.isNotEmpty) message = details.join(': ');
        code = body['code']?.toString();
      }
    } on FormatException {
      // Página de erro do servidor, não JSON.
    }
    return ApiFailure(message ?? fallback,
        statusCode: response.statusCode, code: code);
  }

  @override
  String toString() => message;
}

/// Texto de um erro para mostrar na tela.
String friendlyError(Object error) {
  if (error is TimeoutException || error is http.ClientException) {
    return _offlineMessage;
  }
  final text =
      error.toString().replaceAll(RegExp(r'(Exception|Error): '), '').trim();
  if (text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('ClientException') ||
      text.contains('Failed to fetch') ||
      text.contains('Connection refused') ||
      text.contains('XMLHttpRequest')) {
    return _offlineMessage;
  }
  if (text.isEmpty ||
      text.contains("is not a subtype of") ||
      text.contains('<!DOCTYPE')) {
    return 'O servidor respondeu de um jeito inesperado. Tente de novo em alguns '
        'instantes.';
  }
  return text;
}
