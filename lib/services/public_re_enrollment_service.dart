import 'dart:async';
import 'dart:convert';

import 'package:academyhub_mobile/config/api_config.dart';
import 'package:academyhub_mobile/model/public_re_enrollment_model.dart';
import 'package:http/http.dart' as http;

/// Build with --dart-define=PUBLIC_RE_ENROLLMENT_VISUAL_MOCK=true to walk the
/// screens without an API (fake school, child and classes).
const bool _visualMock =
    bool.fromEnvironment('PUBLIC_RE_ENROLLMENT_VISUAL_MOCK');

class PublicReEnrollmentException implements Exception {
  final String message;
  final String? code;
  final int? statusCode;
  final int? attemptsLeft;

  const PublicReEnrollmentException(
    this.message, {
    this.code,
    this.statusCode,
    this.attemptsLeft,
  });

  @override
  String toString() => message;
}

class PublicReEnrollmentService {
  static const _timeout = Duration(seconds: 30);
  static const _offline =
      'Não conseguimos conectar agora. Verifique a internet e tente novamente.';

  String _base(String schoolId) =>
      '${ApiConfig.apiUrl}/public/re-enrollment/$schoolId';

  Future<PublicReEnrollmentContext> fetchContext(String schoolId) async {
    if (_visualMock) {
      return PublicReEnrollmentContext(
        schoolId: schoolId,
        schoolName: 'Escola Sossego da Mamãe',
        contactPhone: '(94) 99999-0000',
        academicYearFrom: 2026,
        academicYearTo: 2027,
        endDate: DateTime(2027, 1, 20),
      );
    }
    final data = await _send(
        () => http.get(Uri.parse('${_base(schoolId)}/context')),
        fallback: 'Não foi possível carregar a rematrícula.');
    final school = data['school'] is Map<String, dynamic>
        ? data['school'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return PublicReEnrollmentContext.fromJson(
      data,
      resolvedLogoUrl: _resolveUrl(school['logoUrl']?.toString()),
    );
  }

  Future<PublicReEnrollmentIdentity> identify(
    String schoolId,
    String studentName,
  ) async {
    if (_visualMock) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (studentName.toLowerCase().contains('erro')) {
        throw const PublicReEnrollmentException(
          'Não encontramos uma criança com esse nome. Confira se digitou o nome completo, como no cadastro da escola.',
          code: 'STUDENT_NOT_FOUND',
          statusCode: 404,
        );
      }
      return const PublicReEnrollmentIdentity(
        studentFirstName: 'Ana',
        guardians: [
          PublicReEnrollmentGuardian(
              studentId: 's1',
              tutorId: 'm',
              name: 'Mariana Souza Silva',
              relationship: 'Mãe',
              cpfEnd: '909'),
          PublicReEnrollmentGuardian(
              studentId: 's1',
              tutorId: 'p',
              name: 'Rafael Silva Santos',
              relationship: 'Pai',
              cpfEnd: '214'),
          PublicReEnrollmentGuardian(
              studentId: 's1',
              tutorId: 'a',
              name: 'Helena Souza Lima',
              relationship: 'Avó/Avô',
              cpfEnd: '367'),
        ],
      );
    }
    final data = await _send(
      () => http.post(
        Uri.parse('${_base(schoolId)}/identify'),
        headers: const {'Content-Type': 'application/json'},
        body: json.encode({'studentName': studentName}),
      ),
      fallback: 'Não foi possível localizar a criança.',
    );
    return PublicReEnrollmentIdentity.fromJson(data);
  }

  Future<PublicReEnrollmentVerification> verify(
    String schoolId,
    PublicReEnrollmentGuardian guardian,
    String cpf,
  ) async {
    if (_visualMock) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return PublicReEnrollmentVerification(
          token: 'mock', options: _mockOptions(guardian.firstName));
    }
    final data = await _send(
      () => http.post(
        Uri.parse('${_base(schoolId)}/verify'),
        headers: const {'Content-Type': 'application/json'},
        body: json.encode({
          'studentId': guardian.studentId,
          'tutorId': guardian.tutorId,
          'cpf': cpf,
        }),
      ),
      fallback: 'Não foi possível confirmar o CPF.',
    );
    return PublicReEnrollmentVerification(
      token: data['token']?.toString() ?? '',
      options: PublicReEnrollmentOptions.fromJson(data),
    );
  }

  Future<PublicReEnrollmentOptions> fetchOptions(
    String schoolId,
    String token,
  ) async {
    if (_visualMock) return _mockOptions('Mariana');
    final data = await _send(
      () => http.get(
        Uri.parse('${_base(schoolId)}/options'),
        headers: {'Authorization': 'Bearer $token'},
      ),
      fallback: 'Não foi possível carregar as turmas.',
    );
    return PublicReEnrollmentOptions.fromJson(data);
  }

  Future<PublicReEnrollmentReceipt> submit(
    String schoolId,
    String token,
    String targetClassId,
  ) async {
    if (_visualMock) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final chosen = _mockOptions('Mariana')
          .classes
          .firstWhere((item) => item.id == targetClassId);
      return PublicReEnrollmentReceipt(
        protocol: 'RM2027-0A41C2',
        studentName: 'Ana Clara Souza Silva',
        targetClassName: chosen.name,
        targetShift: chosen.shift,
        academicYear: 2027,
        created: true,
      );
    }
    final data = await _send(
      () => http.post(
        Uri.parse('${_base(schoolId)}/submit'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({'targetClassId': targetClassId}),
      ),
      fallback: 'Não foi possível enviar a rematrícula.',
    );
    return PublicReEnrollmentReceipt.fromJson(data);
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request, {
    required String fallback,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on TimeoutException {
      throw const PublicReEnrollmentException(_offline, code: 'OFFLINE');
    } catch (_) {
      throw const PublicReEnrollmentException(_offline, code: 'OFFLINE');
    }
    dynamic decoded;
    try {
      decoded = json.decode(utf8.decode(response.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    final body =
        decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    final message = body['message']?.toString().trim();
    throw PublicReEnrollmentException(
      message == null || message.isEmpty ? fallback : message,
      code: body['code']?.toString(),
      statusCode: response.statusCode,
      attemptsLeft: body['attemptsLeft'] is num
          ? (body['attemptsLeft'] as num).toInt()
          : null,
    );
  }

  String? _resolveUrl(String? raw) {
    final value = raw?.trim();
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    if (value.startsWith('/')) return '${ApiConfig.baseUrl}$value';
    return '${ApiConfig.baseUrl}/$value';
  }

  PublicReEnrollmentOptions _mockOptions(String guardianFirstName) {
    return PublicReEnrollmentOptions(
      eligibility: 'ELIGIBLE',
      targetYear: 2027,
      studentFullName: 'Ana Clara Souza Silva',
      studentFirstName: 'Ana',
      guardianFirstName: guardianFirstName,
      guardianMaskedCpf: '***.***.*789-09',
      currentClassName: '2º Ano A',
      currentShift: 'Matutino',
      targetGrade: '3º Ano',
      targetLevel: 'Ensino Fundamental I',
      overdueCount: 0,
      request: null,
      classes: const [
        PublicReEnrollmentClass(
            id: 'a',
            name: '3º Ano A',
            shift: 'Matutino',
            capacity: 25,
            available: 9,
            availability: PublicClassAvailability.open,
            sameShift: true,
            monthlyFee: 420),
        PublicReEnrollmentClass(
            id: 'b',
            name: '3º Ano B',
            shift: 'Vespertino',
            capacity: 25,
            available: 2,
            availability: PublicClassAvailability.few,
            sameShift: false,
            monthlyFee: 420),
        PublicReEnrollmentClass(
            id: 'c',
            name: '3º Ano C',
            shift: 'Integral',
            capacity: 20,
            available: 0,
            availability: PublicClassAvailability.full,
            sameShift: false,
            monthlyFee: 690),
      ],
    );
  }
}
