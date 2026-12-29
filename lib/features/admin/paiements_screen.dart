import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api/api_client.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/nafa_ui.dart';

/// Paiements Mobile Money (SiraPay & passerelle SMS Orange Money) :
///  - passerelle SMS : sur le téléphone marchand (Android), l'app transmet au serveur
///    les SMS de confirmation Orange Money, même application fermée ;
///  - suivi des paiements et validation manuelle des cas particuliers.
class PaiementsScreen extends StatefulWidget {
  const PaiementsScreen({super.key});

  @override
  State<PaiementsScreen> createState() => _PaiementsScreenState();
}

class _PaiementsScreenState extends State<PaiementsScreen> {
  static const _canal = MethodChannel('nafa/passerelle_sms');

  bool get _surAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // Passerelle
  bool _passerelleActive = false;
  bool _permissionSms = false;
  int _fileAttente = 0;
  String? _etatPasserelle;
  final _urlCtrl = TextEditingController();
  final _jetonCtrl = TextEditingController();

  // Supervision
  bool _loading = true;
  bool _sirapayActif = false;
  bool _sirapayModeTest = false;
  List<Map<String, dynamic>> _paiements = [];
  List<Map<String, dynamic>> _smsNonAssocies = [];
  String _filtre = 'TOUS';
  String? _syncingId;

  // Cache des compteurs calculés lorsque le filtre "Tous" est chargé
  bool _kpiReady = false;
  int _kpiTotal = 0;
  int _kpiConfirmes = 0;
  num _kpiMontantConfirmes = 0;
  int _kpiAttente = 0;
  int _kpiAnnules = 0;
  int _kpiExpires = 0;
  int _kpiRembourser = 0;

  ApiClient get _api => context.read<AuthService>().apiClient;
  String get _webhookUrl => '${Endpoints.baseUrl}/paiements/sirapay/webhook';

  @override
  void initState() {
    super.initState();
    _chargerPasserelle();
    _chargerPaiements();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _jetonCtrl.dispose();
    super.dispose();
  }

  String _message(Object e) {
    if (e is DioException) {
      if (e.response?.data is Map) return '${(e.response!.data as Map)['message']}';
      if (e.error is String) return e.error as String;
    }
    return '$e';
  }

  void _snack(String text, [Color color = AppColors.success]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  void _copyText(String text, String feedback) {
    Clipboard.setData(ClipboardData(text: text));
    _snack(feedback, AppColors.primaryDark);
  }

  // ------------------------------------------------------------------
  // Passerelle SMS (téléphone marchand)
  // ------------------------------------------------------------------

  Future<void> _chargerPasserelle() async {
    final prefs = await SharedPreferences.getInstance();
    _urlCtrl.text = prefs.getString('passerelle_url') ?? Endpoints.baseUrl;
    _jetonCtrl.text = prefs.getString('passerelle_jeton') ?? '';
    _passerelleActive = prefs.getBool('passerelle_actif') ?? false;
    if (_surAndroid) {
      try {
        _permissionSms = await _canal.invokeMethod<bool>('aPermission') ?? false;
        _fileAttente = await _canal.invokeMethod<int>('tailleFile') ?? 0;
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Dio _dioPasserelle() => Dio(BaseOptions(
        baseUrl: _urlCtrl.text.trim().replaceAll(RegExp(r'/$'), ''),
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: {'X-Passerelle-Token': _jetonCtrl.text.trim()},
      ));

  Future<void> _enregistrerEtTester() async {
    setState(() => _etatPasserelle = 'Test en cours…');
    try {
      final res = await _dioPasserelle().get('/paiements/passerelle/ping');
      final data = Map<String, dynamic>.from(res.data as Map);
      final expediteurs = (data['expediteurs'] as List? ?? []).join(',');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('passerelle_url', _urlCtrl.text.trim());
      await prefs.setString('passerelle_jeton', _jetonCtrl.text.trim());
      if (expediteurs.isNotEmpty) await prefs.setString('passerelle_expediteurs', expediteurs);
      if (!mounted) return;
      setState(() => _etatPasserelle = 'Connecté au serveur · marchand ${data['marchand']} · expéditeurs : $expediteurs');
    } catch (e) {
      if (!mounted) return;
      setState(() => _etatPasserelle = 'Échec : ${_message(e)}');
    }
  }

  Future<void> _basculerPasserelle(bool actif) async {
    if (actif && !_permissionSms) {
      final ok = await _canal.invokeMethod<bool>('demanderPermission') ?? false;
      if (!mounted) return;
      setState(() => _permissionSms = ok);
      if (!ok) {
        _snack('Autorisez la lecture des SMS pour activer la passerelle.', AppColors.danger);
        return;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('passerelle_actif', actif);
    if (!mounted) return;
    setState(() => _passerelleActive = actif);
  }

  Future<void> _viderFile() async {
    final n = await _canal.invokeMethod<int>('viderFile') ?? 0;
    final reste = await _canal.invokeMethod<int>('tailleFile') ?? 0;
    if (!mounted) return;
    setState(() => _fileAttente = reste);
    _snack(
      n > 0 ? '$n SMS transmis.' : 'Rien transmis (file vide ou serveur injoignable).',
      n > 0 ? AppColors.success : AppColors.warning,
    );
    _chargerPaiements();
  }

  /// Relit les SMS Orange Money des dernières 24 h (panne d'Internet, téléphone éteint…).
  /// Le serveur ignore ceux qu'il a déjà traités.
  Future<void> _rattraper() async {
    try {
      final depuis = DateTime.now().subtract(const Duration(hours: 24)).millisecondsSinceEpoch;
      final liste = await _canal.invokeMethod<List<dynamic>>('lireBoite', {'depuis': depuis}) ?? [];
      if (liste.isEmpty) {
        _snack('Aucun SMS Orange Money sur les dernières 24 h.', AppColors.warning);
        return;
      }
      final res = await _dioPasserelle().post('/paiements/sms', data: {
        'messages': liste.map((m) => Map<String, dynamic>.from(m as Map)).toList(),
      });
      final resultats = ((res.data as Map)['resultats'] as List? ?? []);
      final confirmes = resultats.where((r) => (r as Map)['statut'] == 'CONFIRME').length;
      _snack('${liste.length} SMS relus · $confirmes paiement(s) confirmé(s).');
      _chargerPaiements();
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    }
  }

  // ------------------------------------------------------------------
  // Supervision
  // ------------------------------------------------------------------

  void _recalculerKpis(List<Map<String, dynamic>> items) {
    int confirmes = 0;
    num montantConfirmes = 0;
    int attente = 0;
    int annules = 0;
    int expires = 0;
    int rembourser = 0;

    for (final p in items) {
      final statut = '${p['statut']}';
      final montant = (p['montant'] as num?) ?? 0;
      switch (statut) {
        case 'CONFIRME':
          confirmes++;
          montantConfirmes += montant;
          break;
        case 'EN_ATTENTE':
          attente++;
          break;
        case 'ANNULE':
          annules++;
          break;
        case 'EXPIRE':
          expires++;
          break;
        case 'A_REMBOURSER':
          rembourser++;
          break;
      }
    }

    _kpiReady = true;
    _kpiTotal = items.length;
    _kpiConfirmes = confirmes;
    _kpiMontantConfirmes = montantConfirmes;
    _kpiAttente = attente;
    _kpiAnnules = annules;
    _kpiExpires = expires;
    _kpiRembourser = rembourser;
  }

  Future<void> _chargerPaiements() async {
    setState(() => _loading = true);
    try {
      final filtreActuel = _filtre;
      final res = await _api.get(
        Endpoints.paiements,
        queryParameters: filtreActuel == 'TOUS' ? null : {'statut': filtreActuel},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final cfg = data['config'] is Map ? Map<String, dynamic>.from(data['config'] as Map) : null;
      final items = (data['paiements'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final sms = (data['smsNonAssocies'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        if (cfg != null) {
          _sirapayActif = cfg['sirapayEnabled'] == true;
          _sirapayModeTest = cfg['modeTest'] == true;
        }
        _paiements = items;
        _smsNonAssocies = sms;
        if (filtreActuel == 'TOUS') {
          _recalculerKpis(items);
        }
      });
    } catch (e) {
      if (mounted) _snack(_message(e), AppColors.danger);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _synchroniserSirapay(Map<String, dynamic> p) async {
    final id = '${p['id']}';
    setState(() => _syncingId = id);
    try {
      final res = await _api.post(Endpoints.synchroniserPaiement(id));
      final maj = (res.data as Map)['paiement'] as Map?;
      final statut = '${maj?['statut'] ?? p['statut']}';
      _snack(
        statut == 'CONFIRME'
            ? 'Paiement SiraPay confirmé et ticket livré !'
            : 'Statut SiraPay vérifié : ${_labelStatut(statut).toLowerCase()}.',
        statut == 'CONFIRME' ? AppColors.success : AppColors.primary,
      );
      _chargerPaiements();
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    } finally {
      if (mounted) setState(() => _syncingId = null);
    }
  }

  Future<void> _confirmerManuellement(Map<String, dynamic> p) async {
    String? smsId;
    final txnCtrl = TextEditingController();
    final candidats = _smsNonAssocies.where((s) => (s['montant'] as num? ?? 0) >= (p['montant'] as num)).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Confirmer ${p['reference']} (${(p['montant'] as num).round()} FCFA)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Client : ${p['telephone'] ?? (p['operateur'] == 'SIRAPAY' ? 'SiraPay (${p['sirapayId'] ?? '-'})' : '-')}',
                ),
                const SizedBox(height: 12),
                if (candidats.isNotEmpty) ...[
                  const Text('Associer à un SMS reçu :', style: TextStyle(fontWeight: FontWeight.w600)),
                  ...candidats.map((s) => RadioListTile<String>(
                        value: '${s['id']}',
                        groupValue: smsId,
                        onChanged: (v) => setD(() => smsId = v),
                        dense: true,
                        title: Text('${(s['montant'] as num?)?.round()} FCFA · ${s['telephone'] ?? 'numéro illisible'}'),
                        subtitle: Text('${s['contenu']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                      )),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: txnCtrl,
                  decoration: const InputDecoration(labelText: 'ou ID de transaction (vérifié sur votre compte)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
          ],
        ),
      ),
    );
    final txn = txnCtrl.text.trim();
    txnCtrl.dispose();
    if (ok != true) return;
    if (smsId == null && txn.isEmpty) {
      _snack('Choisissez un SMS ou saisissez l\'ID de transaction.', AppColors.warning);
      return;
    }
    try {
      await _api.post(Endpoints.confirmerPaiement('${p['id']}'), data: {
        if (smsId != null) 'smsId': smsId,
        if (txn.isNotEmpty) 'transactionId': txn,
      });
      _snack('Paiement confirmé : le client reçoit son ticket.');
      _chargerPaiements();
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    }
  }

  // ------------------------------------------------------------------
  // Helpers UI
  // ------------------------------------------------------------------

  String _labelStatut(String s) {
    switch (s) {
      case 'CONFIRME':
        return 'Confirmé';
      case 'EN_ATTENTE':
        return 'En attente';
      case 'ANNULE':
        return 'Annulé';
      case 'A_REMBOURSER':
        return 'À rembourser';
      case 'EXPIRE':
        return 'Expiré';
      default:
        return s.replaceAll('_', ' ');
    }
  }

  Widget _pillStatut(String s) {
    switch (s) {
      case 'CONFIRME':
        return const NafaPill.success('Confirmé');
      case 'EN_ATTENTE':
        return const NafaPill.warning('En attente', pulse: true);
      case 'A_REMBOURSER':
        return const NafaPill.danger('À rembourser');
      case 'ANNULE':
        return const NafaPill.neutral('Annulé');
      case 'EXPIRE':
        return const NafaPill.neutral('Expiré');
      default:
        return NafaPill.neutral(_labelStatut(s));
    }
  }

  static const _tableHeaderStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.7,
    color: AppColors.textMuted,
  );

  // ------------------------------------------------------------------
  // Blocs UI
  // ------------------------------------------------------------------

  Widget _blocSirapay() {
    if (!_sirapayActif) return const SizedBox.shrink();
    final accent = _sirapayModeTest ? AppColors.warning : AppColors.success;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: NafaCard(
        accentTopColor: accent,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.primary.withValues(alpha: 0.16),
                        AppColors.primary.withValues(alpha: 0.06),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
                  ),
                  child: const Icon(Icons.verified_user_rounded, color: AppColors.primary, size: 21),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'API SiraPay Mobile Money',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Encaissement en ligne centralisé sur les portails captifs',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _sirapayModeTest
                    ? const NafaPill.warning('Actif · Mode test', pulse: true)
                    : const NafaPill.success('Actif · Production', pulse: true),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _sirapayModeTest
                  ? 'Les paiements en ligne passent par SiraPay en mode test (sk_test_). Aucun argent réel ne circule.'
                  : 'Les paiements en ligne sont encaissés et confirmés automatiquement par notification signée SiraPay.',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'WEBHOOK',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SelectableText(
                      _webhookUrl,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _copyText(_webhookUrl, 'URL du webhook copiée.'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('Copier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blocPasserelle() {
    if (!_surAndroid) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: NafaCard(
          accentTopColor: AppColors.orangeMoney,
          padding: const EdgeInsets.all(20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.orangeMoney.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.orangeMoney.withValues(alpha: 0.25)),
                ),
                child: const Icon(Icons.sms_outlined, color: AppColors.orangeMoney, size: 20),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Passerelle SMS Orange Money',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Installez l\'application Android sur le téléphone qui reçoit les SMS du compte marchand, '
                      'connectez-vous en administrateur et activez la passerelle depuis cet écran.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: NafaCard(
        accentTopColor: _passerelleActive ? AppColors.success : AppColors.danger,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Passerelle SMS (ce téléphone)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                  ),
                ),
                Switch(value: _passerelleActive, onChanged: _basculerPasserelle),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _passerelleActive
                  ? 'Active : chaque SMS Orange Money reçu est transmis au serveur, même application fermée.'
                  : 'Inactive : les paiements ne seront pas confirmés automatiquement.',
              style: TextStyle(color: _passerelleActive ? AppColors.success : AppColors.danger, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(controller: _urlCtrl, decoration: const InputDecoration(labelText: 'Adresse du serveur')),
            const SizedBox(height: 8),
            TextField(
              controller: _jetonCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Jeton passerelle (SMS_GATEWAY_TOKEN du serveur)'),
            ),
            const SizedBox(height: 8),
            if (_etatPasserelle != null)
              Text(_etatPasserelle!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: _enregistrerEtTester,
                  icon: const Icon(Icons.link),
                  label: const Text('Enregistrer & tester'),
                ),
                OutlinedButton.icon(
                  onPressed: _viderFile,
                  icon: const Icon(Icons.outbox),
                  label: Text('Renvoyer la file ($_fileAttente)'),
                ),
                OutlinedButton.icon(
                  onPressed: _rattraper,
                  icon: const Icon(Icons.history),
                  label: const Text('Rattraper 24 h de SMS'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Conseil : désactivez l\'optimisation de batterie pour cette application et gardez le téléphone branché.',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiStrip() {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 900 ? 4 : 2;
        const gap = 14.0;
        final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
        final tiles = [
          NafaStatTile(
            label: 'Confirmés',
            valeur: _kpiReady ? '$_kpiConfirmes' : '—',
            icon: Icons.check_circle_outline_rounded,
            color: AppColors.success,
            detail: _kpiReady ? Formatters.currency(_kpiMontantConfirmes) : 'Chargement…',
          ),
          NafaStatTile(
            label: 'En attente',
            valeur: _kpiReady ? '$_kpiAttente' : '—',
            icon: Icons.hourglass_top_rounded,
            color: AppColors.warning,
            detail: 'À vérifier / régler',
          ),
          NafaStatTile(
            label: 'Annulés / Expirés',
            valeur: _kpiReady ? '${_kpiAnnules + _kpiExpires}' : '—',
            icon: Icons.cancel_outlined,
            color: AppColors.textMuted,
            detail: _kpiReady ? '$_kpiAnnules annulé(s) · $_kpiExpires expiré(s)' : null,
          ),
          NafaStatTile(
            label: 'À rembourser',
            valeur: _kpiReady ? '$_kpiRembourser' : '—',
            icon: Icons.replay_rounded,
            color: AppColors.danger,
            detail: _kpiRembourser > 0 ? 'Action requise' : 'Aucun dossier',
          ),
        ];
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: tiles.map((t) => SizedBox(width: tileW, child: t)).toList(),
        );
      },
    );
  }

  Widget _buildFilterPill(String code, String label, {int? count}) {
    final selected = _filtre == code;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (_filtre == code) return;
          setState(() => _filtre = code);
          _chargerPaiements();
        },
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
            boxShadow: selected ? AppShadows.glow(AppColors.primary) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withValues(alpha: 0.22) : AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _blocPaiements() {
    final filtres = <(String, String, int?)>[
      ('TOUS', 'Tous', _kpiReady ? _kpiTotal : null),
      ('EN_ATTENTE', 'En attente', _kpiReady ? _kpiAttente : null),
      ('CONFIRME', 'Confirmés', _kpiReady ? _kpiConfirmes : null),
      ('ANNULE', 'Annulés', _kpiReady ? _kpiAnnules : null),
      ('A_REMBOURSER', 'À rembourser', _kpiReady ? _kpiRembourser : null),
      ('EXPIRE', 'Expirés', _kpiReady ? _kpiExpires : null),
    ];

    return NafaCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.credit_score_rounded, size: 19, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Journal des paiements',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          Text(
                            'Suivi temps réel, vérification API et confirmation manuelle',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualiser les paiements',
                      onPressed: _loading ? null : _chargerPaiements,
                      icon: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: filtres.map((f) => _buildFilterPill(f.$1, f.$2, count: f.$3)).toList(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 52),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_paiements.isEmpty)
            NafaEmptyState(
              icon: Icons.payments_outlined,
              titre: 'Aucun paiement trouvé',
              message: _filtre == 'TOUS'
                  ? 'Les tentatives de paiement apparaîtront ici.'
                  : 'Aucun paiement avec le statut « ${_labelStatut(_filtre)} ».',
              actionLabel: _filtre == 'TOUS' ? 'Actualiser' : 'Voir tous les paiements',
              onAction: () {
                if (_filtre != 'TOUS') {
                  setState(() => _filtre = 'TOUS');
                }
                _chargerPaiements();
              },
            )
          else
            LayoutBuilder(
              builder: (context, tableConstraints) {
                final useTable = tableConstraints.maxWidth >= 860;
                if (!useTable) {
                  return Column(
                    children: List.generate(_paiements.length, (i) {
                      return Column(
                        children: [
                          _buildMobileRow(_paiements[i]),
                          if (i < _paiements.length - 1) const Divider(height: 1),
                        ],
                      );
                    }),
                  );
                }
                return Column(
                  children: [
                    Container(
                      color: AppColors.surfaceLight,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                      child: const Row(
                        children: [
                          SizedBox(width: 128, child: Text('STATUT', style: _tableHeaderStyle)),
                          SizedBox(width: 10),
                          Expanded(flex: 4, child: Text('CANAL & RÉFÉRENCE', style: _tableHeaderStyle)),
                          SizedBox(width: 10),
                          Expanded(flex: 2, child: Text('STATION', style: _tableHeaderStyle)),
                          SizedBox(width: 10),
                          SizedBox(width: 96, child: Text('TICKET', style: _tableHeaderStyle)),
                          SizedBox(width: 10),
                          SizedBox(width: 92, child: Text('MONTANT', textAlign: TextAlign.right, style: _tableHeaderStyle)),
                          SizedBox(width: 10),
                          SizedBox(width: 176, child: Text('ACTIONS', textAlign: TextAlign.right, style: _tableHeaderStyle)),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    ...List.generate(_paiements.length, (i) {
                      return Column(
                        children: [
                          _buildDesktopRow(_paiements[i]),
                          if (i < _paiements.length - 1) const Divider(height: 1),
                        ],
                      );
                    }),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildCanalBadge(Map<String, dynamic> p) {
    final estSirapay = p['operateur'] == 'SIRAPAY' || p['sirapayId'] != null;
    if (estSirapay) {
      final reseau = p['reseau']?.toString();
      final isTest = p['mode'] == 'test';
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified_user_rounded, size: 12, color: AppColors.primary),
                const SizedBox(width: 4),
                Text(
                  reseau != null && reseau.isNotEmpty ? 'SiraPay · $reseau' : 'SiraPay',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary),
                ),
              ],
            ),
          ),
          if (isTest) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'TEST',
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.warning, letterSpacing: 0.4),
              ),
            ),
          ],
        ],
      );
    }

    final tel = p['telephone']?.toString();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.orangeMoney.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.orangeMoney.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.phone_android_rounded, size: 12, color: AppColors.orangeMoney),
          const SizedBox(width: 4),
          Text(
            tel != null && tel.isNotEmpty ? tel : 'Orange Money',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.orangeMoney),
          ),
        ],
      ),
    );
  }

  Widget _buildTicketPill(String? ticket) {
    if (ticket == null || ticket.isEmpty) {
      return const Text('—', style: TextStyle(color: AppColors.textMuted, fontSize: 13));
    }
    return InkWell(
      onTap: () => _copyText(ticket, 'Code ticket copié : $ticket'),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          ticket,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.primaryDark,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  Widget _buildActions(Map<String, dynamic> p) {
    final statut = '${p['statut']}';
    final id = '${p['id']}';
    final hasSirapayId = p['sirapayId'] != null;
    final syncing = _syncingId == id;

    if (statut == 'CONFIRME') {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(Icons.check_rounded, size: 15, color: AppColors.success),
          SizedBox(width: 4),
          Text('Livré', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.success)),
        ],
      );
    }

    // Les paiements annulés restent discrets pour ne pas ressembler à des tâches urgentes
    if (statut == 'ANNULE') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (hasSirapayId)
            TextButton.icon(
              onPressed: syncing ? null : () => _synchroniserSirapay(p),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: syncing
                  ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.sync_rounded, size: 15),
              label: const Text('Vérifier', style: TextStyle(fontSize: 12)),
            ),
          PopupMenuButton<String>(
            tooltip: 'Autres actions',
            icon: const Icon(Icons.more_horiz_rounded, color: AppColors.textMuted, size: 20),
            onSelected: (v) {
              if (v == 'confirmer') _confirmerManuellement(p);
              if (v == 'sync') _synchroniserSirapay(p);
            },
            itemBuilder: (_) => [
              if (hasSirapayId)
                const PopupMenuItem(
                  value: 'sync',
                  child: Row(
                    children: [
                      Icon(Icons.sync_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Vérifier sur SiraPay'),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'confirmer',
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Confirmer manuellement'),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hasSirapayId)
          OutlinedButton.icon(
            onPressed: syncing ? null : () => _synchroniserSirapay(p),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            icon: syncing
                ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync_rounded, size: 14),
            label: const Text('Vérifier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ElevatedButton(
          onPressed: () => _confirmerManuellement(p),
          style: ElevatedButton.styleFrom(
            backgroundColor: statut == 'A_REMBOURSER' ? AppColors.danger : AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            elevation: 0,
          ),
          child: const Text('Confirmer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  Widget _buildDesktopRow(Map<String, dynamic> p) {
    final statut = '${p['statut']}';
    final site = p['site'] is Map ? '${(p['site'] as Map)['nom'] ?? ''}' : '—';
    final ticket = p['ticket'] is Map ? (p['ticket'] as Map)['code']?.toString() : null;
    final ref = '${p['reference'] ?? '—'}';
    final identifiantExterne = (p['transactionId'] ?? p['sirapayId'])?.toString();
    final montant = (p['montant'] as num?) ?? 0;
    final isCanceled = statut == 'ANNULE' || statut == 'EXPIRE';

    return Container(
      color: isCanceled ? AppColors.surfaceLight.withValues(alpha: 0.45) : null,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: Row(
        children: [
          SizedBox(
            width: 128,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _pillStatut(statut),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _buildCanalBadge(p),
                    Text(
                      ref,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isCanceled ? AppColors.textMuted : AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
                if (identifiantExterne != null && identifiantExterne.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    identifiantExterne,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Text(
              site.isNotEmpty ? site : '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isCanceled ? AppColors.textSecondary : AppColors.primaryDark,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _buildTicketPill(ticket),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              Formatters.currency(montant),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: statut == 'CONFIRME'
                    ? AppColors.success
                    : (statut == 'A_REMBOURSER'
                        ? AppColors.danger
                        : (isCanceled ? AppColors.textMuted : AppColors.primaryDark)),
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 176,
            child: Align(
              alignment: Alignment.centerRight,
              child: _buildActions(p),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileRow(Map<String, dynamic> p) {
    final statut = '${p['statut']}';
    final site = p['site'] is Map ? '${(p['site'] as Map)['nom'] ?? ''}' : '—';
    final ticket = p['ticket'] is Map ? (p['ticket'] as Map)['code']?.toString() : null;
    final ref = '${p['reference'] ?? '—'}';
    final identifiantExterne = (p['transactionId'] ?? p['sirapayId'])?.toString();
    final montant = (p['montant'] as num?) ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _pillStatut(statut),
              const Spacer(),
              Text(
                Formatters.currency(montant),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: statut == 'CONFIRME' ? AppColors.success : AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildCanalBadge(p),
              Text(
                ref,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$site${identifiantExterne != null ? ' · $identifiantExterne' : ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildTicketPill(ticket),
              const Spacer(),
              _buildActions(p),
            ],
          ),
        ],
      ),
    );
  }

  Widget _blocSms() {
    if (_smsNonAssocies.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: NafaCard(
        padding: EdgeInsets.zero,
        accentTopColor: AppColors.orangeMoney,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.orangeMoney.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.sms_outlined, size: 18, color: AppColors.orangeMoney),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'SMS reçus non associés (${_smsNonAssocies.length})',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ...List.generate(_smsNonAssocies.length, (i) {
              final s = _smsNonAssocies[i];
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.mark_email_unread_outlined, color: AppColors.orangeMoney, size: 18),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${(s['montant'] as num?)?.round() ?? '?'} FCFA · ${s['telephone'] ?? 'numéro illisible'}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.primaryDark),
                              ),
                              const SizedBox(height: 3),
                              Text('${s['contenu']}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < _smsNonAssocies.length - 1) const Divider(height: 1),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 880;
    return RefreshIndicator(
      onRefresh: _chargerPaiements,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _blocSirapay(),
                if (!_sirapayActif) _blocPasserelle(),
                _buildKpiStrip(),
                const SizedBox(height: 20),
                _blocPaiements(),
                _blocSms(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
