import 'package:academyhub_mobile/model/fiscal_model.dart';
import 'package:academyhub_mobile/services/official_document_mobile_file_service.dart';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_phosphor_icons/flutter_phosphor_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' as intl;

/// Pecas visuais da nota fiscal compartilhadas entre a configuracao e a emissao.
class FiscalColors {
  static const navy = Color(0xFF26307A);
  static const green = Color(0xFF047857);
  static const amber = Color(0xFFB45309);
  static const red = Color(0xFFB91C1C);
  static const slate = Color(0xFF475569);
}

String formatCents(int cents) =>
    intl.NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$').format(cents / 100);

const _months = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

String formatCompetence(String competence) {
  final parts = competence.split('-');
  if (parts.length < 2) return competence;
  final month = int.tryParse(parts[1]) ?? 0;
  return month >= 1 && month <= 12 ? '${_months[month - 1]}/${parts[0]}' : competence;
}

/// Faixa que deixa claro onde a nota sera emitida (teste x valor fiscal).
class FiscalEnvironmentBanner extends StatelessWidget {
  final String environment;
  final String provider;

  const FiscalEnvironmentBanner({super.key, required this.environment, required this.provider});

  @override
  Widget build(BuildContext context) {
    final production = environment == 'production';
    final simulated = provider == 'simulated';
    final color = production ? FiscalColors.green : FiscalColors.amber;
    final title = production
        ? 'Produção: notas com valor fiscal'
        : simulated
            ? 'Emissor de testes do AcademyHub'
            : 'Ambiente de testes da Receita';
    final subtitle = production
        ? 'As notas vão para a Receita e para a prefeitura de verdade.'
        : simulated
            ? 'Nada é enviado à Receita. Serve para conferir textos e valores.'
            : 'As notas vão para a Receita, mas sem valor fiscal.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(production ? PhosphorIcons.shield_check_fill : PhosphorIcons.flask_fill, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13.5, color: color)),
                const SizedBox(height: 2),
                Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: FiscalColors.slate)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FiscalStatusChip extends StatelessWidget {
  final FiscalDocument document;

  const FiscalStatusChip({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    late final Color color;
    late final String label;
    switch (document.status) {
      case 'issued':
        color = FiscalColors.green;
        label = 'Emitida';
        break;
      case 'canceled':
        color = FiscalColors.slate;
        label = 'Cancelada';
        break;
      case 'rejected':
        color = FiscalColors.red;
        label = 'Recusada';
        break;
      default:
        color = FiscalColors.amber;
        label = 'Processando';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

/// Caixa de aviso com lista de pendencias.
class FiscalNotice extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final List<String> lines;

  const FiscalNotice({super.key, required this.icon, required this.color, required this.title, this.lines = const []});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13, color: color)),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• $line', style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.slate)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Abre o PDF da nota no aparelho (no navegador, baixa o arquivo).
Future<void> openFiscalPdf(BuildContext context, Future<Uint8List> Function() download, String fileName) async {
  final messenger = ScaffoldMessenger.of(context);
  final files = OfficialDocumentMobileFileService();
  try {
    final bytes = await download();
    // No navegador, abrir aba depois de esperar a rede e bloqueado (Safari): baixa o arquivo.
    if (kIsWeb) {
      await files.shareOrSavePdf(bytes: bytes, fileName: fileName);
      return;
    }
    final result = await files.openPdf(bytes: bytes, fileName: fileName);
    if (!result.success) await files.shareOrSavePdf(bytes: bytes, fileName: fileName);
  } on FiscalApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Não foi possível abrir o PDF.')));
  }
}
