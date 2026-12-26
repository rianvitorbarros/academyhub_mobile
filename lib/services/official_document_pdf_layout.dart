import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Layout único dos documentos oficiais do aluno. Cores, medidas e componentes
/// ficam só aqui: cada documento escolhe apenas os dados e o texto.

/// Cores e medidas (pt) do modelo-base aprovado.
abstract final class OfficialPdfStyle {
  static const primary = PdfColor.fromInt(0xFF283593);
  static const text = PdfColor.fromInt(0xFF1F2430);
  static const muted = PdfColor.fromInt(0xFF454B5A);
  static const line = PdfColor.fromInt(0xFFC9CEE4);
  static const completed = PdfColor.fromInt(0xFFEEF0FA);

  static const margin = pw.EdgeInsets.fromLTRB(36, 30, 36, 21);

  /// Versão compacta do documento padrão (recibo de três anos ou mais).
  static const compactMargin = pw.EdgeInsets.fromLTRB(36, 22, 36, 15);

  /// Histórico: as margens laterais são as mesmas de antes, para que as
  /// tabelas mantenham a largura.
  static const transcriptMargin = pw.EdgeInsets.fromLTRB(24, 16, 24, 10.5);
  static const transcriptLandscapeMargin =
      pw.EdgeInsets.fromLTRB(18, 16, 18, 10.5);

  static const logoSize = 63.0;
  static const compactLogoSize = 54.0;

  /// Altura mínima da identificação da escola. Mantém a faixa do título abaixo
  /// da etiqueta do ano mesmo sem logo ou com poucas linhas de texto.
  static const identificationHeight = 65.0;
  static const compactIdentificationHeight = 60.5;
  static const bandHeight = 35.25;
  static const compactBandHeight = 29.25;
  static const columnGap = 15.0;

  static const ribbonHeight = 27.0;
  static const ribbonCenter = 41.0;

  /// Espaço à direita do cabeçalho para o texto não encostar na etiqueta.
  static const ribbonReserve = 63.0;

  static const signatureWidth = 240.0;

  /// Altura livre acima da linha de assinatura, onde cai o carimbo digital.
  static const stampHeight = 42.0;

  static const bodySize = 12.0;
  static const bodyLeading = 1.65;
}

/// Os assinadores da web e do Windows procuram este link invisível para saber
/// onde pôr o carimbo digital.
const officialSignatureSlotUri = 'academyhub://document-digital-signature-slot';

/// Texto da etiqueta: "2026", ou "2026/27" quando há mais de um ano.
String? officialYearLabel(Iterable<int?> years) {
  final sorted =
      years.whereType<int>().where((year) => year > 0).toSet().toList()..sort();
  if (sorted.isEmpty) return null;
  if (sorted.length == 1) return '${sorted.first}';
  return '${sorted.first}/${(sorted.last % 100).toString().padLeft(2, '0')}';
}

/// Anos de quatro dígitos citados em [text] ("2026 e 2027").
List<int> yearsInText(String text) => RegExp(r'(?<!\d)(?:19|20)\d{2}(?!\d)')
    .allMatches(text)
    .map((match) => int.parse(match.group(0)!))
    .toList();

class OfficialPdfFonts {
  final pw.Font regular;
  final pw.Font medium;
  final pw.Font semiBold;
  final pw.Font bold;

  const OfficialPdfFonts({
    required this.regular,
    required this.medium,
    required this.semiBold,
    required this.bold,
  });

  static Future<OfficialPdfFonts> load() async {
    Future<pw.Font> font(String weight) async =>
        pw.Font.ttf(await rootBundle.load('lib/assets/Inter-$weight.ttf'));
    return OfficialPdfFonts(
      regular: await font('Regular'),
      medium: await font('Medium'),
      semiBold: await font('SemiBold'),
      bold: await font('Bold'),
    );
  }
}

/// O que os documentos mostram sobre a escola.
class OfficialPdfSchool {
  final String name;
  final String legalName;
  final String cnpj;
  final String address;
  final String phone;
  final String email;

  /// "Cidade/UF", para o local de emissão.
  final String location;
  final String authorizationProtocol;
  final String inepCode;
  final pw.ImageProvider? logo;

  const OfficialPdfSchool({
    required this.name,
    required this.legalName,
    required this.cnpj,
    required this.address,
    required this.phone,
    required this.email,
    required this.location,
    required this.authorizationProtocol,
    required this.inepCode,
    required this.logo,
  });
}

class OfficialPdfField {
  final String label;
  final String value;
  final int flex;
  final bool highlighted;

  const OfficialPdfField(
    this.label,
    this.value, {
    this.flex = 1,
    this.highlighted = false,
  });
}

class OfficialDocumentLayout {
  final OfficialPdfFonts fonts;
  final OfficialPdfSchool school;
  final pw.ImageProvider? seal;
  final DateTime issueDate;

  const OfficialDocumentLayout({
    required this.fonts,
    required this.school,
    required this.seal,
    required this.issueDate,
  });

  pw.TextStyle _style(
    pw.Font font,
    double size, [
    PdfColor color = OfficialPdfStyle.text,
  ]) =>
      pw.TextStyle(font: font, fontSize: size, color: color);

  // ------------------------------------------------------------- documento

  /// Documento padrão: cabeçalho, título e rodapé em todas as páginas e a
  /// assinatura no pé da última, junto dos [closingBlocks] últimos blocos.
  ///
  /// [compactBody] é a versão apertada, usada se a normal passar de uma página
  /// ou, com [preferCompact], desde o início. Ela recebe a proporção dos
  /// espaços, reduzida só quando isso basta para caber em uma página.
  Future<Uint8List> build({
    required String title,
    required String? trailing,
    required String? yearLabel,
    required List<pw.Widget> Function() body,
    List<pw.Widget> Function(double spacing)? compactBody,
    bool preferCompact = false,
    int closingBlocks = 1,
    String sector = 'Secretaria Escolar',
  }) async {
    var pageCount = 0;
    Future<Uint8List> render(
      List<pw.Widget> Function() body, {
      required bool compact,
    }) =>
        renderSheets((pdf, nextGuard) {
          final guard = nextGuard();
          pdf.addPage(pw.MultiPage(
            pageTheme: pageTheme(
              format: PdfPageFormat.a4,
              margin: compact
                  ? OfficialPdfStyle.compactMargin
                  : OfficialPdfStyle.margin,
              yearLabel: yearLabel,
            ),
            header: pageHeader(
              title: title,
              trailing: trailing,
              compact: compact,
            ),
            footer: (context) {
              pageCount = context.pagesCount;
              return footer(context);
            },
            build: (_) => guard.arrange(
              body(),
              _issueAndSignature(sector, compact: compact),
              closingBlocks: closingBlocks,
            ),
          ));
        });

    if (compactBody == null || !preferCompact) {
      final bytes = await render(body, compact: false);
      if (compactBody == null || pageCount == 1) return bytes;
    }
    late Uint8List compactBytes;
    for (final spacing in const [1.0, .7]) {
      final bytes = await render(() => compactBody(spacing), compact: true);
      if (pageCount == 1) return bytes;
      if (spacing == 1) compactBytes = bytes;
    }
    return compactBytes;
  }

  /// Gera o PDF e, se em alguma folha a assinatura ficar sozinha na última
  /// página ou o último bloco for partido ao meio, refaz com esse bloco inteiro
  /// na página seguinte. [compose] pede um controle por folha e é chamada de
  /// novo em cada tentativa: os widgets não podem ser reaproveitados.
  static Future<Uint8List> renderSheets(
    void Function(
      pw.Document pdf,
      OfficialSheetGuard Function() nextGuard,
    ) compose,
  ) async {
    final guards = <OfficialSheetGuard>[];
    while (true) {
      final pdf = pw.Document();
      var sheet = 0;
      compose(pdf, () {
        if (sheet == guards.length) guards.add(OfficialSheetGuard());
        return guards[sheet++];
      });
      final bytes = await pdf.save();
      // Cada folha pede no máximo uma nova tentativa.
      final retry = [for (final guard in guards) guard.needsNewAttempt()];
      if (!retry.contains(true)) return bytes;
    }
  }

  pw.PageTheme pageTheme({
    required PdfPageFormat format,
    required pw.EdgeInsets margin,
    required String? yearLabel,
  }) =>
      pw.PageTheme(
        pageFormat: format,
        margin: margin,
        buildBackground: yearLabel == null
            ? null
            : (_) => pw.FullPage(
                  ignoreMargins: true,
                  child: _yearRibbon(yearLabel),
                ),
      );

  // --------------------------------------------------------- etiqueta do ano

  pw.Widget _yearRibbon(String label) {
    const center = OfficialPdfStyle.ribbonCenter;
    // Metade da faixa medida ao longo das bordas da folha (45°).
    const half = OfficialPdfStyle.ribbonHeight / 2 * math.sqrt2;
    const box = center * 2;
    // Dois anos precisam de letra menor para ficar a 7 mm das bordas.
    final fontSize = label.length > 4 ? 12.0 : 18.0;

    return pw.Stack(children: [
      pw.Positioned.fill(
        child: pw.CustomPaint(
          painter: (canvas, size) => canvas
            ..setFillColor(OfficialPdfStyle.primary)
            ..moveTo(size.x - box - half, size.y)
            ..lineTo(size.x - box + half, size.y)
            ..lineTo(size.x, size.y - box + half)
            ..lineTo(size.x, size.y - box - half)
            ..closePath()
            ..fillPath(),
        ),
      ),
      pw.Positioned(
        top: 0,
        right: 0,
        child: pw.SizedBox(
          width: box,
          height: box,
          child: pw.Center(
            child: pw.Transform.rotate(
              angle: -math.pi / 4,
              child: pw.Text(
                label,
                style: _style(fonts.bold, fontSize, PdfColors.white),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  // --------------------------------------------------------------- cabeçalho

  /// Identificação da escola e faixa do título, repetidas em cada página.
  /// [compact] é a versão do histórico.
  pw.Widget Function(pw.Context) pageHeader({
    required String title,
    required String? trailing,
    bool compact = false,
  }) {
    int? firstPage;
    return (context) {
      firstPage ??= context.pageNumber;
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _schoolIdentification(compact: compact),
          pw.SizedBox(height: compact ? 8 : 14.5),
          _titleBand(title, trailing, compact: compact),
          // Na primeira página o próprio conteúdo define a distância.
          if (context.pageNumber > firstPage!) pw.SizedBox(height: 8),
        ],
      );
    };
  }

  pw.Widget _schoolIdentification({required bool compact}) {
    final logoSize =
        compact ? OfficialPdfStyle.compactLogoSize : OfficialPdfStyle.logoSize;
    final legalName = school.legalName.trim();
    final contacts = [school.phone.trim(), school.email.trim()]
        .where((value) => value.isNotEmpty)
        .join(' · ');
    final support = _style(fonts.regular, 9, OfficialPdfStyle.muted);

    return pw.ConstrainedBox(
      constraints: pw.BoxConstraints(
        minHeight: compact
            ? OfficialPdfStyle.compactIdentificationHeight
            : OfficialPdfStyle.identificationHeight,
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (school.logo != null) ...[
            pw.SizedBox(
              width: logoSize,
              height: logoSize,
              child: pw.Image(school.logo!, fit: pw.BoxFit.contain),
            ),
            pw.SizedBox(width: 15),
          ],
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  school.name.toUpperCase(),
                  style: _style(fonts.bold, 16.5, OfficialPdfStyle.primary),
                ),
                pw.SizedBox(height: compact ? 1.5 : 3),
                pw.Text(
                  [
                    if (legalName.isNotEmpty &&
                        legalName.toLowerCase() != school.name.toLowerCase())
                      legalName,
                    school.cnpj.trim().isEmpty
                        ? 'CNPJ não informado'
                        : 'CNPJ ${school.cnpj.trim()}',
                  ].join(' · '),
                  style: _style(fonts.medium, 9.75),
                ),
                pw.SizedBox(height: compact ? 3 : 4.5),
                pw.Text(school.address, style: support),
                if (contacts.isNotEmpty) ...[
                  pw.SizedBox(height: compact ? 2.5 : 4),
                  pw.Text(contacts, style: support),
                ],
              ],
            ),
          ),
          pw.SizedBox(width: OfficialPdfStyle.ribbonReserve),
        ],
      ),
    );
  }

  pw.Widget _titleBand(
    String title,
    String? trailing, {
    required bool compact,
  }) =>
      pw.Container(
        color: OfficialPdfStyle.primary,
        constraints: pw.BoxConstraints(
          minHeight: compact
              ? OfficialPdfStyle.compactBandHeight
              : OfficialPdfStyle.bandHeight,
        ),
        padding: const pw.EdgeInsets.symmetric(horizontal: 13.5, vertical: 5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: pw.Text(
                title,
                style: _style(fonts.bold, 13.5, PdfColors.white),
              ),
            ),
            if (trailing != null) ...[
              pw.SizedBox(width: 12),
              pw.Text(
                trailing,
                style: _style(fonts.medium, 9.75, PdfColors.white),
              ),
            ],
          ],
        ),
      );

  // ------------------------------------------------------------------- dados

  pw.Widget sectionTitle(String title) => pw.Text(
        title,
        style: _style(fonts.bold, 10.5, OfficialPdfStyle.primary),
      );

  /// Põe um texto de tamanho [size] na mesma linha de base do vizinho maior,
  /// quando os dois se alinham pelo pé.
  pw.Widget _baseline(double size, double neighborSize, pw.Widget child) =>
      pw.Padding(
        // Descida da Inter abaixo da linha de base.
        padding: pw.EdgeInsets.only(bottom: (neighborSize - size) * .2412),
        child: child,
      );

  /// Título da seção com a linha azul e, abaixo, [children].
  pw.Widget section(
    String title,
    List<pw.Widget> children, {
    String? trailing,
    double topGap = 20,
  }) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.SizedBox(height: topGap),
          if (trailing == null)
            sectionTitle(title)
          else
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Expanded(child: sectionTitle(title)),
                _baseline(
                  9,
                  10.5,
                  pw.Text(
                    trailing,
                    style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
                  ),
                ),
              ],
            ),
          pw.SizedBox(height: 5.5),
          pw.Container(height: 1.5, color: OfficialPdfStyle.primary),
          ...children,
        ],
      );

  pw.Widget thinLine() =>
      pw.Container(height: .75, color: OfficialPdfStyle.line);

  /// Seção de dados: uma linha fina abaixo de cada fileira, sem caixinhas.
  pw.Widget dataSection(
    String title,
    List<List<OfficialPdfField>> rows, {
    double topGap = 20,
    bool dense = false,
  }) =>
      section(
        title,
        [
          for (final row in rows) ...[
            pw.Padding(
              padding: dense
                  ? const pw.EdgeInsets.only(top: 5.5, bottom: 6)
                  : const pw.EdgeInsets.only(top: 7.75, bottom: 8.5),
              // Um campo sozinho pode continuar na página seguinte.
              child: row.length == 1
                  ? _field(row.single)
                  : pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        for (final (index, field) in row.indexed) ...[
                          if (index > 0)
                            pw.SizedBox(width: OfficialPdfStyle.columnGap),
                          pw.Expanded(flex: field.flex, child: _field(field)),
                        ],
                      ],
                    ),
            ),
            thinLine(),
          ],
        ],
        topGap: topGap,
      );

  pw.Widget _field(OfficialPdfField field) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            field.label,
            style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
          ),
          pw.SizedBox(height: 2.75),
          pw.Text(
            field.value,
            style: _style(
              fonts.semiBold,
              11.25,
              field.highlighted
                  ? OfficialPdfStyle.primary
                  : OfficialPdfStyle.text,
            ),
          ),
        ],
      );

  /// Números em destaque lado a lado (resumo de frequência).
  pw.Widget figures(List<(String value, String label)> items) => pw.Row(
        children: [
          for (final (index, (value, label)) in items.indexed)
            pw.Expanded(
              child: pw.Container(
                padding: pw.EdgeInsets.only(
                  left: index == 0 ? 0 : 13,
                  top: 9,
                  bottom: 10.5,
                ),
                decoration: index == 0
                    ? null
                    : const pw.BoxDecoration(
                        border: pw.Border(
                          left: pw.BorderSide(
                            color: OfficialPdfStyle.line,
                            width: .75,
                          ),
                        ),
                      ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      value,
                      style: _style(fonts.bold, 19.5, OfficialPdfStyle.primary),
                    ),
                    pw.Text(
                      label,
                      style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );

  /// "Rótulo: valor" em uma linha, com linha fina abaixo.
  pw.Widget inlineField(String label, String value) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 8.6),
            child: pw.RichText(
              text: pw.TextSpan(
                style: _style(fonts.regular, 10.5),
                children: [
                  pw.TextSpan(text: '$label: '),
                  pw.TextSpan(text: value, style: _style(fonts.bold, 10.5)),
                ],
              ),
            ),
          ),
          thinLine(),
        ],
      );

  /// Valor grande com o complemento ao lado (recibo).
  pw.Widget amount(
    String value,
    String description, {
    double topGap = 18.75,
  }) =>
      pw.Padding(
        padding: pw.EdgeInsets.only(top: topGap),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              value,
              style: _style(fonts.bold, 25.5, OfficialPdfStyle.primary),
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3.4),
                child: pw.Text(
                  description,
                  style: _style(fonts.regular, 11.25, OfficialPdfStyle.muted),
                ),
              ),
            ),
          ],
        ),
      );

  /// Pagamentos de um ano, seis por linha: mês, data e valor (recibo).
  pw.Widget yearBlock({
    required String year,
    required String count,
    required String subtotal,
    required List<(String month, String date, String value)> cells,
    double? compactSpacing,
  }) {
    const columns = 6;
    const gap = 4.5;
    final spacing = compactSpacing ?? 1;
    final compact = compactSpacing != null;

    pw.Widget cell((String, String, String) data) {
      final (month, date, value) = data;
      return pw.Container(
        padding: compact
            ? pw.EdgeInsets.fromLTRB(7.5, 4.6 * spacing, 7.5, 5.7 * spacing)
            : const pw.EdgeInsets.fromLTRB(7.5, 7.8, 7.5, 8.9),
        decoration: pw.BoxDecoration(
          color: OfficialPdfStyle.completed,
          border: pw.Border.all(color: OfficialPdfStyle.primary, width: .75),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    month,
                    style: _style(fonts.bold, 10.5, OfficialPdfStyle.primary),
                  ),
                ),
                _baseline(
                  9,
                  10.5,
                  pw.Text(
                    date,
                    style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 1.5),
            pw.Text(value, style: _style(fonts.semiBold, 9.75)),
          ],
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.SizedBox(height: compact ? 8.4 * spacing : 11.6),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Text(
                year,
                style: _style(fonts.bold, 13.5, OfficialPdfStyle.primary),
              ),
            ),
            _baseline(
              9.75,
              13.5,
              pw.RichText(
                text: pw.TextSpan(
                  style: _style(fonts.regular, 9.75, OfficialPdfStyle.muted),
                  children: [
                    pw.TextSpan(text: '$count · '),
                    pw.TextSpan(
                      text: subtotal,
                      style: _style(fonts.bold, 9.75),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        for (var start = 0; start < cells.length; start += columns) ...[
          pw.SizedBox(height: start == 0 ? 5 : gap),
          pw.Row(children: [
            for (var column = 0; column < columns; column++) ...[
              if (column > 0) pw.SizedBox(width: gap),
              // Sem caixinha vazia: o resto da linha fica em branco.
              pw.Expanded(
                child: start + column < cells.length
                    ? cell(cells[start + column])
                    : pw.SizedBox(),
              ),
            ],
          ]),
        ],
      ],
    );
  }

  /// Uma cobrança por linha: descrição, data e valor (recibo).
  pw.Widget itemLine(
    String description,
    String date,
    String value, {
    required bool compact,
  }) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Padding(
            padding: pw.EdgeInsets.symmetric(vertical: compact ? 4 : 6),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    description,
                    style: _style(fonts.semiBold, 9.75),
                  ),
                ),
                pw.SizedBox(width: OfficialPdfStyle.columnGap),
                pw.Text(
                  date,
                  style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
                ),
                pw.SizedBox(
                  width: 90,
                  child: pw.Text(
                    value,
                    textAlign: pw.TextAlign.right,
                    style: _style(fonts.semiBold, 9.75),
                  ),
                ),
              ],
            ),
          ),
          thinLine(),
        ],
      );

  /// Situação em destaque e as etapas do ano (transferência).
  pw.Widget stages({
    required String situation,
    required String summary,
    required List<(String name, String status, bool completed)> items,
  }) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.SizedBox(height: 8.75),
          pw.RichText(
            text: pw.TextSpan(children: [
              pw.TextSpan(
                text: '${situation.toUpperCase()}   ',
                style: _style(fonts.bold, 15, OfficialPdfStyle.primary),
              ),
              pw.TextSpan(
                text: summary,
                style: _style(fonts.regular, 9.75, OfficialPdfStyle.muted),
              ),
            ]),
          ),
          pw.SizedBox(height: 9),
          pw.Row(children: [
            for (final (index, (name, status, completed)) in items.indexed) ...[
              if (index > 0) pw.SizedBox(width: 6),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.fromLTRB(9.75, 7.75, 6, 8.25),
                  decoration: pw.BoxDecoration(
                    color: completed ? OfficialPdfStyle.completed : null,
                    border: pw.Border.all(
                      color: completed
                          ? OfficialPdfStyle.primary
                          : OfficialPdfStyle.line,
                      width: .75,
                    ),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        name,
                        style: _style(
                          fonts.bold,
                          9.75,
                          completed
                              ? OfficialPdfStyle.primary
                              : OfficialPdfStyle.text,
                        ),
                      ),
                      pw.SizedBox(height: 1),
                      pw.Text(
                        status,
                        style: _style(
                          fonts.regular,
                          9,
                          completed
                              ? OfficialPdfStyle.text
                              : OfficialPdfStyle.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ]),
        ],
      );

  /// Tabela com cabeçalho azul, repetido quando ela passa de uma página.
  pw.Widget table({
    required List<String> headers,
    required List<List<String>> rows,
    required List<double> widths,
    int? rightAlignedColumn,
  }) {
    pw.Widget cell(int column, String value, pw.TextStyle style) => pw.Padding(
          padding: pw.EdgeInsets.fromLTRB(
            7.5,
            2.7,
            column == rightAlignedColumn ? 20 : 0,
            2.7,
          ),
          child: pw.Text(
            value,
            textAlign: column == rightAlignedColumn
                ? pw.TextAlign.right
                : pw.TextAlign.left,
            style: style,
          ),
        );

    return pw.Table(
      columnWidths: {
        for (final (index, width) in widths.indexed)
          index: pw.FlexColumnWidth(width),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: OfficialPdfStyle.primary),
          children: [
            for (final (index, header) in headers.indexed)
              cell(
                index,
                header,
                _style(fonts.semiBold, 9.75, PdfColors.white),
              ),
          ],
        ),
        for (final row in rows)
          pw.TableRow(
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: OfficialPdfStyle.line, width: .75),
              ),
            ),
            children: [
              for (final (index, value) in row.indexed)
                cell(
                  index,
                  value,
                  _style(index == 0 ? fonts.semiBold : fonts.regular, 9.75),
                ),
            ],
          ),
      ],
    );
  }

  // ------------------------------------------------------------------- texto

  /// Parágrafos à esquerda. [terms] saem em negrito em cada parágrafo de
  /// [highlightedParagraphs] (todos, se omitido).
  List<pw.Widget> paragraphs(
    List<String> texts, {
    List<String> terms = const [],
    Set<int>? highlightedParagraphs,
    double size = OfficialPdfStyle.bodySize,
    double leading = OfficialPdfStyle.bodyLeading,
    double topGap = 22,
    double gap = 15.5,
  }) {
    final base = _style(fonts.regular, size).copyWith(
      // A linha da Inter já ocupa 1,21 do tamanho da letra.
      lineSpacing: size * (leading - 1.21),
    );
    final bold = pw.TextStyle(font: fonts.bold);
    return [
      for (final (index, text) in texts.indexed)
        pw.Padding(
          padding: pw.EdgeInsets.only(top: index == 0 ? topGap : gap),
          child: pw.RichText(
            textAlign: pw.TextAlign.left,
            text: pw.TextSpan(
              style: base,
              children: highlightedParagraphs?.contains(index) ?? true
                  ? _highlight(text, terms, bold)
                  : [pw.TextSpan(text: text)],
            ),
          ),
        ),
    ];
  }

  /// Aplica [style] a cada ocorrência de [terms] em [text]; o termo mais longo
  /// vence quando dois começam no mesmo ponto.
  static List<pw.TextSpan> _highlight(
    String text,
    List<String> terms,
    pw.TextStyle style,
  ) {
    final candidates = terms
        .map((term) => term.trim())
        .where((term) => term.length > 1)
        .toSet()
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (candidates.isEmpty) return [pw.TextSpan(text: text)];
    // A pontuação vai junto com o termo, para não abrir a linha seguinte.
    final pattern =
        RegExp('(?:${candidates.map(RegExp.escape).join('|')})[,.;:)]*');
    final spans = <pw.TextSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(pw.TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(pw.TextSpan(text: match.group(0), style: style));
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(pw.TextSpan(text: text.substring(cursor)));
    }
    return spans;
  }

  // --------------------------------------------------- emissão e assinatura

  String get _issueLine =>
      '${school.location}, ${DateFormat("dd 'de' MMMM 'de' yyyy", 'pt_BR').format(issueDate)}.';

  /// Área livre do carimbo com a linha de assinatura logo abaixo.
  pw.Widget _signatureLine({bool withStamp = true}) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          if (withStamp)
            pw.UrlLink(
              destination: officialSignatureSlotUri,
              // A largura precisa ser explícita: sem ela o quadro fica com
              // largura zero e o assinador põe o carimbo fora do lugar.
              child: pw.SizedBox(
                width: double.infinity,
                height: OfficialPdfStyle.stampHeight,
              ),
            )
          else
            pw.SizedBox(height: OfficialPdfStyle.stampHeight),
          pw.Container(height: .75, color: OfficialPdfStyle.text),
        ],
      );

  pw.Widget _issueAndSignature(String sector, {required bool compact}) {
    pw.Widget info(String label, String value) => pw.RichText(
          text: pw.TextSpan(
            style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
            children: [
              pw.TextSpan(text: '$label: '),
              pw.TextSpan(text: value, style: _style(fonts.bold, 9)),
            ],
          ),
        );
    final protocol = school.authorizationProtocol.trim();
    final inepCode = school.inepCode.trim();

    return pw.Padding(
      padding: pw.EdgeInsets.only(
        top: compact ? 6 : 14,
        bottom: compact ? 9 : 18,
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(_issueLine, style: _style(fonts.regular, 11.25)),
                pw.SizedBox(height: 12.5),
                info(
                  'Ato de autorização',
                  protocol.isEmpty ? 'Não informado' : protocol.toUpperCase(),
                ),
                if (inepCode.isNotEmpty) ...[
                  pw.SizedBox(height: 2.7),
                  info('Código INEP', inepCode),
                ],
              ],
            ),
          ),
          pw.SizedBox(width: 24),
          pw.SizedBox(
            width: OfficialPdfStyle.signatureWidth,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _signatureLine(),
                pw.SizedBox(height: 6.25),
                pw.Text(
                  'Assinatura e carimbo da instituição',
                  textAlign: pw.TextAlign.center,
                  style: _style(fonts.semiBold, 9.75),
                ),
                pw.SizedBox(height: 1),
                pw.Text(
                  '$sector · ${school.name}',
                  textAlign: pw.TextAlign.center,
                  style: _style(fonts.regular, 9, OfficialPdfStyle.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Assinaturas do histórico: secretaria, direção e a digital, com o carimbo.
  pw.Widget transcriptSignatures() {
    pw.Widget signature(String label, int flex, {bool withStamp = false}) =>
        pw.Expanded(
          flex: flex,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _signatureLine(withStamp: withStamp),
              pw.SizedBox(height: 3.25),
              pw.Text(
                label,
                textAlign: pw.TextAlign.center,
                style: _style(fonts.semiBold, 9),
              ),
            ],
          ),
        );

    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 3, bottom: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            _issueLine,
            textAlign: pw.TextAlign.right,
            style: _style(fonts.regular, 9.75),
          ),
          pw.SizedBox(height: 2),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              signature('Secretaria Escolar', 288),
              pw.SizedBox(width: 15),
              signature('Direção', 288),
              pw.SizedBox(width: 15),
              signature('Assinatura digital', 435, withStamp: true),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ rodapé

  pw.Widget footer(pw.Context context) => _footer(context, const [], 7.5);

  /// Rodapé do histórico, que também leva o INEP e o ato de autorização.
  pw.Widget transcriptFooter(pw.Context context) => _footer(
        context,
        [
          if (school.inepCode.trim().isNotEmpty)
            'INEP ${school.inepCode.trim()}',
          if (school.authorizationProtocol.trim().isNotEmpty)
            'Ato ${school.authorizationProtocol.trim()}',
        ],
        4.5,
      );

  pw.Widget _footer(pw.Context context, List<String> details, double gap) {
    final style = _style(fonts.regular, 9, OfficialPdfStyle.muted);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        thinLine(),
        pw.SizedBox(height: gap),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (seal != null) ...[
              pw.SizedBox(
                width: 16.5,
                height: 14.25,
                child: pw.Image(seal!, fit: pw.BoxFit.contain),
              ),
              pw.SizedBox(width: 7.5),
            ],
            pw.Expanded(
              child: pw.Text(
                ['Documento gerado via sistema Academy Hub', ...details]
                    .join(' · '),
                style: style,
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Text(
              'Página ${context.pageNumber} de ${context.pagesCount}',
              style: style,
            ),
          ],
        ),
      ],
    );
  }
}

/// Controla onde caem os últimos blocos e a assinatura de uma folha.
class OfficialSheetGuard {
  bool _breakBeforeClosing = false;
  int? _closingStart;
  int? _closingEnd;
  int? _signaturePage;

  /// Conteúdo da folha com [signature] no pé da última página. Os
  /// [closingBlocks] últimos blocos de [body] ficam na página da assinatura.
  List<pw.Widget> arrange(
    List<pw.Widget> body,
    pw.Widget? signature, {
    int closingBlocks = 1,
  }) {
    final closing = body.length - closingBlocks;
    return [
      ...body.take(closing),
      if (_breakBeforeClosing) pw.NewPage(),
      for (final block in body.skip(closing))
        _PageProbe((page) {
          _closingStart ??= page;
          _closingEnd = page;
        }, block),
      if (signature != null) ...[
        pw.Spacer(),
        _PageProbe(
          (page) => _signaturePage = page,
          pw.Inseparable(child: signature),
        ),
      ],
    ];
  }

  /// Os últimos blocos foram separados ou a assinatura ficou longe deles?
  bool needsNewAttempt() {
    final start = _closingStart ?? 0;
    final retry = !_breakBeforeClosing &&
        ((_closingEnd ?? 0) > start || (_signaturePage ?? 0) > start);
    _breakBeforeClosing |= retry;
    _closingStart = _closingEnd = _signaturePage = null;
    return retry;
  }
}

class _PageProbe extends pw.SingleChildWidget {
  final void Function(int page) onPage;

  _PageProbe(this.onPage, pw.Widget child) : super(child: child);

  @override
  void paint(pw.Context context) {
    super.paint(context);
    onPage(context.pageNumber);
    paintChild(context);
  }
}
