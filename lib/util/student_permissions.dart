import 'package:academyhub_mobile/services/student_fiscal_service.dart';

/// O que o perfil pode fazer na ficha do aluno, espelhando a API.
class StudentPermissions {
  final List<String> _roles;
  const StudentPermissions(this._roles);

  static const _offices = {'staff', 'secretaria', 'secretario'};
  static const _portalManagers = {
    'admin', 'administrador', 'coordenador', 'gestor', 'diretor', //
    'secretaria',
  };

  static String _plain(String role) => role
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[ãâá]'), 'a')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp('[éê]'), 'e');

  /// Emitir e consultar notas, ver XML e PDF e assinar documentos.
  bool get issueNotes => FiscalPermissions.canIssue(_roles);

  /// Cancelar nota, dar baixa manual, registrar pagamento e estornar.
  bool get manageFinance => FiscalPermissions.canManage(_roles);

  /// Pré-matricular para o próximo ano.
  bool get preEnroll =>
      manageFinance || _roles.map(_plain).any(_offices.contains);

  /// Ver e gerar acesso dos responsáveis ao portal.
  bool get portalAccess => _roles.map(_plain).any(_portalManagers.contains);

  /// Mudar notas e histórico escolar.
  bool get editGrades =>
      _roles.map(_plain).any(const {'admin', 'coordenador', 'staff'}.contains);
}
