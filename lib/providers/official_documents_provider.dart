import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/services/official_document_request_service.dart';
import 'package:academyhub_mobile/services/official_document_service.dart';
import 'package:flutter/foundation.dart';

class OfficialDocumentOperationalSnapshot {
  final String documentType;
  final List<OfficialDocumentRequestModel> requests;
  final List<OfficialDocumentModel> documents;

  const OfficialDocumentOperationalSnapshot({
    required this.documentType,
    required this.requests,
    required this.documents,
  });

  OfficialDocumentRequestModel? get latestRequest =>
      requests.isEmpty ? null : requests.first;

  OfficialDocumentModel? get latestDocument =>
      documents.isEmpty ? null : documents.first;

  List<OfficialDocumentRequestModel> get pendingRequests => requests
      .where(
        (item) =>
            item.status == OfficialDocumentRequestStatuses.requested ||
            item.status == OfficialDocumentRequestStatuses.underReview,
      )
      .toList(growable: false);

  int get publishedCount => documents
      .where((item) => item.status == OfficialDocumentStatuses.published)
      .length;

  String get visualStatus {
    final document = latestDocument;
    if (document != null) {
      if (document.status == OfficialDocumentStatuses.cancelled) {
        return OfficialDocumentStatuses.cancelled;
      }
      if (document.status == OfficialDocumentStatuses.superseded) {
        return OfficialDocumentStatuses.superseded;
      }
      if (document.status == OfficialDocumentStatuses.published &&
          document.downloadedAt != null) {
        return OfficialDocumentRequestStatuses.downloaded;
      }
      if (document.status == OfficialDocumentStatuses.published) {
        return OfficialDocumentRequestStatuses.published;
      }
      if (document.status == OfficialDocumentStatuses.signed) {
        return OfficialDocumentRequestStatuses.signed;
      }
      if (document.status == OfficialDocumentStatuses.draft) {
        return OfficialDocumentRequestStatuses.awaitingSignature;
      }
    }

    final request = latestRequest;
    if (request != null) {
      return request.status;
    }

    return 'idle';
  }

  String get visualStatusLabel {
    switch (visualStatus) {
      case OfficialDocumentStatuses.superseded:
        return OfficialDocumentStatuses.label(
            OfficialDocumentStatuses.superseded);
      case OfficialDocumentStatuses.cancelled:
        return OfficialDocumentStatuses.label(
            OfficialDocumentStatuses.cancelled);
      case 'idle':
        return 'Sem solicitação';
      default:
        return OfficialDocumentRequestStatuses.label(visualStatus);
    }
  }

  bool get hasAnyHistory => requests.isNotEmpty || documents.isNotEmpty;
  bool get hasPendingRequest => pendingRequests.isNotEmpty;

  bool get canApproveLatestRequest =>
      latestRequest != null &&
      (latestRequest!.status == OfficialDocumentRequestStatuses.requested ||
          latestRequest!.status == OfficialDocumentRequestStatuses.underReview);

  bool get canRejectLatestRequest => canApproveLatestRequest;

  bool get canCancelLatestRequest =>
      latestRequest != null &&
      (latestRequest!.status == OfficialDocumentRequestStatuses.requested ||
          latestRequest!.status ==
              OfficialDocumentRequestStatuses.underReview ||
          latestRequest!.status == OfficialDocumentRequestStatuses.approved ||
          latestRequest!.status ==
              OfficialDocumentRequestStatuses.awaitingSignature);

  bool get canMoveRequestToAwaitingSignature =>
      latestRequest?.status == OfficialDocumentRequestStatuses.approved;

  bool get canPublishLatestDocument =>
      latestDocument?.status == OfficialDocumentStatuses.signed;

  bool get canReplaceLatestDocument =>
      latestDocument != null &&
      !latestDocument!.isCancelled &&
      !latestDocument!.isSuperseded;

  bool get canUpdateVisibility =>
      latestDocument?.status == OfficialDocumentStatuses.published;

  bool get canCancelLatestDocument =>
      latestDocument != null &&
      !latestDocument!.isCancelled &&
      !latestDocument!.isSuperseded;
}

class OfficialDocumentsProvider with ChangeNotifier {
  final OfficialDocumentRequestService _requestService;
  final OfficialDocumentService _documentService;

  OfficialDocumentsProvider({
    OfficialDocumentRequestService? requestService,
    OfficialDocumentService? documentService,
  })  : _requestService = requestService ?? OfficialDocumentRequestService(),
        _documentService = documentService ?? OfficialDocumentService();

  List<OfficialDocumentRequestModel> _requests = [];
  List<OfficialDocumentModel> _documents = [];
  final Set<String> _busyActions = {};

  bool _isLoading = false;
  String? _loadError;
  String? _lastActionError;
  String? _currentStudentId;

  bool get isLoading => _isLoading;
  String? get loadError => _loadError;
  String? get lastActionError => _lastActionError;
  List<OfficialDocumentRequestModel> get requests =>
      List.unmodifiable(_requests);
  List<OfficialDocumentModel> get documents => List.unmodifiable(_documents);

  bool isBusy(String actionKey) => _busyActions.contains(actionKey);

  bool handleRealtimeEvent(
    Map<String, dynamic> message, {
    String? studentId,
  }) {
    final type = message['type']?.toString().trim() ?? '';
    if (!type.startsWith('official_document_')) return false;

    final payload = _mapValue(message['payload']);
    if (payload == null) return false;

    final payloadStudentId = _idValue(payload['studentId']) ??
        _idValue(_mapValue(payload['request'])?['studentId']) ??
        _idValue(_mapValue(payload['document'])?['studentId']);
    final currentStudentId = studentId?.trim().isNotEmpty == true
        ? studentId!.trim()
        : _currentStudentId;

    if (currentStudentId != null &&
        payloadStudentId != null &&
        payloadStudentId != currentStudentId) {
      return false;
    }

    var changed = false;
    final requestJson = _mapValue(payload['request']);
    if (requestJson != null) {
      _upsertRequest(OfficialDocumentRequestModel.fromJson(requestJson));
      changed = true;
    }

    final documentJson = _mapValue(payload['document']);
    if (documentJson != null) {
      _upsertDocument(OfficialDocumentModel.fromJson(documentJson));
      changed = true;
    }

    if (!changed) return false;

    _requests.sort(_requestSort);
    _documents.sort(_documentSort);
    notifyListeners();
    return true;
  }

  void clearLastActionError() {
    if (_lastActionError != null) {
      _lastActionError = null;
      notifyListeners();
    }
  }

  bool _disposed = false;

  /// A tela pode fechar antes de a API responder.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> loadForStudent({
    required String token,
    required String studentId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        !_isLoading &&
        _currentStudentId == studentId &&
        (_requests.isNotEmpty || _documents.isNotEmpty || _loadError == null)) {
      return;
    }

    _isLoading = true;
    _loadError = null;
    _currentStudentId = studentId;
    notifyListeners();

    try {
      final results = await Future.wait([
        _requestService.listSchoolRequests(
          token,
          filter: {'studentId': studentId},
        ),
        _documentService.listSchoolDocuments(
          token,
          filter: {'studentId': studentId},
        ),
      ]);

      _requests = List<OfficialDocumentRequestModel>.from(
        results[0] as List<OfficialDocumentRequestModel>,
      )..sort(_requestSort);
      _documents = List<OfficialDocumentModel>.from(
        results[1] as List<OfficialDocumentModel>,
      )..sort(_documentSort);
    } catch (error) {
      _loadError = _friendlyErrorMessage(
        error,
        'Não foi possível carregar o fluxo documental do aluno.',
      );
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  List<OfficialDocumentRequestModel> requestsForType(String documentType) {
    final filtered = _requests
        .where((item) => item.documentType == documentType)
        .toList(growable: false);
    filtered.sort(_requestSort);
    return filtered;
  }

  List<OfficialDocumentModel> documentsForType(String documentType) {
    final filtered = _documents
        .where((item) => item.documentType == documentType)
        .toList(growable: false);
    filtered.sort(_documentSort);
    return filtered;
  }

  OfficialDocumentOperationalSnapshot snapshotForType(String documentType) {
    return OfficialDocumentOperationalSnapshot(
      documentType: documentType,
      requests: requestsForType(documentType),
      documents: documentsForType(documentType),
    );
  }

  Future<OfficialDocumentRequestModel> createSchoolRequest({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    return _runMutation(
      'request:create:${payload['documentType'] ?? 'unknown'}',
      () async {
        final result =
            await _requestService.createSchoolRequest(payload, token);
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível registrar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> approveRequest({
    required String token,
    required String requestId,
    String? notes,
  }) async {
    return _runMutation(
      'request:approve:$requestId',
      () async {
        final result = await _requestService.approveRequest(
          requestId,
          token,
          notes: notes,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível aprovar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> rejectRequest({
    required String token,
    required String requestId,
    required String rejectionReason,
  }) async {
    return _runMutation(
      'request:reject:$requestId',
      () async {
        final result = await _requestService.rejectRequest(
          requestId,
          token,
          rejectionReason: rejectionReason,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível rejeitar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> cancelRequest({
    required String token,
    required String requestId,
    String? cancellationReason,
  }) async {
    return _runMutation(
      'request:cancel:$requestId',
      () async {
        final result = await _requestService.cancelSchoolRequest(
          requestId,
          token,
          cancellationReason: cancellationReason,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível cancelar a solicitação.',
    );
  }

  Future<OfficialDocumentRequestModel> updateRequestStatus({
    required String token,
    required String requestId,
    required String status,
    String? notes,
  }) async {
    return _runMutation(
      'request:status:$requestId:$status',
      () async {
        final result = await _requestService.updateSchoolRequestStatus(
          requestId,
          status,
          token,
          notes: notes,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível atualizar o status da solicitação.',
    );
  }

  Future<OfficialDocumentModel> uploadSignedDocument({
    required String token,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    return _runMutation(
      'document:upload:${payload['documentType'] ?? 'unknown'}',
      () async {
        final result = await _documentService.uploadSignedDocument(
          token: token,
          payload: payload,
          fileBytes: fileBytes,
          fileName: fileName,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível registrar o PDF assinado.',
    );
  }

  Future<OfficialDocumentModel> signWithSchoolCertificate({
    required String token,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    return _runMutation(
      'document:upload:${payload['documentType'] ?? 'unknown'}',
      () async {
        final result = await _documentService.signWithSchoolCertificate(
          token: token,
          payload: payload,
          fileBytes: fileBytes,
          fileName: fileName,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível assinar o documento com o certificado da escola.',
    );
  }

  Future<OfficialDocumentModel> replaceDocument({
    required String token,
    required String documentId,
    required Map<String, dynamic> payload,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    return _runMutation(
      'document:replace:$documentId',
      () async {
        final result = await _documentService.replaceDocument(
          documentId: documentId,
          token: token,
          payload: payload,
          fileBytes: fileBytes,
          fileName: fileName,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível substituir o documento.',
    );
  }

  Future<OfficialDocumentModel> publishDocument({
    required String token,
    required String documentId,
    required bool isVisibleToGuardian,
    required bool isVisibleToStudent,
  }) async {
    return _runMutation(
      'document:publish:$documentId',
      () async {
        final result = await _documentService.publishDocument(
          documentId,
          token,
          isVisibleToGuardian: isVisibleToGuardian,
          isVisibleToStudent: isVisibleToStudent,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível publicar o documento.',
    );
  }

  Future<OfficialDocumentModel> updateDocumentVisibility({
    required String token,
    required String documentId,
    bool? isVisibleToGuardian,
    bool? isVisibleToStudent,
  }) async {
    return _runMutation(
      'document:visibility:$documentId',
      () async {
        final result = await _documentService.updateVisibility(
          documentId,
          token,
          isVisibleToGuardian: isVisibleToGuardian,
          isVisibleToStudent: isVisibleToStudent,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível atualizar a visibilidade do documento.',
    );
  }

  Future<OfficialDocumentModel> cancelDocument({
    required String token,
    required String documentId,
    String? reason,
  }) async {
    return _runMutation(
      'document:cancel:$documentId',
      () async {
        final result = await _documentService.cancelDocument(
          documentId,
          token,
          reason: reason,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível cancelar o documento.',
    );
  }

  Future<OfficialDocumentModel> recordSchoolDownload({
    required String token,
    required String documentId,
  }) async {
    return _runMutation(
      'document:downloaded:$documentId',
      () async {
        final result = await _documentService.recordSchoolDownload(
          documentId,
          token,
        );
        await _refreshCurrentStudent(token);
        return result;
      },
      'Não foi possível registrar o download do documento.',
    );
  }

  Future<DownloadedOfficialDocumentFile> downloadSchoolFile({
    required String token,
    required String documentId,
  }) async {
    return _runMutation(
      'document:file:$documentId',
      () => _documentService.downloadSchoolFile(documentId, token),
      'Não foi possível baixar o documento oficial.',
      refreshAfter: false,
    );
  }

  Future<T> _runMutation<T>(
    String actionKey,
    Future<T> Function() action,
    String fallbackError, {
    bool refreshAfter = true,
  }) async {
    _busyActions.add(actionKey);
    _lastActionError = null;
    notifyListeners();

    try {
      final result = await action();
      if (!refreshAfter) {
        notifyListeners();
      }
      return result;
    } catch (error) {
      _lastActionError = _friendlyErrorMessage(error, fallbackError);
      notifyListeners();
      rethrow;
    } finally {
      _busyActions.remove(actionKey);
      notifyListeners();
    }
  }

  Future<void> _refreshCurrentStudent(String token) async {
    final studentId = _currentStudentId;
    if (studentId == null || studentId.trim().isEmpty) return;
    await loadForStudent(
      token: token,
      studentId: studentId,
      forceRefresh: true,
    );
  }

  void _upsertRequest(OfficialDocumentRequestModel request) {
    final index = _requests.indexWhere((item) => item.id == request.id);
    if (index >= 0) {
      _requests[index] = request;
    } else {
      _requests.add(request);
    }
  }

  void _upsertDocument(OfficialDocumentModel document) {
    final index = _documents.indexWhere((item) => item.id == document.id);
    if (index >= 0) {
      _documents[index] = document;
    } else {
      _documents.add(document);
    }
  }

  Map<String, dynamic>? _mapValue(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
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

  String? _stringValue(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  int _requestSort(
    OfficialDocumentRequestModel a,
    OfficialDocumentRequestModel b,
  ) {
    final aTime = a.createdAt ?? a.updatedAt ?? a.lastStatusChangedAt;
    final bTime = b.createdAt ?? b.updatedAt ?? b.lastStatusChangedAt;
    if (aTime != null && bTime != null) {
      final dateCompare = bTime.compareTo(aTime);
      if (dateCompare != 0) return dateCompare;
    }
    return b.id.compareTo(a.id);
  }

  int _documentSort(OfficialDocumentModel a, OfficialDocumentModel b) {
    final versionCompare = b.version.compareTo(a.version);
    if (versionCompare != 0) return versionCompare;

    final aTime =
        a.publishedAt ?? a.signedAt ?? a.createdAt ?? a.lastStatusChangedAt;
    final bTime =
        b.publishedAt ?? b.signedAt ?? b.createdAt ?? b.lastStatusChangedAt;
    if (aTime != null && bTime != null) {
      final dateCompare = bTime.compareTo(aTime);
      if (dateCompare != 0) return dateCompare;
    }

    return b.id.compareTo(a.id);
  }

  String _friendlyErrorMessage(Object error, String fallback) {
    var message = error.toString().trim();
    while (message.startsWith('Exception: ')) {
      message = message.substring('Exception: '.length).trim();
    }

    if (message.isEmpty || message == 'null') return fallback;

    const technicalMarkers = [
      'SocketException',
      'ClientException',
      'HandshakeException',
      'TimeoutException',
      'FormatException',
      'HttpException',
    ];

    if (technicalMarkers.any((marker) => message.contains(marker))) {
      return fallback;
    }

    return message;
  }
}
