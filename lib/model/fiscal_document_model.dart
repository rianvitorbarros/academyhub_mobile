/// Notas fiscais de serviço (NFS-e) das mensalidades.
/// Contrato: school-management-api/docs/fiscal_nfse_api_contract.md
library;

DateTime? _date(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

int _int(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;

String? _str(dynamic value) {
  final text = value?.toString().trim();
  return (text == null || text.isEmpty) ? null : text;
}

Map<String, dynamic> _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

List<dynamic> _list(dynamic value) => value is List ? value : const [];

String _idOf(dynamic value) {
  if (value is Map) return (value['_id'] ?? value['id'] ?? '').toString();
  return (value ?? '').toString();
}

enum FiscalDocumentStatus { processing, issued, rejected, canceled }

FiscalDocumentStatus _status(dynamic value) => switch (value?.toString()) {
      'issued' => FiscalDocumentStatus.issued,
      'rejected' => FiscalDocumentStatus.rejected,
      'canceled' => FiscalDocumentStatus.canceled,
      _ => FiscalDocumentStatus.processing,
    };

extension FiscalDocumentStatusLabel on FiscalDocumentStatus {
  String get label => switch (this) {
        FiscalDocumentStatus.processing => 'Processando',
        FiscalDocumentStatus.issued => 'Emitida',
        FiscalDocumentStatus.rejected => 'Rejeitada',
        FiscalDocumentStatus.canceled => 'Cancelada',
      };
  String get apiValue => name;
}

const fiscalRequesterLabels = {
  'mother': 'Mãe',
  'father': 'Pai',
  'guardian': 'Responsável',
  'student': 'Aluno',
  'school': 'Escola',
  'other': 'Outro',
};

const fiscalChannelLabels = {
  'whatsapp': 'WhatsApp',
  'counter': 'Balcão',
  'email': 'E-mail',
  'app': 'App',
  'phone': 'Telefone',
  'other': 'Outro',
};

class FiscalAddress {
  final String street;
  final String number;
  final String complement;
  final String neighborhood;
  final String city;
  final String state;
  final String zipCode;

  const FiscalAddress({
    this.street = '',
    this.number = '',
    this.complement = '',
    this.neighborhood = '',
    this.city = '',
    this.state = '',
    this.zipCode = '',
  });

  factory FiscalAddress.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalAddress(
      street: json['street']?.toString() ?? '',
      number: json['number']?.toString() ?? '',
      complement: json['complement']?.toString() ?? '',
      neighborhood: json['neighborhood']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      zipCode: json['zipCode']?.toString() ?? '',
    );
  }

  String get oneLine {
    final first = [street, number].where((p) => p.isNotEmpty).join(', ');
    final city0 = [city, state].where((p) => p.isNotEmpty).join('/');
    return [first, neighborhood, city0].where((p) => p.isNotEmpty).join(' · ');
  }
}

/// Quem recebe a nota (tomador): o responsável financeiro ou o próprio aluno.
class FiscalTaker {
  final String type;
  final String? tutorId;
  final String name;
  final String? cpf;
  final String? email;
  final String? phone;
  final String? relationship;
  final FiscalAddress address;

  const FiscalTaker({
    required this.type,
    required this.name,
    this.tutorId,
    this.cpf,
    this.email,
    this.phone,
    this.relationship,
    this.address = const FiscalAddress(),
  });

  factory FiscalTaker.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalTaker(
      type: json['type']?.toString() ?? 'tutor',
      tutorId: _str(json['tutorId']),
      name: json['name']?.toString() ?? '',
      cpf: _str(json['cpf']),
      email: _str(json['email']),
      phone: _str(json['phone']),
      relationship: _str(json['relationship']),
      address: FiscalAddress.fromJson(json['address']),
    );
  }

  /// CPF parcialmente oculto para exibição.
  String? get maskedCpf {
    final digits = (cpf ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length != 11) return cpf;
    return '•••.${digits.substring(3, 6)}.${digits.substring(6, 9)}-••';
  }
}

class FiscalTakerOption {
  final String tutorId;
  final String name;
  final String? relationship;
  final bool isFinancial;

  const FiscalTakerOption({
    required this.tutorId,
    required this.name,
    this.relationship,
    this.isFinancial = false,
  });

  factory FiscalTakerOption.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalTakerOption(
      tutorId: json['tutorId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      relationship: _str(json['relationship']),
      isFinancial: json['isFinancial'] == true,
    );
  }
}

class FiscalIssue {
  final String code;
  final String message;
  final String? field;
  final String? invoiceId;
  final String? fiscalDocumentId;

  const FiscalIssue({
    required this.code,
    required this.message,
    this.field,
    this.invoiceId,
    this.fiscalDocumentId,
  });

  factory FiscalIssue.fromJson(dynamic raw) {
    // Alguns avisos chegam como texto simples.
    if (raw is String) return FiscalIssue(code: 'WARNING', message: raw);
    final json = _map(raw);
    return FiscalIssue(
      code: json['code']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      field: _str(json['field']),
      invoiceId: _str(json['invoiceId']),
      fiscalDocumentId: _str(json['fiscalDocumentId']),
    );
  }
}

class FiscalDraftInvoice {
  final String id;
  final String description;
  final String competence;
  final int amountCents;
  final DateTime? paidAt;
  final String status;

  /// Forma de pagamento declarada "por fora" (pix, cash...), quando houver.
  final String? externalMethod;

  const FiscalDraftInvoice({
    required this.id,
    required this.description,
    required this.competence,
    required this.amountCents,
    this.paidAt,
    this.status = 'paid',
    this.externalMethod,
  });

  bool get paidOutside => externalMethod != null;

  factory FiscalDraftInvoice.fromJson(dynamic raw) {
    final json = _map(raw);
    final external = _map(json['externalPayment']);
    return FiscalDraftInvoice(
      id: json['id']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      competence: json['competence']?.toString() ?? '',
      amountCents: _int(json['amountCents']),
      paidAt: _date(json['paidAt']),
      status: json['status']?.toString() ?? 'paid',
      externalMethod: external.isEmpty ? null : external['method']?.toString(),
    );
  }
}

/// Um item da conferência fiscal mostrada antes de emitir.
class FiscalCheck {
  final String level; // ok | warning | error
  final String label;
  final String detail;

  const FiscalCheck(
      {required this.level, required this.label, this.detail = ''});

  bool get isError => level == 'error';
  bool get isWarning => level == 'warning';

  factory FiscalCheck.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalCheck(
      level: json['level']?.toString() ?? 'ok',
      label: json['label']?.toString() ?? '',
      detail: json['detail']?.toString() ?? '',
    );
  }
}

/// Mês pago antes de a escola usar o sistema: não existe cobrança cadastrada.
/// Entra só na nota (o financeiro não muda).
class FiscalManualItem {
  final String competence; // AAAA-MM
  final String category; // tuition, enrollment, material...
  final int amountCents;
  final DateTime paidAt;
  final String method;
  final String? note;

  const FiscalManualItem({
    required this.competence,
    this.category = 'tuition',
    required this.amountCents,
    required this.paidAt,
    required this.method,
    this.note,
  });

  static const categories = <String, String>{
    'tuition': 'Mensalidade',
    'enrollment': 'Matrícula',
    'material': 'Material didático',
    'other': 'Outro serviço educacional',
  };

  /// Mesmo id que a API usa na prévia ("manual:AAAA-MM:categoria").
  String get id => 'manual:$competence:$category';

  Map<String, dynamic> toJson() => {
        'competence': competence,
        'category': category,
        'amountCents': amountCents,
        'paidAt': DateTime.utc(paidAt.year, paidAt.month, paidAt.day, 15)
            .toIso8601String(),
        'method': method,
        if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
      };
}

/// Pagamento que o responsável fez fora do sistema (Pix direto, dinheiro...).
/// Serve só para a nota: o financeiro do aluno não muda.
class FiscalExternalPayment {
  final String invoiceId;
  final DateTime paidAt;
  final String method; // pix | cash | transfer | card | other
  final int? amountCents;
  final String? note;

  const FiscalExternalPayment({
    required this.invoiceId,
    required this.paidAt,
    required this.method,
    this.amountCents,
    this.note,
  });

  static const methods = <String, String>{
    'pix': 'Pix direto',
    'cash': 'Dinheiro',
    'transfer': 'Transferência',
    'card': 'Cartão',
    'other': 'Outro',
  };

  FiscalExternalPayment copyWith({
    DateTime? paidAt,
    String? method,
    int? amountCents,
    bool clearAmount = false,
    String? note,
  }) =>
      FiscalExternalPayment(
        invoiceId: invoiceId,
        paidAt: paidAt ?? this.paidAt,
        method: method ?? this.method,
        amountCents: clearAmount ? null : (amountCents ?? this.amountCents),
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'invoiceId': invoiceId,
        'paidAt': DateTime.utc(paidAt.year, paidAt.month, paidAt.day, 15)
            .toIso8601String(),
        'method': method,
        if (amountCents != null) 'amountCents': amountCents,
        if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
      };
}

/// Uma nota como ficará, antes de emitir.
class FiscalDraft {
  final List<String> invoiceIds;
  final List<FiscalDraftInvoice> invoices;
  final String competence;
  final int amountCents;
  final int originalAmountCents;
  final int discountCents;
  final int lateFeesCents;
  final String description;

  const FiscalDraft({
    required this.invoiceIds,
    required this.invoices,
    required this.competence,
    required this.amountCents,
    required this.originalAmountCents,
    required this.discountCents,
    required this.lateFeesCents,
    required this.description,
  });

  factory FiscalDraft.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalDraft(
      invoiceIds: _list(json['invoiceIds']).map((e) => e.toString()).toList(),
      invoices:
          _list(json['invoices']).map(FiscalDraftInvoice.fromJson).toList(),
      competence: json['competence']?.toString() ?? '',
      amountCents: _int(json['amountCents']),
      originalAmountCents: _int(json['originalAmountCents']),
      discountCents: _int(json['discountCents']),
      lateFeesCents: _int(json['lateFeesCents']),
      description: json['description']?.toString() ?? '',
    );
  }
}

class FiscalPreview {
  final String environment;
  final String provider;
  final String grouping;
  final String issuerName;
  final String serviceListItem;
  final String series;
  final FiscalTaker? taker;
  final List<FiscalTakerOption> takerOptions;
  final List<FiscalIssue> takerIssues;
  final List<FiscalIssue> warnings;
  final List<FiscalCheck> fiscalChecks;
  final List<FiscalIssue> invoiceIssues;
  final FiscalIssue? schoolIssue;
  final List<FiscalDraft> documents;
  final int totalAmountCents;
  final bool canIssue;

  const FiscalPreview({
    required this.environment,
    required this.provider,
    required this.grouping,
    this.issuerName = '',
    this.serviceListItem = '',
    this.series = '1',
    required this.taker,
    required this.takerOptions,
    required this.takerIssues,
    required this.warnings,
    this.fiscalChecks = const [],
    required this.invoiceIssues,
    required this.schoolIssue,
    required this.documents,
    required this.totalAmountCents,
    required this.canIssue,
  });

  bool get isTestEnvironment =>
      environment != 'production' || provider == 'simulated';

  factory FiscalPreview.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalPreview(
      environment: json['environment']?.toString() ?? 'homologation',
      provider: json['provider']?.toString() ?? 'simulated',
      grouping: json['grouping']?.toString() ?? 'per_invoice',
      issuerName: _map(json['issuer'])['legalName']?.toString() ?? '',
      serviceListItem:
          _map(json['service'])['serviceListItem']?.toString() ?? '',
      series: _map(json['service'])['series']?.toString() ?? '1',
      taker: json['taker'] is Map ? FiscalTaker.fromJson(json['taker']) : null,
      takerOptions:
          _list(json['takerOptions']).map(FiscalTakerOption.fromJson).toList(),
      takerIssues:
          _list(json['takerIssues']).map(FiscalIssue.fromJson).toList(),
      warnings: _list(json['warnings']).map(FiscalIssue.fromJson).toList(),
      fiscalChecks:
          _list(json['fiscalChecks']).map(FiscalCheck.fromJson).toList(),
      invoiceIssues:
          _list(json['invoiceIssues']).map(FiscalIssue.fromJson).toList(),
      schoolIssue: json['schoolIssue'] is Map
          ? FiscalIssue.fromJson(json['schoolIssue'])
          : null,
      documents: _list(json['documents']).map(FiscalDraft.fromJson).toList(),
      totalAmountCents: _int(json['totalAmountCents']),
      canIssue: json['canIssue'] == true,
    );
  }
}

class FiscalEvent {
  final String type;
  final DateTime? at;
  final String? actorName;
  final String? message;

  const FiscalEvent(
      {required this.type, this.at, this.actorName, this.message});

  factory FiscalEvent.fromJson(dynamic raw) {
    final json = _map(raw);
    final actor = json['actor'];
    return FiscalEvent(
      type: json['type']?.toString() ?? '',
      at: _date(json['at']),
      actorName: actor is Map ? _str(actor['fullName']) : null,
      message: _str(json['message']),
    );
  }

  String get label => switch (type) {
        'requested' => 'Pedido registrado',
        'delivery_requested' => 'Envio solicitado',
        'sent_to_provider' => 'Enviada à prefeitura',
        'issued' => 'Autorizada',
        'rejected' => 'Rejeitada',
        'retry_requested' => 'Reenvio solicitado',
        'cancel_requested' => 'Cancelamento pedido',
        'canceled' => 'Cancelada',
        _ => type,
      };
}

class FiscalDocument {
  final String id;
  final String studentId;

  /// Responsável que consta como tomador.
  final String? tutorId;
  final String? studentName;
  final List<String> invoiceIds;
  final FiscalDocumentStatus status;
  final bool active;
  final String environment;
  final String provider;
  final String? number;
  final String? series;
  final String? verificationCode;
  final String? pdfUrl;
  final DateTime? issuedAt;
  final String competence;
  final int amountCents;
  final int discountCents;
  final int lateFeesCents;
  final String description;
  final FiscalTaker? taker;
  final String requesterType;
  final String? requesterName;
  final String channel;
  final String? note;
  final List<String> deliveryChannels;
  final String deliveryStatus;
  final String? rejectionMessage;
  final String? cancellationReason;
  final DateTime? canceledAt;
  final List<FiscalEvent> events;
  final String? createdByName;
  final DateTime? createdAt;

  const FiscalDocument({
    required this.id,
    required this.studentId,
    required this.invoiceIds,
    required this.status,
    required this.environment,
    required this.provider,
    required this.competence,
    required this.amountCents,
    required this.description,
    this.studentName,
    this.tutorId,
    this.active = true,
    this.number,
    this.series,
    this.verificationCode,
    this.pdfUrl,
    this.issuedAt,
    this.discountCents = 0,
    this.lateFeesCents = 0,
    this.taker,
    this.requesterType = 'guardian',
    this.requesterName,
    this.channel = 'counter',
    this.note,
    this.deliveryChannels = const [],
    this.deliveryStatus = 'not_requested',
    this.rejectionMessage,
    this.cancellationReason,
    this.canceledAt,
    this.events = const [],
    this.createdByName,
    this.createdAt,
  });

  bool get isSimulation => provider == 'simulated';

  /// Sem valor fiscal.
  bool get isTest => isSimulation || environment != 'production';

  /// "Mensalidade 11/2026" a partir da competência.
  String get competenceLabel {
    final parts = competence.split('-');
    if (parts.length != 2) return competence;
    return '${parts[1]}/${parts[0]}';
  }

  factory FiscalDocument.fromJson(dynamic raw) {
    final json = _map(raw);
    final student = json['student'];
    final request = _map(json['request']);
    final delivery = _map(json['delivery']);
    final createdBy = json['createdBy'];
    return FiscalDocument(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      studentId: _idOf(student),
      studentName: student is Map ? _str(student['fullName']) : null,
      tutorId: json['tutor'] == null ? null : _idOf(json['tutor']),
      invoiceIds: _list(json['invoices']).map(_idOf).toList(),
      status: _status(json['status']),
      active: json['active'] != false,
      environment: json['environment']?.toString() ?? 'homologation',
      provider: json['provider']?.toString() ?? 'simulated',
      number: _str(json['number']),
      series: _str(json['series']),
      verificationCode: _str(json['verificationCode']),
      pdfUrl: _str(json['pdfUrl']),
      issuedAt: _date(json['issuedAt']),
      competence: json['competence']?.toString() ?? '',
      amountCents: _int(json['amountCents']),
      discountCents: _int(json['discountCents']),
      lateFeesCents: _int(json['lateFeesCents']),
      description: json['description']?.toString() ?? '',
      taker: json['taker'] is Map ? FiscalTaker.fromJson(json['taker']) : null,
      requesterType: request['requesterType']?.toString() ?? 'guardian',
      requesterName: _str(request['requesterName']),
      channel: request['channel']?.toString() ?? 'counter',
      note: _str(request['note']),
      deliveryChannels:
          _list(delivery['channels']).map((e) => e.toString()).toList(),
      deliveryStatus: delivery['status']?.toString() ?? 'not_requested',
      rejectionMessage: _str(_map(json['rejection'])['message']),
      cancellationReason: _str(_map(json['cancellation'])['reason']),
      canceledAt: _date(_map(json['cancellation'])['canceledAt']),
      events: _list(json['events']).map(FiscalEvent.fromJson).toList(),
      createdByName: createdBy is Map ? _str(createdBy['fullName']) : null,
      createdAt: _date(json['createdAt']),
    );
  }
}

/// Resultado de POST /fiscal/documents.
class FiscalIssueResult {
  final List<FiscalDocument> documents;
  final List<String> conflicts;

  const FiscalIssueResult({required this.documents, required this.conflicts});

  factory FiscalIssueResult.fromJson(dynamic raw) {
    final json = _map(raw);
    return FiscalIssueResult(
      documents: _list(json['documents']).map(FiscalDocument.fromJson).toList(),
      conflicts: _list(json['conflicts'])
          .map((item) => _map(_map(item)['error'])['message']?.toString() ?? '')
          .where((message) => message.isNotEmpty)
          .toList(),
    );
  }
}

/// Erro da API com os motivos que impedem a emissão.
class FiscalApiException implements Exception {
  final String message;
  final String? code;
  final List<String> blockingReasons;
  final int statusCode;

  const FiscalApiException(
    this.message, {
    this.code,
    this.blockingReasons = const [],
    this.statusCode = 0,
  });

  @override
  String toString() => message;
}
