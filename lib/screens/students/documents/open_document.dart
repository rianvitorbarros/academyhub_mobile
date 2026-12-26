import 'package:academyhub_mobile/model/official_document_models.dart';
import 'package:academyhub_mobile/screens/students/documents/document_drafts.dart';
import 'package:academyhub_mobile/screens/students/documents/document_page.dart';
import 'package:academyhub_mobile/screens/students/documents/payment_documents.dart';
import 'package:academyhub_mobile/screens/students/documents/transcript_page.dart';
import 'package:academyhub_mobile/screens/students/documents/transfer_page.dart';
import 'package:academyhub_mobile/screens/students/student_file.dart';
import 'package:academyhub_mobile/widgets/kit/app_kit.dart';
import 'package:flutter/material.dart';

/// Abre a emissão de um dos nove tipos, pedindo antes só o que ele precisa.
Future<void> openDocument(BuildContext context, StudentFile file, String type,
    {OfficialDocumentRequestModel? request}) async {
  // Um pedido em andamento do mesmo tipo é atendido por este documento.
  request ??= file.openRequests
      .where((item) =>
          item.documentType == type &&
          item.status != OfficialDocumentRequestStatuses.signed)
      .firstOrNull;
  final drafts = DocumentDrafts(file);
  DocumentPage page(Future<DocumentDraft> Function() build) =>
      DocumentPage(file: file, type: type, request: request, build: build);

  final Widget screen;
  switch (type) {
    case OfficialStudentDocumentTypes.enrollmentConfirmation:
      screen = page(drafts.enrollmentConfirmation);
    case OfficialStudentDocumentTypes.enrollmentStatus:
      screen = page(drafts.enrollmentStatus);
    case OfficialStudentDocumentTypes.schoolAttendanceDeclaration:
      screen = page(drafts.attendance);
    case OfficialStudentDocumentTypes.nothingPending:
      screen = page(drafts.nothingPending);
    case OfficialStudentDocumentTypes.preEnrollmentDeclaration:
      screen = page(drafts.preEnrollment);
    case OfficialStudentDocumentTypes.incomeTax:
      screen = PaymentDocumentPage.incomeTax(file: file, request: request);
    case OfficialStudentDocumentTypes.paymentReceipt:
      screen = PaymentDocumentPage.receipt(file: file, request: request);
    case OfficialStudentDocumentTypes.schoolTranscript:
      screen = TranscriptPage(file: file, request: request);
    case OfficialStudentDocumentTypes.transferDeclaration:
      try {
        drafts.checkTransfer();
      } catch (error) {
        showAppError(context, error);
        return;
      }
      screen = TransferPage(
        studentName: file.student.fullName,
        loadTerms: drafts.transferTerms,
        onDone: (context, options) => Navigator.of(context).pushReplacement(
            appPageRoute<void>(page(() => drafts.transfer(options)))),
      );
    default:
      showAppMessage(context, 'Este tipo de documento não é gerado pelo app.',
          error: true);
      return;
  }
  await openAppPage<void>(context, screen);
}
