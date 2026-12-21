import 'package:academyhub_mobile/model/fiscal_model.dart';
import 'package:academyhub_mobile/providers/auth_provider.dart';
import 'package:academyhub_mobile/services/fiscal_service.dart';
import 'package:academyhub_mobile/widgets/fiscal/fiscal_document_sheet.dart';
import 'package:academyhub_mobile/widgets/fiscal/fiscal_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_phosphor_icons/flutter_phosphor_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' as intl;
import 'package:provider/provider.dart';

/// Nota Fiscal no celular: configuracao da escola, certificado digital e
/// lista das notas emitidas.
class FiscalSettingsScreen extends StatefulWidget {
  final FiscalService? service;

  const FiscalSettingsScreen({super.key, this.service});

  @override
  State<FiscalSettingsScreen> createState() => _FiscalSettingsScreenState();
}

const _regimes = <String, String>{
  'simples_nacional': 'Simples Nacional (ME/EPP)',
  'mei': 'MEI',
  'lucro_presumido': 'Lucro Presumido',
  'lucro_real': 'Lucro Real',
};

class _FiscalSettingsScreenState extends State<FiscalSettingsScreen> {
  late final FiscalService _service = widget.service ?? FiscalService();

  FiscalConfig? _config;
  String? _loadError;
  bool _saving = false;
  bool _checking = false;
  FiscalConnectionCheck? _check;

  List<FiscalDocument>? _documents;
  String? _documentsError;

  final _ibge = TextEditingController();
  final _taxCode = TextEditingController();
  final _nbs = TextEditingController();
  final _issRate = TextEditingController();
  final _series = TextEditingController();
  final _nextNumber = TextEditingController();
  String? _regime;
  bool _issWithheld = false;

  String get _token => Provider.of<AuthProvider>(context, listen: false).token ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      _loadDocuments();
    });
  }

  @override
  void dispose() {
    for (final c in [_ibge, _taxCode, _nbs, _issRate, _series, _nextNumber]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(FiscalConfig config) {
    _ibge.text = config.ibgeCityCode ?? '';
    _taxCode.text = config.nationalTaxCode ?? '';
    _nbs.text = config.nbsCode ?? '';
    _issRate.text = config.issRate == null ? '' : config.issRate!.toStringAsFixed(2).replaceAll('.', ',');
    _series.text = config.series;
    _nextNumber.text = config.nextNumber?.toString() ?? '';
    _regime = config.taxRegime;
    _issWithheld = config.issWithheld;
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final config = await _service.getConfig(_token);
      if (!mounted) return;
      _fill(config);
      setState(() => _config = config);
    } on FiscalApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _loadDocuments() async {
    setState(() => _documentsError = null);
    try {
      final docs = await _service.list(_token, limit: 60);
      if (mounted) setState(() => _documents = docs);
    } on FiscalApiException catch (e) {
      if (mounted) setState(() => _documentsError = e.message);
    }
  }

  void _toast(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? FiscalColors.red : null,
    ));
  }

  String _errorText(FiscalApiException e) => e.reasons.isEmpty ? e.message : '${e.message}\n${e.reasons.join('\n')}';

  Future<void> _patch(Map<String, dynamic> changes, {String? success}) async {
    setState(() => _saving = true);
    try {
      final config = await _service.updateConfig(_token, changes);
      if (!mounted) return;
      _fill(config);
      setState(() => _config = config);
      if (success != null) _toast(success);
    } on FiscalApiException catch (e) {
      if (mounted) _toast(_errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveTaxData() async {
    final rateText = _issRate.text.trim().replaceAll(',', '.');
    final next = _nextNumber.text.trim();
    await _patch({
      'issuer': {'ibgeCityCode': _ibge.text.trim()},
      'taxation': {
        'taxRegime': _regime,
        'nationalTaxCode': _taxCode.text.trim(),
        'nbsCode': _nbs.text.trim(),
        'issRate': rateText.isEmpty ? null : double.tryParse(rateText),
        'issWithheld': _issWithheld,
      },
      'numbering': {
        'series': _series.text.trim().isEmpty ? '1' : _series.text.trim(),
        'nextNumber': next.isEmpty ? null : int.tryParse(next),
      },
    }, success: 'Dados fiscais salvos.');
  }

  Future<void> _setProvider(String provider) async {
    if (_config?.provider == provider) return;
    await _patch({'provider': provider}, success: provider == 'national' ? 'Emissor Nacional selecionado.' : 'Emissor de testes selecionado.');
  }

  Future<void> _setEnvironment(String environment) async {
    if (_config?.environment == environment) return;
    if (environment == 'production') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Emitir notas com valor fiscal?'),
          content: const Text(
            'Em produção, cada nota vai para a Receita e para a prefeitura de verdade. '
            'Faça antes ao menos uma nota no ambiente de testes e confira com o contador.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ativar produção')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _patch({'environment': environment},
        success: environment == 'production' ? 'Produção ativada.' : 'Ambiente de testes ativado.');
  }

  Future<void> _uploadCertificate() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pfx', 'p12'],
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    if (file == null || file.bytes == null) return;
    if (!mounted) return;

    final password = await showDialog<String>(context: context, builder: (_) => _PasswordDialog(fileName: file.name));
    if (password == null || password.isEmpty || !mounted) return;

    setState(() => _saving = true);
    try {
      final config = await _service.uploadCertificate(_token, pfx: file.bytes!, password: password);
      if (!mounted) return;
      _fill(config);
      setState(() {
        _config = config;
        _check = null;
      });
      _toast('Certificado guardado com segurança.');
    } on FiscalApiException catch (e) {
      if (mounted) _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeCertificate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover o certificado?'),
        content: const Text('Sem o certificado, a escola não consegue emitir pelo Emissor Nacional.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover', style: TextStyle(color: FiscalColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      final config = await _service.removeCertificate(_token);
      if (mounted) setState(() => _config = config);
    } on FiscalApiException catch (e) {
      if (mounted) _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _checkConnection() async {
    setState(() {
      _checking = true;
      _check = null;
    });
    try {
      final check = await _service.checkConnection(_token);
      if (mounted) setState(() => _check = check);
    } on FiscalApiException catch (e) {
      if (mounted) _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Nota Fiscal', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
          bottom: const TabBar(tabs: [Tab(text: 'Configuração'), Tab(text: 'Notas emitidas')]),
        ),
        body: TabBarView(children: [_buildConfigTab(), _buildDocumentsTab()]),
      ),
    );
  }

  // ── Configuracao ──

  Widget _buildConfigTab() {
    if (_loadError != null) return _ErrorRetry(message: _loadError!, onRetry: _load);
    final config = _config;
    if (config == null) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          FiscalEnvironmentBanner(environment: config.environment, provider: config.provider),
          const SizedBox(height: 12),
          _ReadinessCard(config: config),
          const SizedBox(height: 12),
          _section(
            icon: PhosphorIcons.paper_plane_tilt,
            title: 'Onde emitir',
            children: [
              _label('Emissor'),
              _choice(
                options: const {'national': 'Emissor Nacional', 'simulated': 'Testes do app'},
                value: config.provider,
                onChanged: _saving ? null : _setProvider,
              ),
              if (config.isNational) ...[
                const SizedBox(height: 14),
                _label('Ambiente da Receita'),
                _choice(
                  options: const {'homologation': 'Testes', 'production': 'Produção'},
                  value: config.environment,
                  onChanged: _saving ? null : _setEnvironment,
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _buildCertificateSection(config),
          const SizedBox(height: 12),
          _buildTaxSection(config),
          const SizedBox(height: 12),
          _section(
            icon: PhosphorIcons.buildings,
            title: 'Dados da escola',
            children: [
              _readOnly('Razão social', config.legalName),
              _readOnly('CNPJ', config.cnpj),
              _readOnly('Inscrição municipal', config.municipalRegistration),
              const SizedBox(height: 6),
              Text(
                'Esses dados vêm do cadastro da escola (Minha Escola, no painel).',
                style: GoogleFonts.inter(fontSize: 12, color: FiscalColors.slate),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCertificateSection(FiscalConfig config) {
    final cert = config.certificate;
    final dateFormat = intl.DateFormat('dd/MM/yyyy');
    return _section(
      icon: PhosphorIcons.identification_badge,
      title: 'Certificado digital (A1)',
      children: [
        if (cert == null)
          Text(
            'Envie o arquivo .pfx (e-CNPJ A1) da escola e a senha. Ele fica guardado com criptografia no servidor, '
            'e as notas são assinadas lá: não precisa de computador.',
            style: GoogleFonts.inter(fontSize: 13, color: FiscalColors.slate),
          )
        else ...[
          Row(
            children: [
              Icon(
                cert.isExpired || !cert.matchesSchoolCnpj ? PhosphorIcons.warning_circle_fill : PhosphorIcons.check_circle_fill,
                color: cert.isExpired || !cert.matchesSchoolCnpj ? FiscalColors.red : FiscalColors.green,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(cert.holderName.isEmpty ? 'Certificado enviado' : cert.holderName,
                    style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13.5)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (cert.validUntil != null)
            Text(
              cert.isExpired ? 'Venceu em ${dateFormat.format(cert.validUntil!)}' : 'Válido até ${dateFormat.format(cert.validUntil!)}',
              style: GoogleFonts.inter(fontSize: 12.5, color: cert.isExpired ? FiscalColors.red : FiscalColors.slate),
            ),
          if (!cert.matchesSchoolCnpj)
            Text('O CNPJ do certificado é diferente do CNPJ da escola.',
                style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.red)),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _saving ? null : _uploadCertificate,
              icon: const Icon(PhosphorIcons.upload_simple, size: 18),
              label: Text(cert == null ? 'Enviar certificado' : 'Trocar certificado'),
            ),
            if (cert != null)
              OutlinedButton.icon(
                onPressed: _checking || _saving ? null : _checkConnection,
                icon: _checking
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(PhosphorIcons.plugs_connected, size: 18),
                label: const Text('Testar conexão'),
              ),
            if (cert != null)
              TextButton(
                onPressed: _saving ? null : _removeCertificate,
                child: const Text('Remover', style: TextStyle(color: FiscalColors.red)),
              ),
          ],
        ),
        if (_check != null) ...[
          const SizedBox(height: 12),
          _ConnectionResult(check: _check!),
        ],
      ],
    );
  }

  Widget _buildTaxSection(FiscalConfig config) {
    return _section(
      icon: PhosphorIcons.receipt,
      title: 'Dados fiscais',
      children: [
        Text('Confira com o contador da escola.', style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.slate)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _regimes.containsKey(_regime) ? _regime : null,
          isExpanded: true,
          decoration: _input('Regime tributário'),
          items: _regimes.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: (v) => setState(() => _regime = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ibge,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
          decoration: _input('Código IBGE do município', hint: '1505536 (Parauapebas)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _taxCode,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          decoration: _input('Código de tributação nacional', hint: '080101 (ensino regular)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nbs,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
          decoration: _input('Código NBS (opcional)', hint: '9 dígitos, se o contador pedir'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _issRate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: _input('Alíquota do ISS (%)', hint: '2,00'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('ISS retido', style: GoogleFonts.inter(fontSize: 13)),
                value: _issWithheld,
                onChanged: (v) => setState(() => _issWithheld = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _series,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                decoration: _input('Série da DPS', hint: '1'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _nextNumber,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _input('Próximo número', hint: '1'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'No Simples Nacional a alíquota do ISS vem da prefeitura; o campo fica só como referência.',
          style: GoogleFonts.inter(fontSize: 12, color: FiscalColors.slate),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _saving ? null : _saveTaxData,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Salvar dados fiscais'),
          ),
        ),
      ],
    );
  }

  // ── Notas emitidas ──

  Widget _buildDocumentsTab() {
    if (_documentsError != null) return _ErrorRetry(message: _documentsError!, onRetry: _loadDocuments);
    final docs = _documents;
    if (docs == null) return const Center(child: CircularProgressIndicator());
    if (docs.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadDocuments,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Icon(PhosphorIcons.receipt, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Center(
              child: Text('Nenhuma nota emitida ainda.', style: GoogleFonts.inter(color: FiscalColors.slate)),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text('Emita pela cobrança paga, no Financeiro.',
                  style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.slate)),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadDocuments,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        itemCount: docs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final doc = docs[index];
          return _DocumentTile(
            document: doc,
            onTap: () async {
              await showFiscalDocumentSheet(context, service: _service, documentId: doc.id);
              _loadDocuments();
            },
          );
        },
      ),
    );
  }

  // ── Pecas ──

  InputDecoration _input(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: FiscalColors.slate)),
      );

  Widget _choice({required Map<String, String> options, required String value, required ValueChanged<String>? onChanged}) {
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: options.entries.map((e) => ButtonSegment(value: e.key, label: Text(e.value))).toList(),
      selected: {value},
      onSelectionChanged: onChanged == null ? null : (s) => onChanged(s.first),
    );
  }

  Widget _readOnly(String label, String? value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 130, child: Text(label, style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.slate))),
            Expanded(
              child: Text(value ?? 'Não informado',
                  style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w600, color: value == null ? FiscalColors.red : null)),
            ),
          ],
        ),
      );

  Widget _section({required IconData icon, required String title, required List<Widget> children}) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.withOpacity(0.18)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: FiscalColors.navy),
                const SizedBox(width: 8),
                Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15)),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  final FiscalConfig config;

  const _ReadinessCard({required this.config});

  @override
  Widget build(BuildContext context) {
    final total = config.readiness.length;
    final done = config.doneCount;
    final missing = config.readiness.where((i) => !i.done).toList();
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.withOpacity(0.18)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          leading: SizedBox(
            width: 38,
            height: 38,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  strokeWidth: 4,
                  backgroundColor: Colors.grey.withOpacity(0.15),
                  color: done == total ? FiscalColors.green : FiscalColors.navy,
                ),
                Text('$done', style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
          ),
          title: Text(
            done == total ? 'Tudo pronto para emitir' : '$done de $total itens prontos',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: Text(
            config.isNational && !config.isProduction
                ? (config.canIssueNationalTest
                    ? 'Já dá para emitir no ambiente de testes da Receita.'
                    : 'Para testar na Receita falta: ${config.nationalMissing.join(', ')}.')
                : (missing.isEmpty ? 'Configuração completa.' : 'Toque para ver o que falta.'),
            style: GoogleFonts.inter(fontSize: 12, color: FiscalColors.slate),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: config.readiness
              .map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Icon(item.done ? PhosphorIcons.check_circle_fill : PhosphorIcons.circle,
                            size: 18, color: item.done ? FiscalColors.green : Colors.grey),
                        const SizedBox(width: 8),
                        Expanded(child: Text(item.label, style: GoogleFonts.inter(fontSize: 13))),
                      ],
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }
}

class _ConnectionResult extends StatelessWidget {
  final FiscalConnectionCheck check;

  const _ConnectionResult({required this.check});

  @override
  Widget build(BuildContext context) {
    final where = check.environment == 'production' ? 'produção' : 'ambiente de testes';
    if (!check.ok) {
      return FiscalNotice(
        icon: PhosphorIcons.x_circle_fill,
        color: FiscalColors.red,
        title: 'Não foi possível conectar à Receita',
        lines: [if (check.errorMessage != null) check.errorMessage!],
      );
    }
    if (check.cityAgreement == false) {
      return FiscalNotice(
        icon: PhosphorIcons.warning_circle_fill,
        color: FiscalColors.amber,
        title: 'Conectou, mas o município não aceita notas no $where',
        lines: const ['A Receita recusaria a nota (E0037). Confira o código IBGE ou teste em produção com uma nota pequena.'],
      );
    }
    return FiscalNotice(
      icon: PhosphorIcons.check_circle_fill,
      color: FiscalColors.green,
      title: 'Conexão com a Receita funcionando',
      lines: [
        'O certificado abriu e a Receita respondeu ($where).',
        if (check.cityAgreement == true) 'O município aceita notas neste ambiente.',
        if (check.cityAgreement == null) 'Não foi possível confirmar o convênio do município.',
      ],
    );
  }
}

class _DocumentTile extends StatelessWidget {
  final FiscalDocument document;
  final VoidCallback onTap;

  const _DocumentTile({required this.document, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final title = document.number != null
        ? 'NFS-e ${document.number}'
        : (document.isRejected ? 'Nota não emitida' : 'Nota em andamento');
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.withOpacity(0.18)),
      ),
      child: ListTile(
        onTap: onTap,
        title: Row(
          children: [
            Expanded(child: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 14))),
            FiscalStatusChip(document: document),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            [
              document.studentName ?? document.takerName ?? '',
              formatCents(document.amountCents),
              formatCompetence(document.competence),
              if (document.isTestEnvironment) 'teste',
            ].where((e) => e.isNotEmpty).join(' · '),
            style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.slate),
          ),
        ),
        trailing: const Icon(PhosphorIcons.caret_right, size: 16),
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(PhosphorIcons.cloud_slash, size: 42, color: Colors.grey.shade500),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: GoogleFonts.inter(color: FiscalColors.slate)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Tentar de novo')),
          ],
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  final String fileName;

  const _PasswordDialog({required this.fileName});

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Senha do certificado'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.fileName, style: GoogleFonts.inter(fontSize: 12.5, color: FiscalColors.slate)),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: _obscure,
            onSubmitted: (v) => Navigator.pop(context, v),
            decoration: InputDecoration(
              labelText: 'Senha',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? PhosphorIcons.eye : PhosphorIcons.eye_slash),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('A senha é guardada com criptografia e nunca aparece de novo.',
              style: GoogleFonts.inter(fontSize: 12, color: FiscalColors.slate)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, _controller.text), child: const Text('Enviar')),
      ],
    );
  }
}
