import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/api_client.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/nafa_ui.dart';

/// Onglet "Réseau & Antennes" du propriétaire :
///  - toutes ses stations reliées dans un seul tableau (en ligne, ventes, sessions, alertes)
///  - alignement des forfaits sur toutes les stations
///  - ajout d'antennes / liens radio avec configuration générée automatiquement
class ReseauAntennesTab extends StatefulWidget {
  final List<SiteModel> sites;

  const ReseauAntennesTab({super.key, required this.sites});

  @override
  State<ReseauAntennesTab> createState() => _ReseauAntennesTabState();
}

class _ReseauAntennesTabState extends State<ReseauAntennesTab> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _apercu;
  List<Map<String, dynamic>> _catalogue = [];
  List<Map<String, dynamic>> _equipements = [];
  String? _siteAntennesId;
  String _vue = 'stations'; // 'stations' ou 'antennes'

  @override
  void initState() {
    super.initState();
    _siteAntennesId = widget.sites.isNotEmpty ? widget.sites.first.id : null;
    _charger();
  }

  @override
  void didUpdateWidget(covariant ReseauAntennesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_siteAntennesId == null && widget.sites.isNotEmpty) {
      _siteAntennesId = widget.sites.first.id;
      _chargerEquipements();
    }
  }

  ApiClient get _api => context.read<AuthService>().apiClient;

  String _message(Object e) {
    if (e is DioException && e.error is String) return e.error as String;
    return 'Erreur : $e';
  }

  Future<void> _charger() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Response>([
        _api.get(Endpoints.reseauApercu),
        _api.get(Endpoints.catalogueEquipements),
      ]);
      final apercu = Map<String, dynamic>.from(results[0].data as Map);
      final cat = Map<String, dynamic>.from(results[1].data as Map);
      if (!mounted) return;
      setState(() {
        _apercu = apercu;
        _catalogue = (cat['catalogue'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      await _chargerEquipements();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chargerEquipements() async {
    if (_siteAntennesId == null) return;
    try {
      final res = await _api.get(Endpoints.equipements, queryParameters: {'siteId': _siteAntennesId});
      final data = Map<String, dynamic>.from(res.data as Map);
      if (!mounted) return;
      setState(() {
        _equipements = (data['equipements'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } catch (e) {
      if (mounted) _snack(_message(e), AppColors.danger);
    }
  }

  void _snack(String text, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  String _fcfa(num v) {
    final s = v.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return '$buf FCFA';
  }

  // ------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------

  List<Map<String, dynamic>> get _stationsApercu =>
      (_apercu?['sites'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _toutesAlertes =>
      (_apercu?['alertes'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: NafaEmptyState(
          icon: Icons.cloud_off_rounded,
          titre: 'Impossible de charger le réseau',
          message: _error,
          actionLabel: 'Réessayer',
          onAction: _charger,
        ),
      );
    }
    final pad = MediaQuery.sizeOf(context).width < 500 ? 16.0 : 24.0;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: EdgeInsets.all(pad),
        children: [
          _resume(),
          const SizedBox(height: 20),
          _selecteurVue(),
          const SizedBox(height: 16),
          if (_vue == 'stations') _vueStations() else _vueAntennes(),
        ],
      ),
    );
  }

  // ----- 1. Résumé : 4 chiffres dans une seule carte + synthèse des alertes -----

  Widget _resume() {
    final t = _apercu?['totaux'] as Map?;
    if (t == null) {
      return const NafaCard(child: NafaEmptyState(icon: Icons.router_outlined, titre: 'Aucune station pour le moment'));
    }
    final toutesEnLigne = t['enLigne'] == t['stations'];
    final chiffres = [
      _chiffre('Stations en ligne', '${t['enLigne']} / ${t['stations']}', Icons.router_outlined,
          toutesEnLigne ? AppColors.success : AppColors.warning),
      _chiffre('Recettes du jour', _fcfa((t['chiffreJour'] ?? 0) as num), Icons.payments_outlined, AppColors.success,
          detail: '${t['ventesJour']} vente(s)'),
      _chiffre('Clients connectés', '${t['sessionsActives']}', Icons.people_outline, AppColors.primary),
      _chiffre('Tickets utilisés ailleurs', '${t['ticketsRoamingJour']}', Icons.swap_horiz_rounded, AppColors.secondary,
          detail: 'aujourd\'hui'),
    ];

    final alertes = _toutesAlertes;
    final horsLigne = alertes.where((a) => a['type'] == 'HORS_LIGNE').length;
    final stockBas = alertes.where((a) => a['type'] == 'STOCK_BAS').length;
    final synthese = [
      if (horsLigne > 0) '$horsLigne station(s) ne répondent plus',
      if (stockBas > 0) '$stockBas station(s) presque à court de tickets en ligne',
    ].join(' · ');

    return NafaCard(
      padding: EdgeInsets.zero,
      accentTopColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF6FAFF), AppColors.surface],
              ),
            ),
            child: Row(children: [
              const Expanded(
                child: Text('Aujourd\'hui sur votre réseau',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: AppColors.primaryDark)),
              ),
              Tooltip(
                message: 'Un ticket acheté sur une station est valable sur toutes les autres.',
                child: const NafaPill(label: 'Stations reliées', icon: Icons.hub_outlined),
              ),
            ]),
          ),
          LayoutBuilder(builder: (context, c) {
            final colonnes = c.maxWidth > 760 ? 4 : 2;
            final largeur = c.maxWidth / colonnes;
            return Wrap(children: chiffres.map((w) => SizedBox(width: largeur, child: w)).toList());
          }),
          if (synthese.isNotEmpty)
            InkWell(
              onTap: () => setState(() => _vue = 'stations'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: const BoxDecoration(
                  color: AppColors.warningSoft,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(AppRadius.lg)),
                ),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, size: 20, color: AppColors.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(synthese,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.warning)),
                  ),
                  if (MediaQuery.sizeOf(context).width >= 600)
                    const Text('Voir le détail par station',
                        style: TextStyle(fontSize: 13, color: AppColors.warning, decoration: TextDecoration.underline))
                  else
                    const Icon(Icons.chevron_right_rounded, color: AppColors.warning),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chiffre(String label, String valeur, IconData icone, Color couleur, {String? detail}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: couleur.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Icon(icone, size: 19, color: couleur),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 2, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valeur, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
            ),
            if (detail != null) Text(detail, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
        ),
      ]),
    );
  }

  // ----- 2. Choix de la vue -----

  Widget _selecteurVue() {
    final nbStations = _stationsApercu.length;
    return Row(children: [
      Expanded(
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 'stations', icon: const Icon(Icons.router_outlined), label: Text('Stations ($nbStations)')),
            const ButtonSegment(value: 'antennes', icon: Icon(Icons.settings_input_antenna), label: Text('Antennes')),
          ],
          selected: {_vue},
          onSelectionChanged: (v) => setState(() => _vue = v.first),
          style: SegmentedButton.styleFrom(
            backgroundColor: AppColors.surface,
            selectedBackgroundColor: AppColors.primarySoft,
            selectedForegroundColor: AppColors.primaryGlow,
            foregroundColor: AppColors.textSecondary,
            side: const BorderSide(color: AppColors.border),
            padding: const EdgeInsets.symmetric(vertical: 14),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    ]);
  }

  // ----- 3. Vue Stations : une carte par station, avec ses propres alertes -----

  Widget _vueStations() {
    final sites = _stationsApercu;
    if (sites.isEmpty) {
      return const NafaCard(
        child: NafaEmptyState(
          icon: Icons.router_outlined,
          titre: 'Aucune station',
          message: 'Inscrivez une station depuis l\'onglet Mes stations.',
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (sites.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            const Expanded(
              child: Text('Mêmes forfaits partout ? Copiez ceux d\'une station sur les autres.',
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => _alignerForfaits(sites),
              icon: const Icon(Icons.sync, size: 18),
              label: const Text('Aligner les forfaits'),
            ),
          ]),
        ),
      LayoutBuilder(builder: (context, c) {
        final colonnes = c.maxWidth > 900 ? 2 : 1;
        final largeur = (c.maxWidth - 14 * (colonnes - 1)) / colonnes;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: sites.map((s) => SizedBox(width: largeur, child: _carteStation(s))).toList(),
        );
      }),
    ]);
  }

  Widget _carteStation(Map<String, dynamic> s) {
    final enLigne = s['enLigne'] == true;
    final actif = s['statut'] == 'ACTIF';
    final ventes = Map<String, dynamic>.from((s['ventesJour'] ?? {}) as Map);
    final materiel = [s['routerBoard'], s['routerosVersion'] != null ? 'RouterOS ${s['routerosVersion']}' : null]
        .whereType<String>()
        .join(' · ');
    final alertes = _toutesAlertes.where((a) => a['siteId'] == s['id']).toList();
    final stock = (s['stockEnLigne'] ?? 0) as num;

    Widget mesure(String label, String valeur, {Color couleur = AppColors.primaryDark}) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(valeur, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: couleur)),
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
        );

    return NafaCard(
      padding: EdgeInsets.zero,
      hoverable: true,
      accentTopColor: !actif
          ? AppColors.warning
          : enLigne
              ? AppColors.success
              : AppColors.danger,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: enLigne
                      ? [AppColors.success.withValues(alpha: 0.18), AppColors.success.withValues(alpha: 0.06)]
                      : [AppColors.surfaceElevated, AppColors.surfaceElevated],
                ),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: enLigne ? AppColors.success.withValues(alpha: 0.25) : AppColors.border,
                ),
              ),
              child: Icon(Icons.router_rounded, color: enLigne ? AppColors.success : AppColors.textMuted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s['nom']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                Text(materiel.isNotEmpty ? materiel : (s['adresse'] ?? '—').toString(),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ]),
            ),
            const SizedBox(width: 8),
            !actif
                ? const NafaPill.warning('En attente du script')
                : enLigne
                    ? const NafaPill.success('En ligne', pulse: true)
                    : const NafaPill.danger('Hors ligne'),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Builder(builder: (context) {
            final m = [
              mesure('Ventes du jour', '${ventes['nombre'] ?? 0}'),
              mesure('Recettes', _fcfa((ventes['montant'] ?? 0) as num)),
              mesure('Connectés', '${s['sessionsActives'] ?? 0}'),
              mesure('Tickets en ligne', '$stock', couleur: stock < 5 ? AppColors.warning : AppColors.primaryDark),
            ];
            // Sur téléphone : 2 x 2 pour que les libellés ne se touchent pas
            if (MediaQuery.sizeOf(context).width < 600) {
              return Column(children: [
                Row(children: [m[0], m[1]]),
                const SizedBox(height: 12),
                Row(children: [m[2], m[3]]),
              ]);
            }
            return Row(children: m);
          }),
        ),
        if (alertes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Column(
              children: alertes.map((a) {
                final hl = a['type'] == 'HORS_LIGNE';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Icon(hl ? Icons.wifi_off_rounded : Icons.inventory_2_outlined,
                        size: 16, color: hl ? AppColors.danger : AppColors.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hl ? 'Le routeur ne répond plus' : 'Stock de tickets en ligne presque vide',
                        style: TextStyle(fontSize: 13, color: hl ? AppColors.danger : AppColors.warning, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                );
              }).toList(),
            ),
          ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _vue = 'antennes';
                  _siteAntennesId = '${s['id']}';
                });
                _chargerEquipements();
              },
              icon: const Icon(Icons.settings_input_antenna, size: 18),
              label: Text('Antennes (${s['equipements'] ?? 0})'),
            ),
          ]),
        ),
      ]),
    );
  }

  // ----- 4. Vue Antennes : station choisie, puis ses antennes -----

  Widget _vueAntennes() {
    if (widget.sites.isEmpty) {
      return const NafaCard(
        child: NafaEmptyState(icon: Icons.settings_input_antenna, titre: 'Inscrivez d\'abord une station'),
      );
    }
    final mobile = MediaQuery.sizeOf(context).width < 600;
    final choix = DropdownButtonFormField<String>(
      value: _siteAntennesId,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Station', prefixIcon: Icon(Icons.router_outlined)),
      items: widget.sites.map((s) => DropdownMenuItem(value: s.id, child: Text(s.nom, overflow: TextOverflow.ellipsis))).toList(),
      onChanged: (v) {
        setState(() => _siteAntennesId = v);
        _chargerEquipements();
      },
    );
    final ajouter = ElevatedButton.icon(
      onPressed: _ajouterAntenne,
      icon: const Icon(Icons.add),
      label: const Text('Ajouter une antenne'),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (mobile) ...[choix, const SizedBox(height: 10), ajouter] else Row(children: [Expanded(child: choix), const SizedBox(width: 12), ajouter]),
      const SizedBox(height: 8),
      const Text(
        'IP, nom du réseau, clé et scripts sont générés pour chaque antenne. Les modèles compatibles se configurent tout seuls une fois branchés sur le routeur.',
        style: TextStyle(fontSize: 13, color: AppColors.textMuted),
      ),
      const SizedBox(height: 16),
      if (_equipements.isEmpty)
        NafaCard(
          child: NafaEmptyState(
            icon: Icons.settings_input_antenna,
            titre: 'Aucune antenne sur cette station',
            message: 'Ajoutez un point d\'accès WiFi ou un lien radio vers une autre station.',
          ),
        )
      else
        LayoutBuilder(builder: (context, c) {
          final colonnes = c.maxWidth > 900 ? 2 : 1;
          final largeur = (c.maxWidth - 14 * (colonnes - 1)) / colonnes;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: _equipements.map((e) => SizedBox(width: largeur, child: _carteAntenne(e))).toList(),
          );
        }),
    ]);
  }

  Widget _carteAntenne(Map<String, dynamic> e) {
    final info = Map<String, dynamic>.from((e['modeleInfo'] ?? {}) as Map);
    final lien = e['role'] == 'PTP_EMETTEUR';
    final lienSite = e['lienSite'] is Map ? (e['lienSite'] as Map)['nom'] : null;
    final auto = info['autoConfig'] == 'SSH_AIROS' || info['autoConfig'] == 'SSH_OPENWRT';
    final faits = e['autoConfig'] is Map ? (e['autoConfig'] as Map).keys.map((k) => '$k').toSet() : <String>{};

    final Widget statut;
    if (!auto) {
      statut = const NafaPill.neutral('Configuration manuelle (fiche)');
    } else if (lien) {
      final n = ['EMETTEUR', 'RECEPTEUR'].where(faits.contains).length;
      statut = n == 2
          ? const NafaPill.success('Lien configuré', icon: Icons.check_rounded)
          : NafaPill.warning('$n / 2 antennes configurées');
    } else {
      statut = faits.contains('AP')
          ? const NafaPill.success('Configurée', icon: Icons.check_rounded)
          : const NafaPill.warning('À configurer');
    }

    return NafaCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(lien ? Icons.settings_input_antenna : Icons.wifi_tethering, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${e['nom']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                if ('${e['nom']}' != '${info['modele'] ?? e['modele']}')
                  Text('${info['marque'] ?? ''} ${info['modele'] ?? e['modele']}'.trim(),
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary))
                else if (info['marque'] != null)
                  Text('${info['marque']}', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                Wrap(spacing: 14, runSpacing: 4, children: [
                  if (e['ipGestion'] != null) _detail(Icons.lan_outlined, '${e['ipGestion']}'),
                  _detail(lien ? Icons.link_rounded : Icons.wifi_rounded,
                      lien ? 'Lien vers ${lienSite ?? 'une autre station'}' : 'Diffuse le WiFi du site'),
                ]),
              ]),
            ),
          ]),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 12), child: Align(alignment: Alignment.centerLeft, child: statut)),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            if (auto)
              TextButton.icon(
                onPressed: () => _autoConfigurer(e),
                icon: const Icon(Icons.auto_fix_high, size: 18),
                label: const Text('Configurer'),
              ),
            TextButton.icon(
              onPressed: () => _ouvrirConfiguration('${e['id']}'),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const Text('Fiche'),
              style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Retirer cette antenne',
              icon: const Icon(Icons.delete_outline, color: AppColors.textMuted),
              onPressed: () => _confirmerSuppression(e),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _detail(IconData icone, String texte) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 15, color: AppColors.textMuted),
        const SizedBox(width: 4),
        Text(texte, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      ]);

  Future<void> _confirmerSuppression(Map<String, dynamic> e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retirer cette antenne ?'),
        content: Text('« ${e['nom']} » sera retirée de la station. L\'antenne elle-même garde sa configuration.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) _supprimer('${e['id']}');
  }

  // ------------------------------------------------------------------
  // Actions
  // ------------------------------------------------------------------

  Future<void> _alignerForfaits(List<Map<String, dynamic>> sites) async {
    String? source = '${sites.first['id']}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Aligner les forfaits'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Les forfaits (durée, débit, prix) de la station modèle seront copiés sur toutes vos autres stations.'),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: source,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Station modèle'),
              items: sites.map((s) => DropdownMenuItem(value: '${s['id']}', child: Text('${s['nom']}'))).toList(),
              onChanged: (v) => setD(() => source = v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Aligner')),
          ],
        ),
      ),
    );
    if (ok != true || source == null || !mounted) return;
    try {
      final res = await _api.post(Endpoints.synchroniserProfils, data: {'sourceSiteId': source});
      final data = Map<String, dynamic>.from(res.data as Map);
      _snack('${data['message']} ${data['note'] ?? ''}', AppColors.success);
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    }
  }

  Future<void> _ajouterAntenne() async {
    if (_catalogue.isEmpty || _siteAntennesId == null) return;
    Map<String, dynamic> modele = _catalogue.first;
    String role = 'AP_HOTSPOT';
    String? lienSiteId;
    final nomCtrl = TextEditingController();
    final macCtrl = TextEditingController();
    final autresSites = widget.sites.where((s) => s.id != _siteAntennesId).toList();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final estPtp = modele['type'] == 'PTP';
          return AlertDialog(
            title: const Text('Ajouter une antenne'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                DropdownButtonFormField<String>(
                  value: '${modele['cle']}',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Modèle'),
                  items: _catalogue
                      .map((m) => DropdownMenuItem(
                            value: '${m['cle']}',
                            child: Text('${m['marque']} — ${m['modele']}', overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setD(() {
                    modele = _catalogue.firstWhere((m) => m['cle'] == v);
                    if (modele['type'] != 'PTP') role = 'AP_HOTSPOT';
                  }),
                ),
                if (modele['note'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${modele['note']}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ),
                if (estPtp) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: role,
                    decoration: const InputDecoration(labelText: 'Usage'),
                    items: const [
                      DropdownMenuItem(value: 'PTP_EMETTEUR', child: Text('Relier une autre station (lien radio)')),
                      DropdownMenuItem(value: 'AP_HOTSPOT', child: Text('Diffuser le WiFi du site')),
                    ],
                    onChanged: (v) => setD(() => role = v ?? 'AP_HOTSPOT'),
                  ),
                ],
                if (estPtp && role == 'PTP_EMETTEUR') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: lienSiteId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Station distante à relier'),
                    items: autresSites.map((s) => DropdownMenuItem(value: s.id, child: Text(s.nom))).toList(),
                    onChanged: (v) => setD(() => lienSiteId = v),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Nom (ex : Terrasse, Lien Pissy)')),
                const SizedBox(height: 12),
                TextField(
                  controller: macCtrl,
                  decoration: const InputDecoration(labelText: 'Adresse MAC (facultatif, sur l\'étiquette)'),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Générer la configuration')),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    if (role == 'PTP_EMETTEUR' && lienSiteId == null) {
      _snack('Choisissez la station distante à relier.', AppColors.warning);
      return;
    }
    try {
      final res = await _api.post(Endpoints.equipements, data: {
        'siteId': _siteAntennesId,
        'modele': modele['cle'],
        'nom': nomCtrl.text.trim().isEmpty ? modele['modele'] : nomCtrl.text.trim(),
        'role': role,
        if (macCtrl.text.trim().isNotEmpty) 'mac': macCtrl.text.trim(),
        if (lienSiteId != null) 'lienSiteId': lienSiteId,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      await _chargerEquipements();
      if (!mounted) return;
      _afficherConfiguration(Map<String, dynamic>.from(data['configuration'] as Map));
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    }
  }

  Future<void> _ouvrirConfiguration(String id) async {
    try {
      final res = await _api.get(Endpoints.configurationEquipement(id));
      final data = Map<String, dynamic>.from(res.data as Map);
      if (!mounted) return;
      _afficherConfiguration(Map<String, dynamic>.from(data['configuration'] as Map));
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    }
  }

  /// Configuration automatique d'une antenne (Ubiquiti airOS, Wavlink / NC-link OpenWrt)
  /// branchée sur le routeur de la station.
  Future<void> _autoConfigurer(Map<String, dynamic> e) async {
    final lien = e['role'] == 'PTP_EMETTEUR';
    final info = Map<String, dynamic>.from((e['modeleInfo'] ?? {}) as Map);
    final openwrt = info['autoConfig'] == 'SSH_OPENWRT';
    final acces = info['acces'] is Map ? Map<String, dynamic>.from(info['acces'] as Map) : <String, dynamic>{};
    final ipUsineConnue = RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch('${acces['ip'] ?? ''}');
    final faits = e['autoConfig'] is Map ? (e['autoConfig'] as Map).keys.map((k) => '$k').toSet() : <String>{};
    String cote = faits.contains('EMETTEUR') ? 'RECEPTEUR' : 'EMETTEUR';
    String port = 'ether3';
    bool avance = !ipUsineConnue;
    final loginCtrl = TextEditingController();
    final mdpCtrl = TextEditingController();
    final ipCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Configurer automatiquement'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                lien
                    ? 'Branchez UNE antenne du lien (neuve ou remise à zéro) sur le routeur de cette station. '
                        'Configurez l\'émettrice puis la réceptrice, avant de les poser.'
                    : 'Branchez l\'antenne (neuve ou remise à zéro) sur le routeur de cette station, à l\'endroit où elle restera.',
                style: const TextStyle(fontSize: 13),
              ),
              if (lien) ...[
                const SizedBox(height: 14),
                const Text('Antenne branchée', style: TextStyle(fontWeight: FontWeight.w600)),
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: 'EMETTEUR',
                  groupValue: cote,
                  onChanged: (v) => setD(() => cote = v!),
                  title: Text('Émettrice${faits.contains('EMETTEUR') ? ' (déjà faite)' : ''}'),
                ),
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: 'RECEPTEUR',
                  groupValue: cote,
                  onChanged: (v) => setD(() => cote = v!),
                  title: Text('Réceptrice${faits.contains('RECEPTEUR') ? ' (déjà faite)' : ''}'),
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: port,
                decoration: const InputDecoration(labelText: 'Port du routeur utilisé'),
                items: const ['ether2', 'ether3', 'ether4', 'ether5']
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (v) => setD(() => port = v ?? port),
              ),
              TextButton(
                onPressed: () => setD(() => avance = !avance),
                child: Text(avance ? 'Masquer les options' : 'Antenne déjà configurée ?'),
              ),
              if (avance) ...[
                if (!ipUsineConnue)
                  const Text(
                    'Adresse d\'usine variable pour ce modèle : indiquez l\'adresse IP actuelle de l\'antenne (étiquette ou notice).',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                TextField(
                  controller: loginCtrl,
                  decoration: InputDecoration(labelText: 'Identifiant actuel (défaut : ${openwrt ? 'root' : 'ubnt'})'),
                ),
                TextField(controller: mdpCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe actuel')),
                TextField(controller: ipCtrl, decoration: const InputDecoration(labelText: 'Adresse IP actuelle (si connue)')),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Configurer')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          SizedBox(width: 16),
          Expanded(child: Text('Configuration en cours… (jusqu\'à 1 minute)')),
        ]),
      ),
    );

    Map<String, dynamic>? data;
    String? erreur;
    try {
      final res = await _api.dio.post(
        Endpoints.autoConfigurerEquipement('${e['id']}'),
        data: {
          if (lien) 'cote': cote,
          'port': port,
          if (loginCtrl.text.trim().isNotEmpty) 'login': loginCtrl.text.trim(),
          if (loginCtrl.text.trim().isNotEmpty) 'motDePasse': mdpCtrl.text,
          if (ipCtrl.text.trim().isNotEmpty) 'ipActuelle': ipCtrl.text.trim(),
        },
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );
      data = Map<String, dynamic>.from(res.data as Map);
    } catch (err) {
      erreur = err is DioException && err.response?.data is Map
          ? '${(err.response!.data as Map)['message'] ?? 'Échec de la configuration.'}\n\n${(err.response!.data as Map)['secours'] ?? ''}'
          : _message(err);
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await _chargerEquipements();
    if (!mounted) return;

    if (erreur != null) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Configuration impossible'),
          content: Text(erreur!),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _ouvrirConfiguration('${e['id']}');
              },
              child: const Text('Voir la fiche'),
            ),
          ],
        ),
      );
      return;
    }

    final r = Map<String, dynamic>.from((data!['resultat'] ?? {}) as Map);
    final notes = (r['aVerifier'] as List? ?? []).map((x) => '$x').toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.check_circle, color: AppColors.success),
          SizedBox(width: 8),
          Expanded(child: Text('Antenne configurée')),
        ]),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${data!['message']}'),
            const SizedBox(height: 8),
            Text('${data['suite']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            const Text('Accès administrateur de l\'antenne (à conserver) :', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            SelectableText('Identifiant : ${r['login']}\nMot de passe : ${r['motDePasse']}',
                style: const TextStyle(fontFamily: 'monospace')),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...notes.map((n) => Text('• $n', style: const TextStyle(fontSize: 12, color: AppColors.warning))),
            ],
          ]),
        ),
        actions: [
          if (!lien)
            TextButton(
              onPressed: () => _verifierAntenne('${e['id']}', null),
              child: const Text('Vérifier'),
            ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _verifierAntenne(String id, String? cote) async {
    try {
      final res = await _api.post(Endpoints.verifierEquipement(id), data: {if (cote != null) 'cote': cote});
      final d = Map<String, dynamic>.from(res.data as Map);
      if (d['joignable'] == true) {
        _snack('L\'antenne répond à l\'adresse ${d['ip']}.', AppColors.success);
      } else {
        _snack('Pas encore de réponse de ${d['ip']} : patientez la fin du redémarrage puis réessayez.', AppColors.warning);
      }
    } catch (err) {
      _snack(_message(err), AppColors.danger);
    }
  }

  Future<void> _supprimer(String id) async {
    try {
      await _api.delete(Endpoints.equipement(id));
      if (!mounted) return;
      await _chargerEquipements();
    } catch (e) {
      _snack(_message(e), AppColors.danger);
    }
  }

  void _afficherConfiguration(Map<String, dynamic> cfg) {
    final sections = (cfg['sections'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final scripts = (cfg['scripts'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final modele = Map<String, dynamic>.from((cfg['modele'] ?? {}) as Map);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(20),
          children: [
            Text('${modele['marque'] ?? ''} ${modele['modele'] ?? ''}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            Text('${cfg['roleLibelle'] ?? ''}', style: const TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 16),
            ...sections.map((s) {
              final etapes = (s['etapes'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${s['titre']}', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
                  const SizedBox(height: 6),
                  ...etapes.asMap().entries.map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text.rich(TextSpan(children: [
                          TextSpan(
                            text: '${entry.key + 1}. ${entry.value['titre']} : ',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: '${entry.value['detail']}'),
                        ])),
                      )),
                ]),
              );
            }),
            ...scripts.map((sc) => Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.primaryDark,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('${sc['nom']} → ${sc['cible']}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12)),
                      ),
                      IconButton(
                        tooltip: 'Copier',
                        icon: const Icon(Icons.copy, color: Colors.white, size: 18),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: '${sc['contenu']}'));
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Script copié')));
                          }
                        },
                      ),
                    ]),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: SelectableText('${sc['contenu']}',
                          style: const TextStyle(color: Color(0xFFBAE6FD), fontFamily: 'monospace', fontSize: 11)),
                    ),
                  ]),
                )),
          ],
        ),
      ),
    );
  }
}
