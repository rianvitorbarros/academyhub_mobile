import 'dart:convert';
import 'dart:typed_data';

class OfficialStudentDocumentTypes {
  static const String enrollmentConfirmation = 'enrollment_confirmation';
  static const String enrollmentStatus = 'enrollment_status';
  static const String schoolAttendanceDeclaration =
      'school_attendance_declaration';
  static const String nothingPending = 'nothing_pending';
  static const String transferDeclaration = 'transfer_declaration';
  static const String incomeTax = 'income_tax';
  static const String paymentReceipt = 'payment_receipt';
  static const String schoolTranscript = 'school_transcript';
  static const String preEnrollmentDeclaration = 'pre_enrollment_declaration';

  static const List<String> values = [
    enrollmentConfirmation,
    enrollmentStatus,
    schoolAttendanceDeclaration,
    nothingPending,
    transferDeclaration,
    incomeTax,
    paymentReceipt,
    schoolTranscript,
    preEnrollmentDeclaration,
  ];

  static String label(String value) {
    switch (_canonicalDocumentType(value)) {
      case enrollmentConfirmation:
        return 'Declaração de Matrícula';
      case enrollmentStatus:
        return 'Declaração Cursando';
      case schoolAttendanceDeclaration:
        return 'Declaração de Frequência Escolar';
      case nothingPending:
        return 'Declaração Nada Consta';
      case transferDeclaration:
        return 'Declaração de Transferência';
      case incomeTax:
        return 'Declaração para IRPF';
      case paymentReceipt:
        return 'Recibo de Pagamento';
      case schoolTranscript:
        return 'Histórico Escolar';
      case preEnrollmentDeclaration:
        return 'Declaração de Pré-Matrícula';
      default:
        return _humanizeToken(value);
    }
  }

  static String shortLabel(String value) {
    switch (_canonicalDocumentType(value)) {
      case enrollmentConfirmation:
        return 'Matrícula';
      case enrollmentStatus:
        return 'Cursando';
      case schoolAttendanceDeclaration:
        return 'Frequência escolar';
      case nothingPending:
        return 'Nada consta';
      case transferDeclaration:
        return 'Transferência';
      case incomeTax:
        return 'IRPF';
      case paymentReceipt:
        return 'Recibo';
      case schoolTranscript:
        return 'Histórico';
      case preEnrollmentDeclaration:
        return 'Pré-matrícula';
      default:
        return _humanizeToken(value);
    }
  }

  static String notificationLabel(String value) {
    final normalized =
        value.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
    const notificationLabels = {
      'enrollment_status': 'Declaração de Matrícula',
      'currently_enrolled_declaration': 'Declaração Cursando',
      'school_attendance_declaration': 'Declaração de Frequência Escolar',
      'attendance_declaration': 'Declaração de Frequência Escolar',
      'pre_enrollment_declaration': 'Declaração de Pré-Matrícula',
      'seat_reservation_declaration': 'Declaração de Pré-Matrícula',
      'school_transcript': 'Histórico Escolar',
      'transcript': 'Histórico Escolar',
      'payment_receipt': 'Recibo de Pagamento',
      'irpf_declaration': 'Declaração para IRPF',
      'income_tax_declaration': 'Declaração para IRPF',
      'transfer_declaration': 'Declaração de Transferência',
      'transfer_statement': 'Declaração de Transferência',
      'nothing_owed_declaration': 'Declaração Nada Consta',
      'nothing_pending': 'Declaração Nada Consta',
      'no_debt_declaration': 'Declaração Nada Consta',
    };
    return notificationLabels[normalized] ?? label(value);
  }
}

class OfficialDocumentRequestStatuses {
  static const String requested = 'requested';
  static const String underReview = 'under_review';
  static const String approved = 'approved';
  static const String rejected = 'rejected';
  static const String awaitingSignature = 'awaiting_signature';
  static const String signed = 'signed';
  static const String published = 'published';
  static const String downloaded = 'downloaded';
  static const String cancelled = 'cancelled';

  static const List<String> values = [
    requested,
    underReview,
    approved,
    rejected,
    awaitingSignature,
    signed,
    published,
    downloaded,
    cancelled,
  ];

  static String label(String value) {
    switch (value) {
      case requested:
        return 'Solicitação pendente';
      case underReview:
        return 'Em análise';
      case approved:
        return 'Aprovada';
      case rejected:
        return 'Rejeitada';
      case awaitingSignature:
        return 'Aguardando assinatura';
      case signed:
        return 'Assinada';
      case published:
        return 'Publicada';
      case downloaded:
        return 'Baixada';
      case cancelled:
        return 'Cancelada';
      default:
        return _humanizeToken(value);
    }
  }
}

class OfficialDocumentStatuses {
  static const String draft = 'draft';
  static const String signed = 'signed';
  static const String published = 'published';
  static const String superseded = 'superseded';
  static const String cancelled = 'cancelled';

  static const List<String> values = [
    draft,
    signed,
    published,
    superseded,
    cancelled,
  ];

  static String label(String value) {
    switch (value) {
      case draft:
        return 'Rascunho';
      case signed:
        return 'Assinado';
      case published:
        return 'Publicado';
      case superseded:
        return 'Substituído';
      case cancelled:
        return 'Cancelado';
      default:
        return _humanizeToken(value);
    }
  }
}

class OfficialDocumentSignatureProviders {
  static const String localWindowsCertificate = 'local_windows_certificate';
  static const String schoolA1Certificate = 'school_a1_certificate';

  static String label(String value) {
    switch (value) {
      case localWindowsCertificate:
        return 'Certificado local do Windows';
      case schoolA1Certificate:
        return 'Certificado da escola (assinado no servidor)';
      default:
        return _humanizeToken(value);
    }
  }
}

class OfficialDocumentAuditEntry {
  final String eventType;
  final String? actorType;
  final String? actorId;
  final String? fromStatus;
  final String? toStatus;
  final String? note;
  final Map<String, dynamic>? metadata;
  final DateTime? occurredAt;

  const OfficialDocumentAuditEntry({
    required this.eventType,
    this.actorType,
    this.actorId,
    this.fromStatus,
    this.toStatus,
    this.note,
    this.metadata,
    this.occurredAt,
  });

  factory OfficialDocumentAuditEntry.fromJson(Map<String, dynamic> json) {
    return OfficialDocumentAuditEntry(
      eventType: _stringValue(json['eventType']) ?? '',
      actorType: _stringValue(json['actorType']),
      actorId: _stringValue(json['actorId']),
      fromStatus: _stringValue(json['fromStatus']),
      toStatus: _stringValue(json['toStatus']),
      note: _stringValue(json['note']),
      metadata: _mapValue(json['metadata']),
      occurredAt: _dateValue(json['occurredAt']),
    );
  }
}

class OfficialDocumentRequestModel {
  final String id;
  final String schoolId;
  final String studentId;
  final String requesterType;
  final String requesterId;
  final List<String> targetGuardianIds;
  final String documentType;
  final String? purpose;
  final String? reason;
  final String? notes;
  final String status;
  final String? approvedBy;
  final DateTime? approvedAt;
  final String? rejectedBy;
  final DateTime? rejectedAt;
  final String? rejectionReason;
  final String? cancelledBy;
  final DateTime? cancelledAt;
  final String? cancellationReason;
  final String? createdBy;
  final String? updatedBy;
  final DateTime? lastStatusChangedAt;
  final List<OfficialDocumentAuditEntry> auditTrail;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const OfficialDocumentRequestModel({
    required this.id,
    required this.schoolId,
    required this.studentId,
    required this.requesterType,
    required this.requesterId,
    required this.targetGuardianIds,
    required this.documentType,
    required this.status,
    this.purpose,
    this.reason,
    this.notes,
    this.approvedBy,
    this.approvedAt,
    this.rejectedBy,
    this.rejectedAt,
    this.rejectionReason,
    this.cancelledBy,
    this.cancelledAt,
    this.cancellationReason,
    this.createdBy,
    this.updatedBy,
    this.lastStatusChangedAt,
    this.auditTrail = const [],
    this.createdAt,
    this.updatedAt,
  });

  factory OfficialDocumentRequestModel.fromJson(Map<String, dynamic> json) {
    return OfficialDocumentRequestModel(
      id: _idValue(json) ?? '',
      schoolId: _stringValue(json['schoolId']) ?? '',
      studentId: _idValue(json['studentId']) ?? '',
      requesterType: _stringValue(json['requesterType']) ?? '',
      requesterId: _idValue(json['requesterId']) ?? '',
      targetGuardianIds: _idListValue(json['targetGuardianIds']),
      documentType: _canonicalDocumentType(_stringValue(json['documentType'])),
      purpose: _stringValue(json['purpose']),
      reason: _stringValue(json['reason']),
      notes: _stringValue(json['notes']),
      status: _stringValue(json['status']) ??
          OfficialDocumentRequestStatuses.requested,
      approvedBy: _actorIdValue(json['approvedBy']),
      approvedAt: _dateValue(json['approvedAt']),
      rejectedBy: _actorIdValue(json['rejectedBy']),
      rejectedAt: _dateValue(json['rejectedAt']),
      rejectionReason: _stringValue(json['rejectionReason']),
      cancelledBy: _actorIdValue(json['cancelledBy']),
      cancelledAt: _dateValue(json['cancelledAt']),
      cancellationReason: _stringValue(json['cancellationReason']),
      createdBy: _actorIdValue(json['createdBy']),
      updatedBy: _actorIdValue(json['updatedBy']),
      lastStatusChangedAt: _dateValue(json['lastStatusChangedAt']),
      auditTrail: _auditList(json['auditTrail']),
      createdAt: _dateValue(json['createdAt']),
      updatedAt: _dateValue(json['updatedAt']),
    );
  }

  String get statusLabel => OfficialDocumentRequestStatuses.label(status);
}

class OfficialDocumentModel {
  final String id;
  final String schoolId;
  final String studentId;
  final List<String> guardianIds;
  final String? requestId;
  final String documentType;
  final String status;
  final int version;
  final String? generatedByUserId;
  final String? signedByUserId;
  final String? publishedByUserId;
  final DateTime? generatedAt;
  final DateTime? signedAt;
  final DateTime? publishedAt;
  final DateTime? downloadedAt;
  final bool isVisibleToGuardian;
  final bool isVisibleToStudent;
  final String fileName;
  final String? mimeType;
  final int fileSize;
  final String? fileHash;
  final String? storageProvider;
  final String? storageKey;
  final String? certificateSubject;
  final String? certificateSerialNumber;
  final String signatureProvider;
  final String? notes;
  final String? supersedesDocumentId;
  final String? replacedByDocumentId;
  final DateTime? lastStatusChangedAt;
  final List<OfficialDocumentAuditEntry> auditTrail;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const OfficialDocumentModel({
    required this.id,
    required this.schoolId,
    required this.studentId,
    required this.guardianIds,
    required this.documentType,
    required this.status,
    required this.version,
    required this.isVisibleToGuardian,
    required this.isVisibleToStudent,
    required this.fileName,
    required this.fileSize,
    required this.signatureProvider,
    this.requestId,
    this.generatedByUserId,
    this.signedByUserId,
    this.publishedByUserId,
    this.generatedAt,
    this.signedAt,
    this.publishedAt,
    this.downloadedAt,
    this.mimeType,
    this.fileHash,
    this.storageProvider,
    this.storageKey,
    this.certificateSubject,
    this.certificateSerialNumber,
    this.notes,
    this.supersedesDocumentId,
    this.replacedByDocumentId,
    this.lastStatusChangedAt,
    this.auditTrail = const [],
    this.createdAt,
    this.updatedAt,
  });

  factory OfficialDocumentModel.fromJson(Map<String, dynamic> json) {
    return OfficialDocumentModel(
      id: _idValue(json) ?? '',
      schoolId: _stringValue(json['schoolId']) ?? '',
      studentId: _idValue(json['studentId']) ?? '',
      guardianIds: _idListValue(json['guardianIds']),
      requestId: _idValue(json['requestId']),
      documentType: _canonicalDocumentType(_stringValue(json['documentType'])),
      status: _stringValue(json['status']) ?? OfficialDocumentStatuses.signed,
      version: _intValue(json['version'], fallback: 1),
      generatedByUserId: _idValue(json['generatedByUserId']),
      signedByUserId: _idValue(json['signedByUserId']),
      publishedByUserId: _idValue(json['publishedByUserId']),
      generatedAt: _dateValue(json['generatedAt']),
      signedAt: _dateValue(json['signedAt']),
      publishedAt: _dateValue(json['publishedAt']),
      downloadedAt: _dateValue(json['downloadedAt']),
      isVisibleToGuardian: _boolValue(json['isVisibleToGuardian']),
      isVisibleToStudent: _boolValue(json['isVisibleToStudent']),
      fileName: _stringValue(json['fileName']) ?? 'documento-oficial.pdf',
      mimeType: _stringValue(json['mimeType']),
      fileSize: _intValue(json['fileSize']),
      fileHash: _stringValue(json['fileHash']),
      storageProvider: _stringValue(json['storageProvider']),
      storageKey: _stringValue(json['storageKey']),
      certificateSubject: _stringValue(json['certificateSubject']),
      certificateSerialNumber: _stringValue(json['certificateSerialNumber']),
      signatureProvider: _stringValue(json['signatureProvider']) ??
          OfficialDocumentSignatureProviders.localWindowsCertificate,
      notes: _stringValue(json['notes']),
      supersedesDocumentId: _idValue(json['supersedesDocumentId']),
      replacedByDocumentId: _idValue(json['replacedByDocumentId']),
      lastStatusChangedAt: _dateValue(json['lastStatusChangedAt']),
      auditTrail: _auditList(json['auditTrail']),
      createdAt: _dateValue(json['createdAt']),
      updatedAt: _dateValue(json['updatedAt']),
    );
  }

  String get statusLabel => OfficialDocumentStatuses.label(status);

  bool get isPublished => status == OfficialDocumentStatuses.published;
  bool get isSigned => status == OfficialDocumentStatuses.signed;
  bool get isSuperseded => status == OfficialDocumentStatuses.superseded;
  bool get isCancelled => status == OfficialDocumentStatuses.cancelled;
}

class DownloadedOfficialDocumentFile {
  final Uint8List bytes;
  final String fileName;
  final String? mimeType;

  const DownloadedOfficialDocumentFile({
    required this.bytes,
    required this.fileName,
    this.mimeType,
  });
}

String _humanizeToken(String value) {
  final normalized = value.replaceAll('_', ' ').trim();
  if (normalized.isEmpty) return 'Não informado';
  return normalized[0].toUpperCase() + normalized.substring(1);
}

String _canonicalDocumentType(String? value) {
  final normalized = (value ?? '').trim();
  switch (normalized) {
    case 'enrollment_declaration':
    case 'declaration_of_enrollment':
      return OfficialStudentDocumentTypes.enrollmentConfirmation;
    case 'attendance_declaration':
    case 'student_attendance_declaration':
    case 'enrollment_status_declaration':
      return OfficialStudentDocumentTypes.enrollmentStatus;
    case 'school_frequency_declaration':
    case 'school_attendance_statement':
      return OfficialStudentDocumentTypes.schoolAttendanceDeclaration;
    case 'no_debt_declaration':
    case 'no_pending_declaration':
    case 'nothing_pending_declaration':
      return OfficialStudentDocumentTypes.nothingPending;
    case 'income_tax_declaration':
    case 'irpf_declaration':
      return OfficialStudentDocumentTypes.incomeTax;
    case 'seat_reservation_declaration':
    case 'pre_enrollment':
      return OfficialStudentDocumentTypes.preEnrollmentDeclaration;
    default:
      return normalized;
  }
}

String? _stringValue(dynamic value) {
  if (value == null) return null;
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return value.toString().trim().isEmpty ? null : value.toString().trim();
}

Map<String, dynamic>? _mapValue(dynamic value) {
  if (value == null) return null;
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }
  return null;
}

String? _idValue(dynamic value) {
  if (value == null) return null;
  if (value is String) return value.trim().isEmpty ? null : value.trim();
  if (value is Map<String, dynamic>) {
    return _stringValue(value['_id']) ?? _stringValue(value['id']);
  }
  if (value is Map) {
    return _stringValue(value['_id']) ?? _stringValue(value['id']);
  }
  return _stringValue(value);
}

String? _actorIdValue(dynamic value) {
  if (value == null) return null;
  if (value is Map<String, dynamic>) {
    return _stringValue(value['actorId']) ??
        _stringValue(value['_id']) ??
        _stringValue(value['id']);
  }
  if (value is Map) {
    return _stringValue(value['actorId']) ??
        _stringValue(value['_id']) ??
        _stringValue(value['id']);
  }
  return _stringValue(value);
}

List<String> _idListValue(dynamic value) {
  if (value is! Iterable) return const [];
  return value
      .map(_idValue)
      .whereType<String>()
      .where((item) => item.trim().isNotEmpty)
      .toSet()
      .toList(growable: false);
}

List<OfficialDocumentAuditEntry> _auditList(dynamic value) {
  if (value is! Iterable) return const [];
  return value
      .whereType<Map>()
      .map(
        (entry) => OfficialDocumentAuditEntry.fromJson(
          Map<String, dynamic>.from(entry),
        ),
      )
      .toList(growable: false);
}

DateTime? _dateValue(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return DateTime.tryParse(value.toString());
}

int _intValue(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

bool _boolValue(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }
  return false;
}
