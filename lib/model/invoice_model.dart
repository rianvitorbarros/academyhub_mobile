import 'dart:convert';

List<Invoice> invoiceFromJson(String str) =>
    List<Invoice>.from(json.decode(str).map((x) => Invoice.fromJson(x)));

String invoiceToJson(List<Invoice> data) =>
    json.encode(List<dynamic>.from(data.map((x) => x.toJson())));

enum CollectionStatus { collectable, compensationHold }

CollectionStatus _parseCollectionStatus(dynamic v) {
  final s = (v ?? 'collectable').toString();
  if (s == 'compensation_hold') return CollectionStatus.compensationHold;
  return CollectionStatus.collectable;
}

String _collectionStatusToJson(CollectionStatus v) {
  switch (v) {
    case CollectionStatus.compensationHold:
      return 'compensation_hold';
    case CollectionStatus.collectable:
    default:
      return 'collectable';
  }
}

/// ✅ Modelo mínimo da compensação (para o gestor entender e o app renderizar)
class InvoiceCompensation {
  final String id;
  final String reason;
  final String? notes;
  final DateTime createdAt;

  /// Invoice paga por engano (ex: Julho) que compensou a target (ex: Fevereiro)
  final SourceInvoiceMini? sourceInvoice;

  InvoiceCompensation({
    required this.id,
    required this.reason,
    this.notes,
    required this.createdAt,
    this.sourceInvoice,
  });

  factory InvoiceCompensation.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic v) {
      if (v == null) return DateTime.now();
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    return InvoiceCompensation(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      reason: (json['reason'] ?? '').toString(),
      notes: json['notes']?.toString(),
      createdAt: parseDate(json['createdAt'] ?? json['created_at']),
      sourceInvoice: json['source_invoice'] != null &&
              json['source_invoice'] is Map<String, dynamic>
          ? SourceInvoiceMini.fromJson(
              json['source_invoice'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'reason': reason,
      'notes': notes,
      'createdAt': createdAt.toIso8601String(),
      'source_invoice': sourceInvoice?.toJson(),
    };
  }
}

class SourceInvoiceMini {
  final String id;
  final String description;
  final int value; // centavos
  final DateTime? dueDate;
  final DateTime? paidAt;
  final String? status;

  SourceInvoiceMini({
    required this.id,
    required this.description,
    required this.value,
    this.dueDate,
    this.paidAt,
    this.status,
  });

  factory SourceInvoiceMini.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    return SourceInvoiceMini(
      id: (json['_id'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      value: (json['value'] is int)
          ? (json['value'] as int)
          : (json['value'] as num?)?.toInt() ?? 0,
      dueDate: parseDate(json['dueDate']),
      paidAt: parseDate(json['paidAt']),
      status: json['status']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'description': description,
      'value': value,
      'dueDate': dueDate?.toIso8601String(),
      'paidAt': paidAt?.toIso8601String(),
      'status': status,
    };
  }
}

class InvoiceManualPayment {
  final bool enabled;
  final String? method;
  final DateTime? paidAt;
  final int? amount;
  final String? note;
  final String? receiptUrl;
  final String? receiptFileName;
  final String? receiptMimeType;
  final int? receiptSize;
  final String? registeredBy;
  final DateTime? registeredAt;

  /// Preenchidos quando o pagamento foi estornado.
  final DateTime? reversedAt;
  final String? reversalReason;

  InvoiceManualPayment({
    required this.enabled,
    this.method,
    this.paidAt,
    this.amount,
    this.note,
    this.receiptUrl,
    this.receiptFileName,
    this.receiptMimeType,
    this.receiptSize,
    this.registeredBy,
    this.registeredAt,
    this.reversedAt,
    this.reversalReason,
  });

  factory InvoiceManualPayment.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    return InvoiceManualPayment(
      enabled: json['enabled'] == true,
      method: json['method']?.toString(),
      paidAt: parseDate(json['paidAt'] ?? json['paid_at']),
      amount: (json['amount'] is int)
          ? json['amount'] as int
          : (json['amount'] as num?)?.toInt(),
      note: json['note']?.toString(),
      receiptUrl: json['receiptUrl']?.toString(),
      receiptFileName: json['receiptFileName']?.toString(),
      receiptMimeType: json['receiptMimeType']?.toString(),
      receiptSize: (json['receiptSize'] is int)
          ? json['receiptSize'] as int
          : (json['receiptSize'] as num?)?.toInt(),
      registeredBy: (json['registeredBy'] is Map)
          ? json['registeredBy']['_id']?.toString()
          : json['registeredBy']?.toString(),
      registeredAt: parseDate(json['registeredAt']),
      reversedAt: parseDate(json['reversedAt']),
      reversalReason: json['reversalReason']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'method': method,
        'paidAt': paidAt?.toIso8601String(),
        'amount': amount,
        'note': note,
        'receiptUrl': receiptUrl,
        'receiptFileName': receiptFileName,
        'receiptMimeType': receiptMimeType,
        'receiptSize': receiptSize,
        'registeredBy': registeredBy,
        'registeredAt': registeredAt?.toIso8601String(),
        'reversedAt': reversedAt?.toIso8601String(),
        'reversalReason': reversalReason,
      };
}

class InvoiceCancellation {
  final String? reason;
  final String? note;
  final String? requestedBy;
  final DateTime? requestedAt;

  InvoiceCancellation({
    this.reason,
    this.note,
    this.requestedBy,
    this.requestedAt,
  });

  factory InvoiceCancellation.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    return InvoiceCancellation(
      reason: json['reason']?.toString(),
      note: json['note']?.toString(),
      requestedBy: (json['requestedBy'] is Map)
          ? json['requestedBy']['_id']?.toString()
          : json['requestedBy']?.toString(),
      requestedAt: parseDate(json['requestedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'reason': reason,
        'note': note,
        'requestedBy': requestedBy,
        'requestedAt': requestedAt?.toIso8601String(),
      };
}

class InvoiceGatewaySync {
  final String? provider;
  final String? externalId;
  final String? status;
  final String? cancelStatus;
  final String? cancelReason;
  final DateTime? lastSyncAt;
  final String? lastError;

  InvoiceGatewaySync({
    this.provider,
    this.externalId,
    this.status,
    this.cancelStatus,
    this.cancelReason,
    this.lastSyncAt,
    this.lastError,
  });

  factory InvoiceGatewaySync.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    return InvoiceGatewaySync(
      provider: json['provider']?.toString(),
      externalId: json['externalId']?.toString(),
      status: json['status']?.toString(),
      cancelStatus: json['cancelStatus']?.toString(),
      cancelReason: json['cancelReason']?.toString(),
      lastSyncAt: parseDate(json['lastSyncAt']),
      lastError: json['lastError']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'externalId': externalId,
        'status': status,
        'cancelStatus': cancelStatus,
        'cancelReason': cancelReason,
        'lastSyncAt': lastSyncAt?.toIso8601String(),
        'lastError': lastError,
      };
}

class Invoice {
  final String id;
  final InvoiceStudent? student;
  final InvoiceTutor? tutor;
  final String? schoolYear;
  final String? schoolId;
  final String description;

  /// Mês de referência ("AAAA-MM") e tipo. Nulos em faturas antigas; use
  /// invoiceCompetence/invoiceCategory (billing_competence.dart) para ler.
  final String? competence;
  final String? category;
  final int value; // EM CENTAVOS
  final DateTime dueDate;
  final String status;

  /// Data que o backend marca como pago (pode vir null em alguns fluxos)
  final DateTime? paidAt;
  final int? paidAmount;

  // --- CAMPOS DE PAGAMENTO GENÉRICOS ---
  final String? paymentMethod; // 'pix', 'boleto', etc.
  final String? gateway; // 'mercadopago', 'cora'
  final String? externalId; // ID da transação no banco

  // Dados para Boleto (Cora ou MP Boleto)
  final String? boletoUrl; // URL do PDF
  final String? boletoBarcode; // Linha digitável
  final String? boletoDigitableLine; // Linha digitável oficial (47 dígitos)

  // Dados para Pix (Cora ou MP Pix)
  final String? pixCode; // Copia e Cola
  final String? pixQrBase64; // Imagem Base64

  final DateTime? createdAt;
  final DateTime? updatedAt;

  // =========================
  // [NOVO] Controle de cobrança
  // =========================
  final CollectionStatus collectionStatus;
  final InvoiceCompensation? compensation;
  final InvoiceManualPayment? manualPayment;
  final InvoiceCancellation? cancellation;
  final InvoiceGatewaySync? gatewaySync;

  Invoice({
    required this.id,
    this.student,
    this.tutor,
    this.schoolYear,
    this.schoolId,
    required this.description,
    this.competence,
    this.category,
    required this.value,
    required this.dueDate,
    required this.status,
    this.paidAt,
    this.paidAmount,
    this.paymentMethod,
    this.gateway,
    this.externalId,
    this.boletoUrl,
    this.boletoBarcode,
    this.boletoDigitableLine,
    this.pixCode,
    this.pixQrBase64,
    this.createdAt,
    this.updatedAt,
    required this.collectionStatus,
    this.compensation,
    this.manualPayment,
    this.cancellation,
    this.gatewaySync,
  });

  bool get isCompensationHold =>
      collectionStatus == CollectionStatus.compensationHold;

  /// ✅ Resolve o problema: "status == paid" mas sem paidAt vindo do backend.
  /// Estratégia:
  /// - 1) paidAt (se existir)
  /// - 2) updatedAt (normalmente é quando o status virou "paid")
  /// - 3) createdAt (último fallback)
  DateTime? get effectivePaidAt {
    if (status != 'paid') return null;
    return paidAt ?? updatedAt ?? createdAt;
  }

  Invoice copyWith({
    String? id,
    InvoiceStudent? student,
    InvoiceTutor? tutor,
    String? schoolYear,
    String? schoolId,
    String? description,
    String? competence,
    String? category,
    int? value,
    DateTime? dueDate,
    String? status,
    DateTime? paidAt,
    int? paidAmount,
    String? paymentMethod,
    String? gateway,
    String? externalId,
    String? boletoUrl,
    String? boletoBarcode,
    String? boletoDigitableLine,
    String? pixCode,
    String? pixQrBase64,
    DateTime? createdAt,
    DateTime? updatedAt,
    CollectionStatus? collectionStatus,
    InvoiceCompensation? compensation,
    InvoiceManualPayment? manualPayment,
    InvoiceCancellation? cancellation,
    InvoiceGatewaySync? gatewaySync,
  }) {
    return Invoice(
      id: id ?? this.id,
      student: student ?? this.student,
      tutor: tutor ?? this.tutor,
      schoolYear: schoolYear ?? this.schoolYear,
      schoolId: schoolId ?? this.schoolId,
      description: description ?? this.description,
      competence: competence ?? this.competence,
      category: category ?? this.category,
      value: value ?? this.value,
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      paidAt: paidAt ?? this.paidAt,
      paidAmount: paidAmount ?? this.paidAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      gateway: gateway ?? this.gateway,
      externalId: externalId ?? this.externalId,
      boletoUrl: boletoUrl ?? this.boletoUrl,
      boletoBarcode: boletoBarcode ?? this.boletoBarcode,
      boletoDigitableLine: boletoDigitableLine ?? this.boletoDigitableLine,
      pixCode: pixCode ?? this.pixCode,
      pixQrBase64: pixQrBase64 ?? this.pixQrBase64,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,

      // NOVO
      collectionStatus: collectionStatus ?? this.collectionStatus,
      compensation: compensation ?? this.compensation,
      manualPayment: manualPayment ?? this.manualPayment,
      cancellation: cancellation ?? this.cancellation,
      gatewaySync: gatewaySync ?? this.gatewaySync,
    );
  }

  factory Invoice.fromJson(Map<String, dynamic> json) {
    String? extractId(dynamic data) {
      if (data == null) return null;
      if (data is Map) return data['_id']?.toString();
      return data.toString();
    }

    InvoiceStudent? parseStudent(dynamic data) {
      if (data == null) return null;
      if (data is Map<String, dynamic>) return InvoiceStudent.fromJson(data);
      if (data is String) {
        return InvoiceStudent(id: data, fullName: 'Carregando...');
      }
      return null;
    }

    InvoiceTutor? parseTutor(dynamic data) {
      if (data == null) return null;
      if (data is Map<String, dynamic>) return InvoiceTutor.fromJson(data);
      if (data is String) {
        return InvoiceTutor(id: data, fullName: 'Carregando...');
      }
      return null;
    }

    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    // ✅ paidAt pode vir com nomes diferentes dependendo do gateway / versão do backend
    final paidAtParsed = parseDate(json['paidAt']) ??
        parseDate(json['paid_at']) ??
        parseDate(json['paymentDate']) ??
        parseDate(json['payment_date']) ??
        parseDate(json['paid_date']);

    final createdAtParsed =
        parseDate(json['createdAt']) ?? parseDate(json['created_at']);
    final updatedAtParsed =
        parseDate(json['updatedAt']) ?? parseDate(json['updated_at']);

    // [NOVO]
    final cs = _parseCollectionStatus(json['collection_status']);
    final comp = (json['compensation'] != null &&
            json['compensation'] is Map<String, dynamic>)
        ? InvoiceCompensation.fromJson(
            json['compensation'] as Map<String, dynamic>)
        : null;
    final manualPayment = (json['manualPayment'] != null &&
            json['manualPayment'] is Map<String, dynamic>)
        ? InvoiceManualPayment.fromJson(
            json['manualPayment'] as Map<String, dynamic>)
        : null;
    final cancellation = (json['cancellation'] != null &&
            json['cancellation'] is Map<String, dynamic>)
        ? InvoiceCancellation.fromJson(
            json['cancellation'] as Map<String, dynamic>)
        : null;
    final gatewaySync = (json['gatewaySync'] != null &&
            json['gatewaySync'] is Map<String, dynamic>)
        ? InvoiceGatewaySync.fromJson(
            json['gatewaySync'] as Map<String, dynamic>)
        : null;

    return Invoice(
      id: (json['_id'] ?? '').toString(),
      student: parseStudent(json['student']),
      tutor: parseTutor(json['tutor']),
      schoolYear: extractId(json['schoolYear']),
      schoolId: extractId(json['school_id']),
      description: (json['description'] ?? '').toString(),
      competence: json['competence']?.toString(),
      category: json['category']?.toString(),
      value: (json['value'] is int)
          ? (json['value'] as int)
          : (json['value'] as num?)?.toInt() ?? 0,
      dueDate: DateTime.tryParse((json['dueDate'] ?? '').toString()) ??
          DateTime.now(),
      status: (json['status'] ?? 'pending').toString(),
      paidAt: paidAtParsed,
      paidAmount: (json['paidAmount'] is int)
          ? json['paidAmount'] as int
          : (json['paidAmount'] as num?)?.toInt(),

      // --- MAPEAMENTO INTELIGENTE (Backend Novo) ---
      paymentMethod: json['paymentMethod'] ?? json['payment_method'],
      gateway: json['gateway']?.toString(),
      externalId:
          (json['external_id'] ?? json['externalId'] ?? json['mp_payment_id'])
              ?.toString(),

      boletoUrl: (json['boleto_url'] ?? json['mp_ticket_url'])?.toString(),
      boletoBarcode: json['boleto_barcode']?.toString(),
      boletoDigitableLine: json['boleto_digitable_line']?.toString(),
      pixCode: (json['pix_code'] ?? json['mp_pix_copia_e_cola'])?.toString(),
      pixQrBase64:
          (json['pix_qr_base64'] ?? json['mp_pix_qr_base64'])?.toString(),

      createdAt: createdAtParsed,
      updatedAt: updatedAtParsed,

      // NOVO
      collectionStatus: cs,
      compensation: comp,
      manualPayment: manualPayment,
      cancellation: cancellation,
      gatewaySync: gatewaySync,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'student': student?.id,
      'tutor': tutor?.id,
      'school_id': schoolId,
      'description': description,
      'competence': competence,
      'category': category,
      'value': value,
      'dueDate': dueDate.toIso8601String(),
      'status': status,
      'paidAt': paidAt?.toIso8601String(),
      'paidAmount': paidAmount,
      'paymentMethod': paymentMethod,
      'gateway': gateway,
      'external_id': externalId,
      'boleto_url': boletoUrl,
      'boleto_barcode': boletoBarcode,
      'boleto_digitable_line': boletoDigitableLine,
      'pix_code': pixCode,
      'pix_qr_base64': pixQrBase64,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),

      // NOVO (se precisar enviar pra algum lugar)
      'collection_status': _collectionStatusToJson(collectionStatus),
      'compensation': compensation?.toJson(),
      'manualPayment': manualPayment?.toJson(),
      'cancellation': cancellation?.toJson(),
      'gatewaySync': gatewaySync?.toJson(),
    };
  }
}

class InvoiceStudent {
  final String id;
  final String fullName;
  InvoiceStudent({required this.id, required this.fullName});
  factory InvoiceStudent.fromJson(Map<String, dynamic> json) => InvoiceStudent(
        id: (json['_id'] ?? '').toString(),
        fullName: (json['fullName'] ?? 'Aluno').toString(),
      );
}

class InvoiceTutor {
  final String id;
  final String fullName;
  InvoiceTutor({required this.id, required this.fullName});
  factory InvoiceTutor.fromJson(Map<String, dynamic> json) => InvoiceTutor(
        id: (json['_id'] ?? '').toString(),
        fullName: (json['fullName'] ?? 'Responsável').toString(),
      );
}

class GuardianInvoicesResponse {
  final List<Invoice> invoices;
  final GuardianFinancialScoreContext? financialScoreContext;

  const GuardianInvoicesResponse({
    required this.invoices,
    this.financialScoreContext,
  });

  factory GuardianInvoicesResponse.fromJson(Map<String, dynamic> json) {
    final rawInvoices = json['invoices'] as List<dynamic>? ?? const [];
    return GuardianInvoicesResponse(
      invoices: rawInvoices
          .whereType<Map<String, dynamic>>()
          .map(Invoice.fromJson)
          .toList(),
      financialScoreContext:
          json['financialScoreContext'] is Map<String, dynamic>
              ? GuardianFinancialScoreContext.fromJson(
                  json['financialScoreContext'] as Map<String, dynamic>,
                )
              : null,
    );
  }
}

class GuardianFinancialScoreContext {
  final bool available;
  final String ownerStatus;
  final GuardianFinancialScoreOwner? owner;
  final GuardianFinancialScore? score;

  const GuardianFinancialScoreContext({
    required this.available,
    required this.ownerStatus,
    this.owner,
    this.score,
  });

  bool get hasScore => available && score != null;

  factory GuardianFinancialScoreContext.fromJson(Map<String, dynamic> json) {
    return GuardianFinancialScoreContext(
      available: json['available'] == true,
      ownerStatus: (json['ownerStatus'] ?? '').toString(),
      owner: json['owner'] is Map<String, dynamic>
          ? GuardianFinancialScoreOwner.fromJson(
              json['owner'] as Map<String, dynamic>,
            )
          : null,
      score: json['score'] is Map<String, dynamic>
          ? GuardianFinancialScore.fromJson(
              json['score'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

class GuardianFinancialScoreOwner {
  final String tutorId;
  final String fullName;
  final String? relationship;

  const GuardianFinancialScoreOwner({
    required this.tutorId,
    required this.fullName,
    this.relationship,
  });

  factory GuardianFinancialScoreOwner.fromJson(Map<String, dynamic> json) {
    return GuardianFinancialScoreOwner(
      tutorId: (json['tutorId'] ?? '').toString(),
      fullName: (json['fullName'] ?? 'Responsável').toString(),
      relationship: json['relationship']?.toString(),
    );
  }
}

class GuardianFinancialScore {
  final int value;
  final String classification;
  final String status;
  final String confidenceLevel;
  final GuardianFinancialScoreSummary summary;

  const GuardianFinancialScore({
    required this.value,
    required this.classification,
    required this.status,
    required this.confidenceLevel,
    required this.summary,
  });

  factory GuardianFinancialScore.fromJson(Map<String, dynamic> json) {
    return GuardianFinancialScore(
      value: _toScoreInt(json['value'], fallback: 600),
      classification: (json['classification'] ?? 'moderate').toString(),
      status: (json['status'] ?? 'not_calculated').toString(),
      confidenceLevel: (json['confidenceLevel'] ?? 'low').toString(),
      summary: GuardianFinancialScoreSummary.fromJson(
        json['summary'] is Map<String, dynamic>
            ? json['summary'] as Map<String, dynamic>
            : const {},
      ),
    );
  }
}

class GuardianFinancialScoreSummary {
  final int totalInvoices;
  final int paidOnTime;
  final int paidLate;
  final int unpaidOverdue;
  final int consecutiveOnTimePayments;
  final int consecutiveLatePayments;
  final double averageDelayDays;
  final int worstDelayDays;
  final double totalOverdueAmount;
  final DateTime? lastPaymentAt;
  final DateTime? lastCalculatedAt;

  const GuardianFinancialScoreSummary({
    required this.totalInvoices,
    required this.paidOnTime,
    required this.paidLate,
    required this.unpaidOverdue,
    required this.consecutiveOnTimePayments,
    required this.consecutiveLatePayments,
    required this.averageDelayDays,
    required this.worstDelayDays,
    required this.totalOverdueAmount,
    this.lastPaymentAt,
    this.lastCalculatedAt,
  });

  factory GuardianFinancialScoreSummary.fromJson(Map<String, dynamic> json) {
    return GuardianFinancialScoreSummary(
      totalInvoices: _toScoreInt(json['totalInvoices']),
      paidOnTime: _toScoreInt(json['paidOnTime']),
      paidLate: _toScoreInt(json['paidLate']),
      unpaidOverdue: _toScoreInt(json['unpaidOverdue']),
      consecutiveOnTimePayments: _toScoreInt(json['consecutiveOnTimePayments']),
      consecutiveLatePayments: _toScoreInt(json['consecutiveLatePayments']),
      averageDelayDays: _toScoreDouble(json['averageDelayDays']),
      worstDelayDays: _toScoreInt(json['worstDelayDays']),
      totalOverdueAmount: _toScoreDouble(json['totalOverdueAmount']),
      lastPaymentAt: _toScoreDate(json['lastPaymentAt']),
      lastCalculatedAt: _toScoreDate(json['lastCalculatedAt']),
    );
  }
}

int _toScoreInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double _toScoreDouble(dynamic value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

DateTime? _toScoreDate(dynamic value) {
  if (value is DateTime) return value;
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
