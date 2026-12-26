import 'dart:typed_data';

import 'package:academyhub_mobile/model/user_model.dart';
import 'package:file_picker/file_picker.dart';

/// Partes comuns às telas que registram pagamento recebido por fora do banco.
const Map<String, String> externalPaymentMethodLabels = {
  'pix': 'Pix',
  'bank_transfer': 'Transferência bancária',
  'cash': 'Dinheiro',
  'card_machine': 'Cartão/maquininha',
  'other': 'Outro',
};

const int _maxReceiptBytes = 8 * 1024 * 1024;

class PaymentProofFile {
  final Uint8List bytes;
  final String name;
  final String mimeType;
  final int size;

  const PaymentProofFile({
    required this.bytes,
    required this.name,
    required this.mimeType,
    required this.size,
  });
}

/// Mesma regra da API: só administração e coordenação mexem no caixa sem banco.
bool canManageExternalPayments(User? user) {
  const allowed = {
    'admin',
    'coordenador',
    'coordenacao',
    'coordenação',
    'gestor',
    'diretor',
    'direcao',
    'direção',
  };
  return (user?.roles ?? const <String>[])
      .any((role) => allowed.contains(role.trim().toLowerCase()));
}

/// "1.250,90" -> 125090. Devolve null quando não é um valor positivo.
int? parseCurrencyToCents(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;

  if (value.contains(',')) {
    value = value.replaceAll('.', '').replaceAll(',', '.');
  }

  value = value.replaceAll(RegExp(r'[^0-9.]'), '');
  final parsed = double.tryParse(value);
  if (parsed == null || parsed <= 0) return null;
  return (parsed * 100).round();
}

String formatPaymentProofSize(int size) {
  if (size >= 1024 * 1024) {
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (size >= 1024) {
    return '${(size / 1024).toStringAsFixed(0)} KB';
  }
  return '$size bytes';
}

String _inferMimeType(PlatformFile file) {
  final extension =
      (file.extension ?? file.name.split('.').last).toLowerCase().trim();
  switch (extension) {
    case 'pdf':
      return 'application/pdf';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    default:
      return 'application/octet-stream';
  }
}

/// Devolve null quando a pessoa desiste; [warn] recebe o motivo da recusa.
Future<PaymentProofFile?> pickPaymentProof(
    void Function(String message) warn) async {
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
      withData: true,
    );

    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null || bytes.isEmpty) return null;

    if (file.size > _maxReceiptBytes) {
      warn('O comprovante deve ter no máximo 8 MB.');
      return null;
    }

    return PaymentProofFile(
      bytes: bytes,
      name: file.name,
      mimeType: _inferMimeType(file),
      size: file.size,
    );
  } catch (_) {
    warn('Não foi possível selecionar o comprovante.');
    return null;
  }
}
