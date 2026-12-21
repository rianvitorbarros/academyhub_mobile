// Nota fiscal de servico (NFS-e) das mensalidades: modelos das rotas /api/fiscal.

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

class FiscalReadinessItem {
  final String key;
  final String label;
  final bool done;

  const FiscalReadinessItem({required this.key, required this.label, required this.done});

  factory FiscalReadinessItem.fromJson(Map<String, dynamic> json) => FiscalReadinessItem(
        key: _str(json['key']) ?? '',
        label: _str(json['label']) ?? '',
        done: json['done'] == true,
      );
}

class FiscalCertificateInfo {
  final String? subject;
  final String? taxId;
  final DateTime? validUntil;
  final DateTime? uploadedAt;
  final bool matchesSchoolCnpj;

  const FiscalCertificateInfo({
    this.subject,
    this.taxId,
    this.validUntil,
    this.uploadedAt,
    this.matchesSchoolCnpj = true,
  });

  bool get isExpired => validUntil != null && validUntil!.isBefore(DateTime.now());

  /// Nome do titular sem o CNPJ do final ("ESCOLA LTDA:11222333000181").
  String get holderName => (subject ?? '').replaceFirst(RegExp(r':\d{14}$'), '');

  factory FiscalCertificateInfo.fromJson(Map<String, dynamic> json) => FiscalCertificateInfo(
        subject: _str(json['subject']),
        taxId: _str(json['taxId']),
        validUntil: _date(json['validUntil']),
        uploadedAt: _date(json['uploadedAt']),
        matchesSchoolCnpj: json['matchesSchoolCnpj'] != false,
      );
}

class FiscalConfig {
  final String? legalName;
  final String? cnpj;
  final String? municipalRegistration;
  final String? ibgeCityCode;
  final String environment; // homologation | production
  final String provider; // simulated | national
  final String? taxRegime;
  final String? nationalTaxCode;
  final String? nbsCode;
  final double? issRate;
  final bool issWithheld;
  final String series;
  final int? nextNumber;
  final String? descriptionTemplate;
  final FiscalCertificateInfo? certificate;
  final List<FiscalReadinessItem> readiness;
  final bool canIssueProduction;
  final bool canIssueNationalTest;
  final List<String> nationalMissing;

  const FiscalConfig({
    this.legalName,
    this.cnpj,
    this.municipalRegistration,
    this.ibgeCityCode,
    this.environment = 'homologation',
    this.provider = 'simulated',
    this.taxRegime,
    this.nationalTaxCode,
    this.nbsCode,
    this.issRate,
    this.issWithheld = false,
    this.series = '1',
    this.nextNumber,
    this.descriptionTemplate,
    this.certificate,
    this.readiness = const [],
    this.canIssueProduction = false,
    this.canIssueNationalTest = false,
    this.nationalMissing = const [],
  });

  bool get isProduction => environment == 'production';
  bool get isNational => provider == 'national';
  int get doneCount => readiness.where((i) => i.done).length;

  factory FiscalConfig.fromJson(Map<String, dynamic> json) {
    final issuer = _map(json['issuer']);
    final taxation = _map(json['taxation']);
    final numbering = _map(json['numbering']);
    final readiness = _map(json['readiness']);
    final cert = json['certificate'];
    return FiscalConfig(
      legalName: _str(issuer['legalName']),
      cnpj: _str(issuer['cnpj']),
      municipalRegistration: _str(issuer['municipalRegistration']),
      ibgeCityCode: _str(issuer['ibgeCityCode']),
      environment: _str(json['environment']) ?? 'homologation',
      provider: _str(json['provider']) ?? 'simulated',
      taxRegime: _str(taxation['taxRegime']),
      nationalTaxCode: _str(taxation['nationalTaxCode']),
      nbsCode: _str(taxation['nbsCode']),
      issRate: taxation['issRate'] is num ? (taxation['issRate'] as num).toDouble() : null,
      issWithheld: taxation['issWithheld'] == true,
      series: _str(numbering['series']) ?? '1',
      nextNumber: numbering['nextNumber'] is num ? (numbering['nextNumber'] as num).toInt() : null,
      descriptionTemplate: _str(json['descriptionTemplate']),
      certificate: cert is Map ? FiscalCertificateInfo.fromJson(Map<String, dynamic>.from(cert)) : null,
      readiness: _list(readiness['items']).map(FiscalReadinessItem.fromJson).toList(),
      canIssueProduction: readiness['canIssueProduction'] == true,
      canIssueNationalTest: readiness['canIssueNationalTest'] == true,
      nationalMissing: (readiness['nationalMissing'] as List?)?.map((e) => '$e').toList() ?? const [],
    );
  }
}

class FiscalConnectionCheck {
  final bool ok;
  final String environment;
  final bool? cityAgreement;
  final String? errorMessage;

  const FiscalConnectionCheck({required this.ok, required this.environment, this.cityAgreement, this.errorMessage});

  factory FiscalConnectionCheck.fromJson(Map<String, dynamic> json) => FiscalConnectionCheck(
        ok: json['ok'] == true,
        environment: _str(json['environment']) ?? 'homologation',
        cityAgreement: json['cityAgreement'] is bool ? json['cityAgreement'] as bool : null,
        errorMessage: _str(_map(json['error'])['message']),
      );
}

class FiscalIssue {
  final String code;
  final String message;
  final String? fiscalDocumentId;

  const FiscalIssue({required this.code, required this.message, this.fiscalDocumentId});

  factory FiscalIssue.fromJson(Map<String, dynamic> json) => FiscalIssue(
        code: _str(json['code']) ?? '',
        message: _str(json['message']) ?? '',
        fiscalDocumentId: _str(json['fiscalDocumentId']),
      );
}

class FiscalDraft {
  final int amountCents;
  final int discountCents;
  final int lateFeesCents;
  final String competence;
  final String description;

  const FiscalDraft({
    required this.amountCents,
    required this.discountCents,
    required this.lateFeesCents,
    required this.competence,
    required this.description,
  });

  factory FiscalDraft.fromJson(Map<String, dynamic> json) => FiscalDraft(
        amountCents: _int(json['amountCents']),
        discountCents: _int(json['discountCents']),
        lateFeesCents: _int(json['lateFeesCents']),
        competence: _str(json['competence']) ?? '',
        description: _str(json['description']) ?? '',
      );
}

class FiscalPreview {
  final String environment;
  final String provider;
  final String? takerName;
  final String? takerCpf;
  final String? takerEmail;
  final String? takerRelationship;
  final List<FiscalIssue> takerIssues;
  final List<FiscalIssue> invoiceIssues;
  final List<FiscalIssue> warnings;
  final FiscalIssue? schoolIssue;
  final List<FiscalDraft> documents;
  final int totalAmountCents;
  final bool canIssue;

  const FiscalPreview({
    required this.environment,
    required this.provider,
    this.takerName,
    this.takerCpf,
    this.takerEmail,
    this.takerRelationship,
    this.takerIssues = const [],
    this.invoiceIssues = const [],
    this.warnings = const [],
    this.schoolIssue,
    this.documents = const [],
    this.totalAmountCents = 0,
    this.canIssue = false,
  });

  bool get isProduction => environment == 'production';
  bool get isSimulation => provider == 'simulated';

  /// Nota ja existente para a cobranca (emitida ou em andamento).
  String? get existingDocumentId =>
      invoiceIssues.where((i) => i.code == 'INVOICE_ALREADY_HAS_DOCUMENT').map((i) => i.fiscalDocumentId).firstWhere(
            (id) => id != null,
            orElse: () => null,
          );

  factory FiscalPreview.fromJson(Map<String, dynamic> json) {
    final taker = _map(json['taker']);
    final school = json['schoolIssue'];
    return FiscalPreview(
      environment: _str(json['environment']) ?? 'homologation',
      provider: _str(json['provider']) ?? 'simulated',
      takerName: _str(taker['name']),
      takerCpf: _str(taker['cpf']),
      takerEmail: _str(taker['email']),
      takerRelationship: _str(taker['relationship']),
      takerIssues: _list(json['takerIssues']).map(FiscalIssue.fromJson).toList(),
      invoiceIssues: _list(json['invoiceIssues']).map(FiscalIssue.fromJson).toList(),
      warnings: _list(json['warnings']).map(FiscalIssue.fromJson).toList(),
      schoolIssue: school is Map ? FiscalIssue.fromJson(Map<String, dynamic>.from(school)) : null,
      documents: _list(json['documents']).map(FiscalDraft.fromJson).toList(),
      totalAmountCents: _int(json['totalAmountCents']),
      canIssue: json['canIssue'] == true,
    );
  }
}

class FiscalDocument {
  final String id;
  final String status; // processing | issued | rejected | canceled
  final String environment;
  final String provider;
  final String? number;
  final String? accessKey;
  final String? studentName;
  final String? takerName;
  final int amountCents;
  final String competence;
  final String description;
  final DateTime? issuedAt;
  final DateTime? createdAt;
  final String? rejectionMessage;
  final String? cancelReason;

  const FiscalDocument({
    required this.id,
    required this.status,
    required this.environment,
    required this.provider,
    this.number,
    this.accessKey,
    this.studentName,
    this.takerName,
    this.amountCents = 0,
    this.competence = '',
    this.description = '',
    this.issuedAt,
    this.createdAt,
    this.rejectionMessage,
    this.cancelReason,
  });

  bool get isIssued => status == 'issued';
  bool get isProcessing => status == 'processing';
  bool get isRejected => status == 'rejected';
  bool get isCanceled => status == 'canceled';
  bool get isSimulation => provider == 'simulated';
  bool get isTestEnvironment => environment != 'production';
  bool get hasPdf => provider == 'national' && (isIssued || isCanceled);

  factory FiscalDocument.fromJson(Map<String, dynamic> json) {
    final student = json['student'];
    return FiscalDocument(
      id: _str(json['id']) ?? _str(json['_id']) ?? '',
      status: _str(json['status']) ?? 'processing',
      environment: _str(json['environment']) ?? 'homologation',
      provider: _str(json['provider']) ?? 'simulated',
      number: _str(json['number']),
      accessKey: _str(json['accessKey']),
      studentName: student is Map ? _str(student['fullName']) : null,
      takerName: _str(_map(json['taker'])['name']),
      amountCents: _int(json['amountCents']),
      competence: _str(json['competence']) ?? '',
      description: _str(json['description']) ?? '',
      issuedAt: _date(json['issuedAt']),
      createdAt: _date(json['createdAt']),
      rejectionMessage: _str(_map(json['rejection'])['message']),
      cancelReason: _str(_map(json['cancellation'])['reason']),
    );
  }
}

class FiscalApiException implements Exception {
  final String message;
  final String? code;
  final List<String> reasons;

  const FiscalApiException(this.message, {this.code, this.reasons = const []});

  @override
  String toString() => message;
}
