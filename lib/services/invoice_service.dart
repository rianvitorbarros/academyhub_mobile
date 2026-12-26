import 'dart:convert';
import 'dart:typed_data';
import 'package:academyhub_mobile/model/invoice_model.dart';
import 'package:academyhub_mobile/util/api_error.dart';
import 'package:academyhub_mobile/util/billing_competence.dart';
import 'package:academyhub_mobile/util/external_payment_helper.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/services/guardian_session_exception.dart';

class ManualPaymentResult {
  final Invoice invoice;
  final String? message;
  final String? gatewayCancelStatus;
  final bool gatewayWarning;

  ManualPaymentResult({
    required this.invoice,
    this.message,
    this.gatewayCancelStatus,
    required this.gatewayWarning,
  });
}

/// Recusa da API com o código do motivo, para a tela decidir o que oferecer.
class InvoiceApiException implements Exception {
  final String message;
  final String? code;
  final Map<String, dynamic>? details;

  const InvoiceApiException(this.message, {this.code, this.details});

  factory InvoiceApiException.fromResponse(http.Response response,
      {required String fallback}) {
    if (response.statusCode == 403) {
      return const InvoiceApiException(permissionDeniedMessage);
    }
    try {
      final body = jsonDecode(response.body);
      if (body is Map) {
        final details = body['details'];
        return InvoiceApiException(
          body['message']?.toString() ?? fallback,
          code: body['code']?.toString(),
          details: details is Map ? Map<String, dynamic>.from(details) : null,
        );
      }
    } catch (_) {
      // Resposta que não é JSON (ex.: página de erro do servidor).
    }
    return InvoiceApiException(fallback);
  }

  bool get isAlreadyPaid => code == 'COMPETENCE_ALREADY_PAID';
  bool get isAlreadyOpen => code == 'COMPETENCE_ALREADY_OPEN';

  @override
  String toString() => message;
}

class InvoiceService {
  final String _baseUrl = ApiConfig.apiUrl;

  Map<String, String> _getHeaders(String token) {
    return {
      'Content-Type': 'application/json; charset=UTF-8',
      'Authorization': 'Bearer $token',
    };
  }

  Future<Invoice> createInvoice({
    required Map<String, dynamic> invoiceData,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices');
    final headers = _getHeaders(token);
    final body = jsonEncode(invoiceData);

    final response = await http.post(url, headers: headers, body: body);

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return Invoice.fromJson(data);
    } else {
      throw InvoiceApiException.fromResponse(response,
          fallback: 'Não foi possível criar a cobrança. Tente de novo.');
    }
  }

  Future<List<Invoice>> getAllInvoices({
    required String token,
    String? status,
  }) async {
    String queryString = status != null ? '?status=$status' : '';
    final url = Uri.parse('$_baseUrl/invoices$queryString');
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => Invoice.fromJson(json)).toList();
    } else {
      final errorBody = jsonDecode(response.body);
      throw Exception('Falha ao buscar faturas: ${errorBody['message']}');
    }
  }

  Future<List<Invoice>> getInvoicesByStudent({
    required String studentId,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices/student/$studentId');
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => Invoice.fromJson(json)).toList();
    } else {
      throw InvoiceApiException.fromResponse(response,
          fallback: 'Não foi possível buscar as cobranças do aluno.');
    }
  }

  Future<GuardianInvoicesResponse> getGuardianInvoices({
    required String token,
    String? studentId,
  }) async {
    final normalizedStudentId = (studentId ?? '').trim();
    final url = Uri.parse('$_baseUrl/guardian-auth/invoices').replace(
      queryParameters: normalizedStudentId.isEmpty
          ? null
          : {'studentId': normalizedStudentId},
    );
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      final Map<String, dynamic> data = jsonDecode(response.body);
      return GuardianInvoicesResponse.fromJson(data);
    } else {
      String message = 'Falha ao buscar os boletos do responsável.';
      Map<String, dynamic> errorBody = const {};
      try {
        errorBody =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        message = (errorBody['message'] ?? message).toString();
      } catch (_) {}
      final sessionException = guardianSessionExceptionFromResponse(
        statusCode: response.statusCode,
        payload: errorBody,
        fallbackMessage: message,
      );
      if (sessionException != null) {
        throw sessionException;
      }
      throw Exception(message);
    }
  }

  /// Rota: GET /api/invoices/:id
  Future<Invoice> getInvoiceById({
    required String invoiceId,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices/$invoiceId');
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return Invoice.fromJson(data);
    } else {
      throw Exception('Falha ao carregar detalhes da fatura.');
    }
  }

  Future<dynamic> checkMpStatus({
    required String paymentId,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices/mp/$paymentId');
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Falha ao consultar status no MP: ${response.body}');
    }
  }

  // --- Sincronização de Status (Cora/MP) ---
  Future<Map<String, dynamic>> syncPendingInvoices(
      {required String token}) async {
    final url = Uri.parse('$_baseUrl/invoices/sync-pending');
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Falha ao sincronizar: ${response.body}');
    }
  }

  // ✅ NOVO: DEBUG CORA
  // Rota: GET /invoices/debug/cora/:externalId
  Future<Map<String, dynamic>> debugCoraInvoice({
    required String externalId,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices/debug/cora/$externalId');
    final headers = _getHeaders(token);

    final response = await http.get(url, headers: headers);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      String msg = 'Falha ao consultar a Cora.';
      try {
        final body = jsonDecode(response.body);
        msg = body['message'] ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
  }

  // --- Cancelar Fatura ---
  Future<void> cancelInvoice({
    required String invoiceId,
    required String token,
    String? reason,
    String? note,
  }) async {
    final response = await http.put(
      Uri.parse('$_baseUrl/invoices/$invoiceId/cancel'),
      headers: _getHeaders(token),
      body: reason == null
          ? null
          : jsonEncode({
              'reason': reason,
              if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            }),
    );
    if (response.statusCode == 200 || response.statusCode == 204) return;
    throw InvoiceApiException.fromResponse(response,
        fallback: 'Não foi possível cancelar a cobrança.');
  }

  /// Data sem hora: a API grava o dia informado, sem depender de fuso.
  String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<http.Response> _sendExternalPayment(
    String path, {
    required String token,
    required String method,
    required DateTime paidAt,
    required int amount,
    String? note,
    PaymentProofFile? proof,
    Map<String, String> fields = const {},
  }) async {
    final request =
        http.MultipartRequest('POST', Uri.parse('$_baseUrl/invoices/$path'))
          ..headers.addAll({
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          })
          ..fields.addAll({
            'method': method,
            'paidAt': _dateOnly(paidAt),
            'amount': amount.toString(),
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            ...fields,
          });

    if (proof != null && proof.bytes.isNotEmpty) {
      final mimeParts = proof.mimeType.split('/');
      request.files.add(
        http.MultipartFile.fromBytes(
          'receipt',
          proof.bytes,
          filename: proof.name.trim(),
          contentType: mimeParts.length == 2
              ? MediaType(mimeParts[0], mimeParts[1])
              : null,
        ),
      );
    }
    return http.Response.fromStream(await request.send());
  }

  ManualPaymentResult _parsePaymentResult(http.Response response) {
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic> &&
        decoded['invoice'] is Map<String, dynamic>) {
      return ManualPaymentResult(
        invoice: Invoice.fromJson(decoded['invoice'] as Map<String, dynamic>),
        message: decoded['message']?.toString(),
        gatewayCancelStatus: decoded['gatewayCancelStatus']?.toString(),
        gatewayWarning: decoded['gatewayWarning'] != null,
      );
    }
    throw Exception('Retorno inesperado ao registrar pagamento externo.');
  }

  /// Dá baixa em uma cobrança existente e cancela o boleto/Pix no banco.
  Future<ManualPaymentResult> registerManualPayment({
    required String invoiceId,
    required String token,
    required String method,
    required DateTime paidAt,
    required int amount,
    String? note,
    PaymentProofFile? proof,
  }) async {
    final response = await _sendExternalPayment(
      '$invoiceId/manual-payment',
      token: token,
      method: method,
      paidAt: paidAt,
      amount: amount,
      note: note,
      proof: proof,
    );
    if (response.statusCode == 200) return _parsePaymentResult(response);
    throw InvoiceApiException.fromResponse(response,
        fallback: 'Não foi possível registrar o pagamento externo.');
  }

  /// Registra uma cobrança já recebida, sem gerar Pix nem boleto.
  Future<ManualPaymentResult> registerPaidInvoice({
    required String token,
    required String studentId,
    required String tutorId,
    required String competence,
    required String category,
    required int dueDay,
    required String method,
    required DateTime paidAt,
    required int amount,
    String? description,
    String? note,
    PaymentProofFile? proof,
  }) async {
    final response = await _sendExternalPayment(
      'paid',
      token: token,
      method: method,
      paidAt: paidAt,
      amount: amount,
      note: note,
      proof: proof,
      fields: {
        'studentId': studentId,
        'tutorId': tutorId,
        'competence': competence,
        'category': category,
        'dueDay': dueDay.toString(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
      },
    );
    if (response.statusCode == 201) return _parsePaymentResult(response);
    throw InvoiceApiException.fromResponse(response,
        fallback: 'O servidor não confirmou o registro. Tente de novo: se o '
            'pagamento já tiver sido salvo, ele não será duplicado.');
  }

  Future<ManualPaymentResult> reverseManualPayment({
    required String invoiceId,
    required String token,
    required String reason,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/invoices/$invoiceId/manual-payment/reverse'),
      headers: _getHeaders(token),
      body: jsonEncode({'reason': reason}),
    );
    if (response.statusCode == 200) return _parsePaymentResult(response);
    throw InvoiceApiException.fromResponse(response,
        fallback: 'Não foi possível estornar o pagamento.');
  }

  Future<BillingContext> getBillingContext({
    required String studentId,
    required String token,
  }) async {
    final response = await http.get(
      Uri.parse('$_baseUrl/invoices/student/$studentId/billing-context'),
      headers: _getHeaders(token),
    );
    if (response.statusCode == 200) {
      return BillingContext.fromJson(
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
    }
    throw InvoiceApiException.fromResponse(response,
        fallback: 'Não foi possível consultar os anos letivos do aluno.');
  }

  // --- Download do PDF Unificado ---
  Future<Uint8List> downloadBatchPdf({
    required List<String> invoiceIds,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices/batch-print');
    final headers = _getHeaders(token);

    final body = jsonEncode({'invoiceIds': invoiceIds});

    final response = await http.post(url, headers: headers, body: body);

    if (response.statusCode == 200) {
      return response.bodyBytes;
    } else {
      String msg = 'Erro ao gerar PDF.';
      try {
        final err = jsonDecode(response.body);
        msg = err['message'] ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
  }

  Future<Uint8List> downloadGuardianBatchPdf({
    required List<String> invoiceIds,
    required String token,
    String? studentId,
  }) async {
    final url = Uri.parse('$_baseUrl/guardian-auth/invoices/batch-print');
    final headers = _getHeaders(token);
    final body = jsonEncode({
      'invoiceIds': invoiceIds,
      if ((studentId ?? '').trim().isNotEmpty) 'studentId': studentId!.trim(),
    });

    final response = await http.post(url, headers: headers, body: body);

    if (response.statusCode == 200) {
      return response.bodyBytes;
    } else {
      String msg = 'Erro ao gerar o PDF do boleto.';
      Map<String, dynamic> errorBody = const {};
      try {
        errorBody =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        msg = (errorBody['message'] ?? msg).toString();
      } catch (_) {}
      final sessionException = guardianSessionExceptionFromResponse(
        statusCode: response.statusCode,
        payload: errorBody,
        fallbackMessage: msg,
      );
      if (sessionException != null) {
        throw sessionException;
      }
      throw Exception(msg);
    }
  }

  /// Reenvia a cobrança ao responsável e devolve a mensagem do servidor, que
  /// explica o que falta quando o envio não é possível.
  /// Respostas mais comuns do reenvio, com o que fazer em cada uma.
  static const _resendMessages = {
    'NOTIFICATION_QUEUED': 'Cobrança colocada na fila de envio.',
    'NOTIFICATION_SENT': 'Cobrança enviada ao responsável.',
    'ALREADY_QUEUED_OR_SENT_TODAY':
        'Esta cobrança já foi enviada hoje. Tente de novo amanhã.',
    'NOTIFICATION_ALREADY_SENT_SUCCESSFULLY': 'Esta cobrança já foi enviada.',
    'OUTSIDE_NOTIFICATION_WINDOW':
        'Fora do horário de envio configurado pela escola.',
    'HOLD_ACTIVE': 'Esta cobrança está bloqueada para envio no momento.',
    'RECIPIENT_UNRESOLVED':
        'Falta um responsável financeiro. Defina na aba Resumo.',
    'RECIPIENT_PHONE_MISSING':
        'O responsável está sem telefone válido. Corrija na aba Resumo.',
    'BOLETO_UNAVAILABLE': 'Não enviada: esta cobrança não tem boleto nem Pix. '
        'Cancele e gere outra.',
    'NO_CHANNEL_AVAILABLE':
        'Não há telefone nem e-mail para enviar. Corrija o cadastro do '
            'responsável.',
    'WHATSAPP_CHANNEL_DISABLED':
        'O envio por WhatsApp está desligado nas configurações da escola.',
    'WHATSAPP_DISCONNECTED':
        'O WhatsApp da escola está desconectado. Conecte e tente de novo.',
    'TRANSPORT_NOT_CONFIGURED':
        'O WhatsApp da escola não está configurado para envio.',
    'PROVIDER_TEMPORARY_FAILURE':
        'O envio falhou agora. Tente de novo em alguns minutos.',
    'INTERNAL_ERROR': 'Não foi possível reenviar a cobrança. Tente de novo.',
  };

  Future<({bool sent, String message})> resendToGuardian({
    required String invoiceId,
    required String token,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/invoices/$invoiceId/resend'),
      headers: _getHeaders(token),
    );
    Map<String, dynamic> body = const {};
    try {
      body = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(response.bodyBytes)) as Map);
    } catch (_) {
      // Resposta sem JSON: vale a mensagem padrão abaixo.
    }
    final accepted = response.statusCode >= 200 && response.statusCode < 300;
    // A API responde 200 também quando não envia; quem diz é o status.
    final sent = accepted &&
        body['success'] != false &&
        !const {'skipped', 'failed', 'paused', 'cancelled'}
            .contains(body['status']);
    final message = _resendMessages[body['code']] ??
        (body['user_message'] ?? body['message'])?.toString();
    return (
      sent: sent,
      message: message == null || message.trim().isEmpty
          ? (sent
              ? 'Cobrança reenviada ao responsável.'
              : 'Não foi possível reenviar a cobrança. Tente de novo.')
          : message,
    );
  }

  // --- Reenvio de WhatsApp ---
  Future<void> resendWhatsapp({
    required String invoiceId,
    required String token,
  }) async {
    final url = Uri.parse('$_baseUrl/invoices/$invoiceId/resend');
    final headers = _getHeaders(token);

    final response = await http.post(url, headers: headers);

    if (response.statusCode != 200) {
      String msg = 'Erro ao enviar mensagem.';
      try {
        final body = jsonDecode(response.body);
        msg = body['message'] ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
  }
}
