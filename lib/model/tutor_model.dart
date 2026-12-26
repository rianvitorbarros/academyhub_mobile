import 'dart:convert';
import 'package:academyhub_mobile/model/address_model.dart';

// Helper
String tutorToJson(Tutor data) => json.encode(data.toJson());

class TutorFinancialScoreSummary {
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

  const TutorFinancialScoreSummary({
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

  factory TutorFinancialScoreSummary.fromJson(Map<String, dynamic>? json) {
    final data = json ?? {};

    return TutorFinancialScoreSummary(
      totalInvoices: _toInt(data['totalInvoices']),
      paidOnTime: _toInt(data['paidOnTime']),
      paidLate: _toInt(data['paidLate']),
      unpaidOverdue: _toInt(data['unpaidOverdue']),
      consecutiveOnTimePayments: _toInt(data['consecutiveOnTimePayments']),
      consecutiveLatePayments: _toInt(data['consecutiveLatePayments']),
      averageDelayDays: _toDouble(data['averageDelayDays']),
      worstDelayDays: _toInt(data['worstDelayDays']),
      totalOverdueAmount: _toDouble(data['totalOverdueAmount']),
      lastPaymentAt: _toDateTimeOrNull(data['lastPaymentAt']),
      lastCalculatedAt: _toDateTimeOrNull(data['lastCalculatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        "totalInvoices": totalInvoices,
        "paidOnTime": paidOnTime,
        "paidLate": paidLate,
        "unpaidOverdue": unpaidOverdue,
        "consecutiveOnTimePayments": consecutiveOnTimePayments,
        "consecutiveLatePayments": consecutiveLatePayments,
        "averageDelayDays": averageDelayDays,
        "worstDelayDays": worstDelayDays,
        "totalOverdueAmount": totalOverdueAmount,
        "lastPaymentAt": lastPaymentAt?.toIso8601String(),
        "lastCalculatedAt": lastCalculatedAt?.toIso8601String(),
      };

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static double _toDouble(dynamic value) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  static DateTime? _toDateTimeOrNull(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String && value.trim().isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}

class TutorFinancialScore {
  final int value;
  final String classification;
  final String status;
  final String confidenceLevel;
  final TutorFinancialScoreSummary summary;

  const TutorFinancialScore({
    required this.value,
    required this.classification,
    required this.status,
    required this.confidenceLevel,
    required this.summary,
  });

  factory TutorFinancialScore.fromJson(Map<String, dynamic>? json) {
    final data = json ?? {};

    return TutorFinancialScore(
      value: _toInt(data['value'], fallback: 600),
      classification: data['classification']?.toString() ?? 'moderate',
      status: data['status']?.toString() ?? 'not_calculated',
      confidenceLevel: data['confidenceLevel']?.toString() ?? 'low',
      summary: TutorFinancialScoreSummary.fromJson(
        data['summary'] is Map<String, dynamic>
            ? data['summary'] as Map<String, dynamic>
            : null,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        "value": value,
        "classification": classification,
        "status": status,
        "confidenceLevel": confidenceLevel,
        "summary": summary.toJson(),
      };

  bool get isExcellent => classification == 'excellent';
  bool get isGood => classification == 'good';
  bool get isModerate => classification == 'moderate';
  bool get isRisk => classification == 'risk';
  bool get isHighRisk => classification == 'high_risk';

  static int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }
}

class Tutor {
  final String id;
  final String fullName;
  final DateTime birthDate;
  final String gender;
  final String nationality;
  final String phoneNumber;
  final String? rg;
  final String? cpf;
  final String? email;
  final Address address;
  final String schoolId;
  final String? profession;
  final TutorFinancialScore financialScore;

  /// Falso quando a API não informou uma data válida e [birthDate] é só um
  /// preenchimento.
  final bool hasBirthDate;
  DateTime? get birthDateOrNull => hasBirthDate ? birthDate : null;

  /// O que a API devolveu, para não perder campos que o app não edita.
  final Map<String, dynamic> raw;

  Tutor({
    required this.id,
    required this.fullName,
    required this.birthDate,
    required this.gender,
    required this.nationality,
    required this.phoneNumber,
    this.rg,
    this.cpf,
    this.email,
    required this.address,
    required this.schoolId,
    this.profession,
    TutorFinancialScore? financialScore,
    this.hasBirthDate = true,
    this.raw = const {},
  }) : financialScore = financialScore ?? TutorFinancialScore.fromJson(null);

  factory Tutor.fromJson(Map<String, dynamic> json) {
    return Tutor(
      id: json["_id"] ?? "",
      fullName: json["fullName"] ?? "",
      birthDate: json["birthDate"] != null
          ? DateTime.tryParse(json["birthDate"]) ?? DateTime.now()
          : DateTime.now(),
      gender: json["gender"] ?? "",
      nationality: json["nationality"] ?? "",
      phoneNumber: json["phoneNumber"] ?? "",
      rg: json["rg"],
      cpf: json["cpf"],
      email: json["email"],
      address: Address.fromJson(json["address"] ?? {}),
      schoolId: json["school_id"]?.toString() ?? "",
      profession: json["profession"],
      financialScore: TutorFinancialScore.fromJson(
        json["financialScore"] is Map<String, dynamic>
            ? json["financialScore"] as Map<String, dynamic>
            : null,
      ),
      hasBirthDate:
          DateTime.tryParse(json["birthDate"]?.toString() ?? "") != null,
      raw: Map<String, dynamic>.from(json),
    );
  }

  Map<String, dynamic> toJson() => {
        "_id": id,
        "fullName": fullName,
        "birthDate": birthDate.toIso8601String(),
        "gender": gender,
        "nationality": nationality,
        "phoneNumber": phoneNumber,
        "rg": rg,
        "cpf": cpf,
        "email": email,
        "address": address.toJson(),
        "school_id": schoolId,
        "profession": profession,
        "financialScore": financialScore.toJson(),
      };

  /// O que vai para a API: tudo o que ela devolveu mais o que mudou. O score é
  /// calculado no servidor e os alunos vinculados não são editados por aqui.
  Map<String, dynamic> toBackendJson() {
    final birthDate = birthDateOrNull;
    return Map<String, dynamic>.from(raw)
      ..removeWhere((key, _) => const {
            'students',
            'financialScore',
            '__v',
            'createdAt',
            'updatedAt',
            'relationship',
          }.contains(key))
      ..addAll({
        if (id.isNotEmpty) "_id": id,
        "fullName": fullName,
        if (birthDate != null) "birthDate": birthDate.toIso8601String(),
        "gender": gender,
        "nationality": nationality,
        "phoneNumber": phoneNumber,
        "rg": rg,
        "cpf": cpf,
        "email": email,
        "address": address.toJson(),
        "school_id": schoolId,
        "profession": profession,
      });
  }

  Tutor copyWith({
    String? id,
    String? fullName,
    DateTime? birthDate,
    String? gender,
    String? nationality,
    String? phoneNumber,
    String? rg,
    String? cpf,
    String? email,
    Address? address,
    String? schoolId,
    String? profession,
    TutorFinancialScore? financialScore,
  }) {
    return Tutor(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      birthDate: birthDate ?? this.birthDate,
      gender: gender ?? this.gender,
      nationality: nationality ?? this.nationality,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      rg: rg ?? this.rg,
      cpf: cpf ?? this.cpf,
      email: email ?? this.email,
      address: address ?? this.address,
      schoolId: schoolId ?? this.schoolId,
      profession: profession ?? this.profession,
      financialScore: financialScore ?? this.financialScore,
      hasBirthDate: birthDate != null || hasBirthDate,
      raw: raw,
    );
  }
}

// Classe 2: Representa a "relação" dentro do array do Aluno
class TutorInStudent {
  final Tutor tutorInfo;
  final String relationship;

  TutorInStudent({
    required this.tutorInfo,
    required this.relationship,
  });

  factory TutorInStudent.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('tutorId') && json['tutorId'] is Map) {
      return TutorInStudent(
        tutorInfo: Tutor.fromJson(json['tutorId']),
        relationship: json['relationship'] ?? 'Responsável',
      );
    }
    return TutorInStudent(
      tutorInfo: Tutor.fromJson(json),
      relationship: json['relationship'] ?? 'Responsável',
    );
  }

  Map<String, dynamic> toJson() => {
        "relationship": relationship,
        ...tutorInfo.toJson(),
      };

  Map<String, dynamic> toBackendJson() => {
        "relationship": relationship,
        ...tutorInfo.toBackendJson(),
      };
}
