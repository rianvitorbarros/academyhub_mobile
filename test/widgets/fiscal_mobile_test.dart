import 'dart:convert';

import 'package:academyhub_mobile/model/fiscal_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/screens/fiscal/fiscal_settings_screen.dart';
import 'package:academyhub_mobile/services/fiscal_service.dart';
import 'package:academyhub_mobile/widgets/fiscal/fiscal_document_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _config({Map<String, dynamic>? certificate}) => {
      'issuer': {'legalName': 'COLEGIO A SEMENTINHA LTDA', 'cnpj': '45588698000146', 'municipalRegistration': '123', 'ibgeCityCode': '1505536'},
      'environment': 'homologation',
      'provider': 'national',
      'taxation': {'taxRegime': 'simples_nacional', 'nationalTaxCode': '080101', 'issRate': 2, 'issWithheld': false},
      'numbering': {'series': '1', 'nextNumber': 1},
      'certificate': certificate,
      'readiness': {
        'items': [
          {'key': 'issuer_identity', 'label': 'Razão social e CNPJ', 'done': true},
          {'key': 'certificate', 'label': 'Certificado digital válido', 'done': certificate != null},
        ],
        'canIssueProduction': false,
        'canIssueNationalTest': certificate != null,
        'nationalMissing': certificate == null ? ['Certificado digital válido'] : [],
      },
    };

Map<String, dynamic> _document({String status = 'issued'}) => {
      'id': 'd1',
      'status': status,
      'environment': 'homologation',
      'provider': 'national',
      'number': status == 'issued' ? '27' : null,
      'accessKey': status == 'issued' ? '1505536211222333000181000000000002712345678901234' : null,
      'student': {'fullName': 'João Pedro'},
      'taker': {'name': 'Maria Oliveira'},
      'amountCents': 85000,
      'competence': '2026-11',
      'description': 'Mensalidade',
      'issuedAt': '2026-12-21T15:00:00.000Z',
      'rejection': status == 'rejected' ? {'code': 'E0037', 'message': 'E0037: Município sem convênio.'} : null,
    };

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Widget _app(Widget child) => ChangeNotifierProvider<AuthProvider>(
      create: (_) => AuthProvider(),
      child: MaterialApp(home: child),
    );

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('o modelo da previa acha a nota que ja existe para a cobranca', () {
    final preview = FiscalPreview.fromJson({
      'environment': 'homologation',
      'provider': 'national',
      'invoiceIssues': [
        {'code': 'INVOICE_ALREADY_HAS_DOCUMENT', 'message': 'Já tem nota', 'fiscalDocumentId': 'd9'}
      ],
      'canIssue': false,
    });
    expect(preview.existingDocumentId, 'd9');
  });

  testWidgets('configuracao mostra o checklist e testa a conexao com a Receita', (tester) async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path.endsWith('/config')) {
        return _json(_config(certificate: {
          'subject': 'COLEGIO A SEMENTINHA LTDA:45588698000146',
          'taxId': '45588698000146',
          'validUntil': '2027-08-01T00:00:00.000Z',
          'matchesSchoolCnpj': true,
        }));
      }
      if (request.url.path.endsWith('/documents')) return _json({'items': [_document()], 'total': 1});
      if (request.url.path.endsWith('/check-connection')) {
        return _json({'ok': true, 'environment': 'homologation', 'cityAgreement': true});
      }
      return _json({}, 404);
    });

    await tester.pumpWidget(_app(FiscalSettingsScreen(service: FiscalService(client: client))));
    await tester.pumpAndSettle();

    expect(find.text('Ambiente de testes da Receita'), findsOneWidget);
    expect(find.text('Já dá para emitir no ambiente de testes da Receita.'), findsOneWidget);
    expect(find.text('COLEGIO A SEMENTINHA LTDA'), findsWidgets);

    await tester.dragUntilVisible(find.text('Testar conexão'), find.byType(ListView).first, const Offset(0, -200));
    await tester.ensureVisible(find.text('Testar conexão'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Testar conexão'));
    await tester.pumpAndSettle();
    expect(find.text('Conexão com a Receita funcionando', skipOffstage: false), findsOneWidget);
    expect(requests, contains('POST /api/fiscal/config/check-connection'));

    await tester.tap(find.text('Notas emitidas'));
    await tester.pumpAndSettle();
    expect(find.text('NFS-e 27'), findsOneWidget);
  });

  testWidgets('emissao pela cobranca paga: previa, envio e PDF', (tester) async {
    var issued = false;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/documents/preview')) {
        return _json({
          'environment': 'homologation',
          'provider': 'national',
          'taker': {'name': 'Maria Oliveira', 'cpf': '52998224725', 'relationship': 'Mãe'},
          'takerIssues': [],
          'invoiceIssues': [],
          'warnings': [],
          'documents': [
            {'amountCents': 85000, 'discountCents': 0, 'lateFeesCents': 0, 'competence': '2026-11', 'description': 'Prestação de serviços educacionais'}
          ],
          'totalAmountCents': 85000,
          'canIssue': true,
        });
      }
      if (path.endsWith('/documents') && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map;
        expect(body['invoiceIds'], ['i1']);
        issued = true;
        return _json({'documents': [_document()], 'conflicts': []}, 201);
      }
      return _json({}, 404);
    });

    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => showFiscalInvoiceSheet(context,
                studentId: 's1', invoiceId: 'i1', service: FiscalService(client: client)),
            child: const Text('abrir'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Emitir nota fiscal'), findsOneWidget);
    expect(find.textContaining('Maria Oliveira'), findsOneWidget);
    final button = find.textContaining('Emitir nota de');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(issued, isTrue);
    expect(find.text('NFS-e nº 27'), findsOneWidget);
    expect(find.text('Nota autorizada no ambiente de testes da Receita'), findsOneWidget);
    expect(find.text('Abrir PDF da nota'), findsOneWidget);
    expect(find.text('Cancelar nota'), findsOneWidget);
  });

  testWidgets('nota recusada mostra o motivo da Receita e permite reenviar', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/documents/d1')) return _json(_document(status: 'rejected'));
      return _json({}, 404);
    });
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: ElevatedButton(
          onPressed: () => showFiscalDocumentSheet(context, documentId: 'd1', service: FiscalService(client: client)),
          child: const Text('abrir'),
        ),
      ),
    )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('A nota foi recusada'), findsOneWidget);
    expect(find.textContaining('E0037'), findsOneWidget);
    expect(find.text('Corrigi, enviar de novo'), findsOneWidget);
  });
}
