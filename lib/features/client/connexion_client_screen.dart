import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api/endpoints.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/platform_redirect.dart';
import '../../shared/widgets/nafa_ui.dart';
import 'widgets/profil_card_horizontal.dart';

class ConnexionClientScreen extends StatefulWidget {
  final String? initialSiteId;
  final String? initialMac;
  final String? initialLinkLoginOnly;
  final String? initialJeton;

  const ConnexionClientScreen({
    super.key,
    this.initialSiteId,
    this.initialMac,
    this.initialLinkLoginOnly,
    this.initialJeton,
  });

  @override
  State<ConnexionClientScreen> createState() => _ConnexionClientScreenState();
}

class _ConnexionClientScreenState extends State<ConnexionClientScreen> {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 8),
  ));

  String _siteId = 'site-proprio-1';
  String _siteNom = 'NABYOURE WIFI ZONE';
  String _mac = '';
  String _linkLoginOnly = '';
  String _linkOrig = '';

  bool _isLoading = true;
  bool _isPurchasing = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _profils = [];
  Map<String, dynamic>? _selectedProfil;
  Map<String, dynamic>? _ticketAchete;

  // Fournisseur actif côté serveur : 'SIRAPAY' (par défaut) ou 'ORANGE_MONEY_SMS' (repli)
  String _paiementMode = 'SIRAPAY';
  bool get _estSirapay => _paiementMode == 'SIRAPAY';

  // Paiement en cours (SiraPay ou repli SMS Orange Money)
  Map<String, dynamic>? _paiementEnCours;
  String _statutPaiement = 'EN_ATTENTE';
  bool _verificationEnCours = false;
  String? _jetonRetour;
  bool _retourSirapayDetecte = false;
  int _suiviGeneration = 0;
  bool _verificationTxn = false;
  final TextEditingController _txnController = TextEditingController();

  // Formulaire de paiement
  final _paiementFormKey = GlobalKey<FormState>();
  final TextEditingController _telephoneController = TextEditingController();

  // Mode de saisie directe d'un ticket existant
  bool _showDirectLogin = false;
  final _manualCodeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _extractParameters();
    _fetchProfilsDisponibles();
    _reprendrePaiementSiRetour();
  }

  @override
  void dispose() {
    _manualCodeController.dispose();
    _telephoneController.dispose();
    _arreterSuivi();
    _txnController.dispose();
    super.dispose();
  }

  void _extractParameters() {
    try {
      final uri = Uri.base;
      final q = <String, String>{...uri.queryParameters};
      if (uri.fragment.isNotEmpty) {
        final fragUri = Uri.tryParse(uri.fragment);
        if (fragUri != null) {
          q.addAll(fragUri.queryParameters);
        }
      }

      _siteId = widget.initialSiteId ??
          q['siteId'] ??
          q['site'] ??
          q['hotspotId'] ??
          'site-proprio-1';

      _siteNom = q['ssid'] ??
          q['siteNom'] ??
          q['nom'] ??
          q['name'] ??
          q['hotspot'] ??
          q['station'] ??
          'NABYOURE WIFI ZONE';

      _mac = widget.initialMac ?? q['mac'] ?? '';
      _linkLoginOnly = widget.initialLinkLoginOnly ??
          q['linkLoginOnly'] ??
          q['login_url'] ??
          '';
      _linkOrig = q['linkOrig'] ?? '';
      _jetonRetour = widget.initialJeton ?? q['jeton'];
      _retourSirapayDetecte = q.containsKey('sirapay_paiement') || (_jetonRetour != null && _jetonRetour!.isNotEmpty);
    } catch (_) {
      _siteId = 'site-proprio-1';
      _siteNom = 'NABYOURE WIFI ZONE';
    }
  }

  static const String _prefPendingJeton = 'sirapay_pending_jeton';

  Future<void> _memoriserJetonEnAttente(String? jeton) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (jeton == null || jeton.isEmpty) {
        await prefs.remove(_prefPendingJeton);
      } else {
        await prefs.setString(_prefPendingJeton, jeton);
      }
    } catch (_) {}
  }

  /// Au retour de la page SiraPay, ne valide JAMAIS sur les paramètres d'URL :
  /// interroge systématiquement le serveur Nafa qui vérifie auprès de l'API SiraPay.
  Future<void> _reprendrePaiementSiRetour() async {
    String? jeton = _jetonRetour;
    if ((jeton == null || jeton.isEmpty) && _retourSirapayDetecte) {
      try {
        final prefs = await SharedPreferences.getInstance();
        jeton = prefs.getString(_prefPendingJeton);
      } catch (_) {}
    }
    if (jeton == null || jeton.isEmpty) return;

    setState(() {
      _paiementEnCours = {
        'fournisseur': 'SIRAPAY',
        'jeton': jeton,
      };
      _statutPaiement = 'EN_ATTENTE';
    });
    await _verifierPaiementMaintenant(jeton: jeton, demarrerBoucleSiAttente: true);
  }

  Future<void> _fetchProfilsDisponibles() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final url = Endpoints.profilsDisponibles(_siteId);
      final response = await _dio.get(url);

      if (response.statusCode == 200 && response.data['success'] == true) {
        final site = response.data['site'] as Map<String, dynamic>?;
        final modeServeur = response.data['paiementMode']?.toString();
        final list = (response.data['profils'] as List<dynamic>?)
            ?.map((e) => Map<String, dynamic>.from(e))
            .toList() ?? [];

        setState(() {
          if (modeServeur == 'SIRAPAY' || modeServeur == 'ORANGE_MONEY_SMS') {
            _paiementMode = modeServeur!;
          }
          if (site != null) {
            if (site['id'] != null && site['id'].toString().trim().isNotEmpty) {
              _siteId = site['id'].toString();
            }
            if (site['nom'] != null && site['nom'].toString().trim().isNotEmpty) {
              _siteNom = site['nom'].toString();
            }
          }
          _profils = list;
          // Premier pass en stock ; aucun pre-choix si tout est epuise
          final enStock = list.where((p) => ((p['stockDisponible'] as num?) ?? 0) > 0);
          _selectedProfil = enStock.isNotEmpty ? enStock.first : null;
          _errorMessage = null;
          _isLoading = false;
        });
        return;
      }
    } catch (e) {
      debugPrint('Erreur chargement profils: $e');
    }

    // Jamais de forfaits inventés : prix et stock doivent venir de la station
    if (!mounted) return;
    setState(() {
      _profils = [];
      _selectedProfil = null;
      _errorMessage = 'Impossible de charger les forfaits de cette station. Vérifiez votre connexion puis réessayez.';
      _isLoading = false;
    });
  }

  String _messageErreur(Object e, String defaut) {
    if (e is DioException && e.response?.data is Map) {
      return (e.response?.data['message'] ?? defaut).toString();
    }
    return e.toString().replaceAll('Exception: ', '');
  }

  void _afficherErreur(String msg) {
    setState(() => _errorMessage = msg);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
      );
    }
  }

  /// Étape 1 : réserve un ticket et redirige vers SiraPay (ou USSD Orange Money en mode repli).
  Future<void> _acheterTicket({
    String? modePaiement,
    String? telephone,
  }) async {
    if (_selectedProfil == null) return;
    if (!_estSirapay && modePaiement != 'ORANGE_MONEY') {
      _afficherErreur('Seul Orange Money est disponible pour le moment.');
      return;
    }

    setState(() {
      _isPurchasing = true;
      _errorMessage = null;
    });

    try {
      String? urlRetourWeb;
      if (kIsWeb) {
        urlRetourWeb = '${Uri.base.scheme}://${Uri.base.authority}${Uri.base.path}';
      }

      final response = await _dio.post(
        Endpoints.initierPaiement,
        data: {
          'siteId': _siteId,
          'profilId': _selectedProfil!['id'],
          'clientMac': _mac,
          if (telephone != null && telephone.isNotEmpty) 'telephone': telephone,
          'linkLoginOnly': _linkLoginOnly.isNotEmpty ? _linkLoginOnly : null,
          'linkOrig': _linkOrig.isNotEmpty ? _linkOrig : null,
          if (urlRetourWeb != null) 'urlRetour': urlRetourWeb,
        },
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final estReponseSirapay = data['fournisseur'] == 'SIRAPAY' || data['lienPaiement'] != null;

      if (estReponseSirapay && data['jeton'] != null) {
        await _memoriserJetonEnAttente('${data['jeton']}');
      }

      setState(() {
        _paiementMode = estReponseSirapay ? 'SIRAPAY' : 'ORANGE_MONEY_SMS';
        _paiementEnCours = data;
        _statutPaiement = 'EN_ATTENTE';
        _isPurchasing = false;
      });
      _demarrerSuivi();

      if (estReponseSirapay && data['lienPaiement'] != null) {
        openUrlInBrowser('${data['lienPaiement']}');
      } else if (data['telUri'] != null) {
        openUrlInBrowser('${data['telUri']}');
      }
    } catch (e) {
      setState(() => _isPurchasing = false);
      _afficherErreur(_messageErreur(e, 'Erreur lors du lancement du paiement.'));
    }
  }

  Future<void> _verifierPaiementMaintenant({String? jeton, bool demarrerBoucleSiAttente = false}) async {
    final cible = jeton ?? _paiementEnCours?['jeton']?.toString();
    if (cible == null || cible.isEmpty) return;
    setState(() => _verificationEnCours = true);
    try {
      final response = await _dio.get(
        Endpoints.suiviPaiement(cible),
        queryParameters: {'verifier': '1'},
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      _appliquerEtat(data);
      if (demarrerBoucleSiAttente && mounted && _paiementEnCours != null && _statutPaiement == 'EN_ATTENTE') {
        _demarrerSuivi();
      }
    } catch (e) {
      if (demarrerBoucleSiAttente) {
        _demarrerSuivi();
      } else {
        _afficherErreur(_messageErreur(e, 'Impossible de vérifier le paiement pour le moment.'));
      }
    } finally {
      if (mounted) setState(() => _verificationEnCours = false);
    }
  }

  /// Étape 2 : attend la confirmation. Chaque requête reste ouverte côté serveur
  /// (jusqu'à 20 s) et revient à l'instant où le SMS Orange Money est reçu par la
  /// passerelle : le client voit « paiement confirmé » en même temps que le SMS d'Orange.
  void _demarrerSuivi() {
    final generation = ++_suiviGeneration;
    _boucleSuivi(generation);
  }

  void _arreterSuivi() => _suiviGeneration++;

  Future<void> _boucleSuivi(int generation) async {
    while (mounted && generation == _suiviGeneration) {
      final jeton = _paiementEnCours?['jeton'];
      if (jeton == null) return;
      try {
        final response = await _dio.get(
          Endpoints.suiviPaiement('$jeton'),
          queryParameters: {'attente': 20},
          options: Options(receiveTimeout: const Duration(seconds: 30)),
        );
        if (generation != _suiviGeneration) return;
        _appliquerEtat(Map<String, dynamic>.from(response.data as Map));
        // Délai écoulé ou paiement expiré : on relance aussitôt (petit répit si expiré)
        if (_statutPaiement == 'EXPIRE') await Future.delayed(const Duration(seconds: 5));
      } catch (_) {
        // Coupure réseau passagère : on réessaie un peu plus tard
        await Future.delayed(const Duration(seconds: 3));
      }
    }
  }

  void _appliquerEtat(Map<String, dynamic> data) {
    if (!mounted) return;
    final statut = '${data['statut']}';
    if (statut == 'CONFIRME' && data['ticket'] != null) {
      _arreterSuivi();
      _memoriserJetonEnAttente(null);
      setState(() {
        _ticketAchete = Map<String, dynamic>.from(data['ticket'] as Map);
        _paiementEnCours = null;
        _statutPaiement = statut;
        _errorMessage = null;
      });
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(children: [
            const Icon(Icons.verified_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text('${data['message'] ?? 'Paiement Mobile Money confirmé.'}')),
          ]),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
      return;
    }
    if (statut == 'ANNULE') {
      _arreterSuivi();
      _memoriserJetonEnAttente(null);
      setState(() {
        _paiementEnCours = null;
        _statutPaiement = statut;
        _errorMessage = data['message']?.toString() ?? 'Le paiement a été annulé. Vous pouvez choisir un pass et réessayer.';
      });
      return;
    }
    if (statut == 'A_REMBOURSER') {
      _arreterSuivi();
      _memoriserJetonEnAttente(null);
    }
    setState(() {
      if (_paiementEnCours != null) {
        _paiementEnCours = {..._paiementEnCours!, ...data};
      }
      _statutPaiement = statut;
      if (data['message'] != null) _errorMessage = '${data['message']}';
    });
  }

  /// Repli : le client a payé depuis un autre numéro, il saisit l'ID de transaction.
  Future<void> _verifierTransaction() async {
    final jeton = _paiementEnCours?['jeton'];
    final txn = _txnController.text.trim();
    if (jeton == null || txn.isEmpty) return;
    setState(() => _verificationTxn = true);
    try {
      final response = await _dio.post(Endpoints.transactionPaiement('$jeton'), data: {'transactionId': txn});
      _appliquerEtat(Map<String, dynamic>.from(response.data as Map));
    } catch (e) {
      _afficherErreur(_messageErreur(e, 'Transaction introuvable.'));
    } finally {
      if (mounted) setState(() => _verificationTxn = false);
    }
  }

  Future<void> _annulerPaiement() async {
    final jeton = _paiementEnCours?['jeton']?.toString();
    _arreterSuivi();
    await _memoriserJetonEnAttente(null);
    setState(() {
      _paiementEnCours = null;
      _errorMessage = null;
    });
    if (jeton != null && jeton.isNotEmpty) {
      try {
        final res = await _dio.post(Endpoints.annulerPaiement(jeton));
        if (res.data is Map && (res.data as Map)['statut'] == 'CONFIRME') {
          _appliquerEtat(Map<String, dynamic>.from(res.data as Map));
        }
      } catch (_) {}
    }
  }

  void _declencherConnexion([String? directCode]) {
    final code = directCode ?? _ticketAchete?['code'] ?? _manualCodeController.text.trim();
    if (code.isEmpty) return;

    final base = _linkLoginOnly.isNotEmpty ? _linkLoginOnly : 'http://10.10.1.1/login';
    String targetUrl = '$base?username=${Uri.encodeComponent(code)}&password=${Uri.encodeComponent(code)}';
    if (_linkOrig.isNotEmpty) {
      targetUrl += '&dst=${Uri.encodeComponent(_linkOrig)}';
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.wifi_rounded, color: Colors.white),
            const SizedBox(width: 10),
            const Expanded(child: Text('Connexion au WiFi en cours…')),
          ],
        ),
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );

    openUrlInBrowser(targetUrl);
  }

  // ==========================================================================
  // INTERFACE : parcours en 3 gestes (choisir → payer → connecté)
  // ==========================================================================

  /// "2M/2M" -> "2 Mb/s"
  String _debitLisible(dynamic debit) {
    final brut = '${debit ?? ''}'.split('/').first.trim().toUpperCase();
    final m = RegExp(r'^(\d+(?:\.\d+)?)\s*([KMG]?)').firstMatch(brut);
    if (m == null) return brut;
    final unite = {'K': 'kb/s', 'M': 'Mb/s', 'G': 'Gb/s'}[m.group(2)] ?? 'Mb/s';
    return '${m.group(1)} $unite';
  }

  void _copier(String texte, String message) {
    Clipboard.setData(ClipboardData(text: texte));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final etroit = MediaQuery.sizeOf(context).width < 420;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: EdgeInsets.fromLTRB(etroit ? 14 : 20, 16, etroit ? 14 : 20, 28),
              children: [
                _buildHeader(),
                const SizedBox(height: 16),
                if (_errorMessage != null && _paiementEnCours == null && _ticketAchete == null) ...[
                  NafaNotice.error(_errorMessage!),
                  if (_profils.isEmpty && !_isLoading)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                        onPressed: _fetchProfilsDisponibles,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Réessayer'),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
                if (_ticketAchete != null)
                  _buildRecu()
                else if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 80),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (_paiementEnCours == null) ...[
                    _buildModeSwitch(),
                    const SizedBox(height: 16),
                  ],
                  if (_showDirectLogin && _paiementEnCours == null) _buildDirectLoginCard() else _buildPurchaseFlow(),
                ],
                const SizedBox(height: 28),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primarySoft, AppColors.surfaceLight],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const NafaBrand(size: 28),
              const Spacer(),
              if (_profils.isNotEmpty) const NafaPill.success('Station ouverte', icon: Icons.circle),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 6))],
                ),
                child: const Icon(Icons.wifi_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _siteNom,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primaryDark, letterSpacing: -0.4, height: 1.15),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Internet rapide, connecté en moins d\'une minute',
                      style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModeSwitch() {
    Widget bouton(String label, IconData icon, bool actif, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: actif ? AppColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              boxShadow: actif ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 2))] : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: actif ? AppColors.primary : AppColors.textMuted),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: actif ? AppColors.primaryDark : AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        children: [
          bouton('Acheter un pass', Icons.shopping_bag_outlined, !_showDirectLogin, () => setState(() => _showDirectLogin = false)),
          bouton('J\'ai un ticket', Icons.confirmation_number_outlined, _showDirectLogin, () => setState(() => _showDirectLogin = true)),
        ],
      ),
    );
  }

  Widget _buildPurchaseFlow() {
    final enCours = _paiementEnCours != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NafaCard(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NafaStep(
                numero: 1,
                titre: enCours ? 'Pass choisi' : 'Choisissez votre pass',
                fait: enCours,
              ),
              const SizedBox(height: 14),
              if (_profils.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text('Aucun pass n\'est proposé sur cette station pour le moment.', style: TextStyle(color: AppColors.textMuted)),
                )
              else
                _buildHorizontalPassCarousel(verrouille: enCours),
              if (!enCours)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _showVideoTutorialModal(context),
                    icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
                    label: const Text('Comment ça marche ? (vidéo 30 s)'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        NafaCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NafaStep(
                numero: 2,
                titre: _estSirapay ? 'Payez par Mobile Money' : 'Payez avec Orange Money',
                sousTitre: _estSirapay
                    ? 'Choisissez votre réseau sur la page sécurisée SiraPay, ticket immédiat'
                    : 'Validé avec votre code secret, ticket immédiat',
              ),
              const SizedBox(height: 16),
              if (enCours) _buildPaiementEnCours() else _buildPaiementForm(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHorizontalPassCarousel({bool verrouille = false}) {
    final items = verrouille && _selectedProfil != null ? [_selectedProfil!] : _profils;
    return SizedBox(
      height: 158,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final p = items[index];
            final stock = (p['stockDisponible'] as num?)?.toInt() ?? 0;
            final duree = (p['duree'] as num?)?.toInt() ?? 60;
            final prix = ((p['prix'] as num?) ?? 0).toDouble();
            final choisi = verrouille || _selectedProfil?['id'] == p['id'];

            return ProfilCardHorizontal(
              id: '${p['id']}',
              nom: '${p['nom'] ?? formatDuree(duree)}',
              dureeMinutes: duree,
              debit: _debitLisible(p['debit']),
              prix: prix,
              stockDisponible: verrouille && stock <= 0 ? 1 : stock,
              isSelected: choisi,
              width: 174,
              onSelect: verrouille ? null : () => setState(() => _selectedProfil = p),
            );
          },
        ),
      ),
    );
  }

  Widget _logoOperateur(String asset) {
    return Container(
      width: 30,
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image.asset(asset, fit: BoxFit.contain),
      ),
    );
  }

  Widget _buildPaiementForm() {
    final p = _selectedProfil;
    if (_estSirapay) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 56,
            child: ElevatedButton(
              onPressed: p == null || _isPurchasing ? null : _soumettrePaiement,
              child: _isPurchasing
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_rounded, size: 18),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            p == null ? 'Choisissez un pass' : 'Payer ${formatFcfa((p['prix'] as num?) ?? 0)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _logoOperateur('assets/images/orange_money.jpg'),
              const SizedBox(width: 6),
              _logoOperateur('assets/images/moov_money.jpg'),
              const SizedBox(width: 6),
              _logoOperateur('assets/images/wave.png'),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Vous serez redirigé vers SiraPay pour régler avec le réseau Mobile Money de votre choix. Votre code WiFi s\'affichera automatiquement.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Form(
      key: _paiementFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _telephoneController,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1),
            decoration: const InputDecoration(
              labelText: 'Votre numéro Orange Money',
              hintText: '70 00 00 00',
              prefixIcon: Icon(Icons.phone_iphone_rounded),
              prefixText: '+226  ',
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) return 'Saisissez votre numéro Orange Money';
              final digits = value.replaceAll(RegExp(r'\D'), '');
              final local = digits.startsWith('226') && digits.length == 11 ? digits.substring(3) : digits;
              if (local.length != 8) return 'Le numéro doit avoir 8 chiffres';
              return null;
            },
            onFieldSubmitted: (_) => _soumettrePaiement(),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 56,
            child: ElevatedButton(
              onPressed: p == null || _isPurchasing ? null : _soumettrePaiement,
              child: _isPurchasing
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_rounded, size: 18),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            p == null ? 'Choisissez un pass' : 'Payer ${formatFcfa((p['prix'] as num?) ?? 0)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset('assets/images/orange_money.jpg', width: 28, height: 28, fit: BoxFit.cover),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Votre téléphone ouvre un code Orange Money : validez avec votre code secret. Le ticket s\'affiche ici tout seul.',
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _soumettrePaiement() {
    if (_selectedProfil == null || _isPurchasing) return;
    if (_estSirapay) {
      _acheterTicket();
      return;
    }
    if (!(_paiementFormKey.currentState?.validate() ?? false)) return;
    _acheterTicket(modePaiement: 'ORANGE_MONEY', telephone: _telephoneController.text.trim());
  }

  Widget _buildPaiementEnCours() {
    final p = _paiementEnCours!;
    final expire = _statutPaiement == 'EXPIRE';
    final aRembourser = _statutPaiement == 'A_REMBOURSER';
    final estFluxSirapay = p['fournisseur'] == 'SIRAPAY' || p['lienPaiement'] != null || (p['ussd'] == null && _estSirapay);

    if (estFluxSirapay) {
      final lien = '${p['lienPaiement'] ?? ''}'.trim();
      final montant = (p['montant'] as num?) ?? (_selectedProfil?['prix'] as num?);
      final enModeTest = p['mode'] == 'test';

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: aRembourser || expire ? AppColors.warningSoft : AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                if (!expire && !aRembourser)
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                else
                  Icon(aRembourser ? Icons.support_agent_rounded : Icons.timer_off_rounded, color: AppColors.warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    aRembourser
                        ? 'Paiement reçu : le gérant doit intervenir'
                        : expire
                            ? 'Délai de 30 minutes dépassé sans paiement'
                            : 'Confirmation SiraPay en attente…',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark, fontSize: 15),
                  ),
                ),
                if (montant != null)
                  Text(formatFcfa(montant), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.primaryDark)),
              ],
            ),
          ),
          if (enModeTest) ...[
            const SizedBox(height: 10),
            const Align(
              alignment: Alignment.centerLeft,
              child: NafaPill.warning('Mode test SiraPay', icon: Icons.science_outlined),
            ),
          ],
          if (aRembourser && _errorMessage != null) ...[
            const SizedBox(height: 10),
            NafaNotice.warning(_errorMessage!),
          ],
          const SizedBox(height: 16),
          if (!expire && !aRembourser) ...[
            const Text(
              'Terminez votre règlement sur la page SiraPay. Dès validation, votre code WiFi apparaît automatiquement sur cet écran.',
              style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 14),
            if (lien.isNotEmpty) ...[
              ElevatedButton.icon(
                onPressed: () => openUrlInBrowser(lien),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Ouvrir la page de paiement SiraPay'),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: _verificationEnCours ? null : () => _verifierPaiementMaintenant(),
              icon: _verificationEnCours
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.sync_rounded, size: 18),
              label: const Text('J\'ai payé, vérifier maintenant'),
            ),
            const SizedBox(height: 12),
          ],
          if (p['reference'] != null)
            Text('Référence : ${p['reference']}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          if (expire)
            ElevatedButton(onPressed: _annulerPaiement, child: const Text('Recommencer'))
          else
            TextButton(onPressed: _annulerPaiement, child: const Text('Annuler et choisir un autre pass')),
        ],
      );
    }

    final ussd = '${p['ussd'] ?? ''}';

    Widget etape(int n, String texte, {Widget? enfant}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
              child: Text('$n', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(texte, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                  ),
                  if (enfant != null) ...[const SizedBox(height: 10), enfant],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: aRembourser || expire ? AppColors.warningSoft : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            children: [
              if (!expire && !aRembourser)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
              else
                Icon(aRembourser ? Icons.support_agent_rounded : Icons.timer_off_rounded, color: AppColors.warning),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  aRembourser
                      ? 'Paiement reçu : le gérant doit intervenir'
                      : expire
                          ? 'Délai dépassé, le pass n\'a pas été payé'
                          : 'En attente de votre paiement…',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark, fontSize: 15),
                ),
              ),
              Text(formatFcfa((p['montant'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.primaryDark)),
            ],
          ),
        ),
        if (aRembourser && _errorMessage != null) ...[
          const SizedBox(height: 10),
          NafaNotice.warning(_errorMessage!),
        ],
        const SizedBox(height: 18),
        if (!expire && !aRembourser) ...[
          etape(
            1,
            'Composez ce code sur votre téléphone',
            enfant: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () => _copier(ussd, 'Code copié'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.orangeMoney.withValues(alpha: 0.5), width: 1.5),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      color: const Color(0xFFFFF7ED),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(ussd, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 1, color: AppColors.primaryDark)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.copy_rounded, size: 18, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () => openUrlInBrowser('${p['telUri']}'),
                  icon: const Icon(Icons.dialpad_rounded),
                  label: const Text('Ouvrir le composeur'),
                ),
              ],
            ),
          ),
          etape(2, 'Validez avec votre code secret Orange Money'),
          etape(3, 'Votre ticket apparaît ici automatiquement'),
        ],
        Text('Référence : ${p['reference'] ?? '-'}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        const SizedBox(height: 6),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            title: const Text('Payé depuis un autre numéro ?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
            children: [
              const Text('Saisissez l\'ID de transaction reçu par SMS d\'Orange Money.', style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _txnController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(hintText: 'Ex : MP241203.1000.A1', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _verificationTxn ? null : _verifierTransaction,
                  child: _verificationTxn
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Vérifier'),
                ),
              ]),
            ],
          ),
        ),
        if (expire)
          ElevatedButton(onPressed: _annulerPaiement, child: const Text('Recommencer'))
        else
          TextButton(onPressed: _annulerPaiement, child: const Text('Annuler et choisir un autre pass')),
      ],
    );
  }

  Widget _buildRecu() {
    final t = _ticketAchete!;
    final code = '${t['code'] ?? ''}';
    final duree = (t['duree'] as num?)?.toInt() ?? 60;
    final txn = t['transactionId'] as String?;

    Widget detail(String label, String valeur) => Expanded(
          child: Column(
            children: [
              Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              Text(valeur, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
            ],
          ),
        );

    return NafaCard(
      borderColor: AppColors.success.withValues(alpha: 0.4),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: AppColors.successSoft, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: AppColors.success, size: 38),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'C\'est payé, vous êtes prêt !',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primaryDark),
          ),
          const SizedBox(height: 4),
          Text(
            '${t['nomProfil'] ?? 'Pass WiFi'} · ${formatFcfa((t['prix'] as num?) ?? 0)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: AppColors.textMuted),
          ),
          const SizedBox(height: 20),
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => _copier(code, 'Code du ticket copié'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.border, width: 1.5),
              ),
              child: Column(
                children: [
                  const Text('VOTRE CODE WIFI', style: TextStyle(fontSize: 12, letterSpacing: 1.5, fontWeight: FontWeight.w700, color: AppColors.textMuted)),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(code, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 6, color: AppColors.primaryDark)),
                  ),
                  const SizedBox(height: 4),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.copy_rounded, size: 14, color: AppColors.textMuted),
                      SizedBox(width: 4),
                      Text('Toucher pour copier', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            detail('Durée', formatDuree(duree)),
            detail('Débit', _debitLisible(t['debit'])),
            detail(
              'Paiement',
              t['modePaiement'] == 'SIRAPAY'
                  ? (t['reseau'] != null && '${t['reseau']}'.isNotEmpty ? 'SiraPay (${t['reseau']})' : 'SiraPay')
                  : (t['modePaiement'] == 'ORANGE_MONEY' ? 'Orange Money' : '${t['modePaiement'] ?? '-'}'),
            ),
          ]),
          const SizedBox(height: 20),
          SizedBox(
            height: 56,
            child: ElevatedButton.icon(
              onPressed: () => _declencherConnexion(),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
              icon: const Icon(Icons.wifi_rounded),
              label: const Text('Me connecter maintenant', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Gardez ce code : il vous reconnecte tant que votre pass est valable. La durée démarre à la première connexion.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.35),
          ),
          if (txn != null && txn.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText('Transaction : $txn', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => setState(() => _ticketAchete = null),
            child: const Text('Acheter un autre pass'),
          ),
        ],
      ),
    );
  }

  Widget _buildDirectLoginCard() {
    return NafaCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Vous avez déjà un ticket ?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
          const SizedBox(height: 4),
          const Text('Entrez le code imprimé sur votre ticket ou reçu par SMS.', style: TextStyle(fontSize: 14, color: AppColors.textMuted)),
          const SizedBox(height: 18),
          TextField(
            controller: _manualCodeController,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 6, color: AppColors.primaryDark),
            decoration: const InputDecoration(hintText: '849201'),
            onSubmitted: (_) => _declencherConnexion(),
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _manualCodeController,
            builder: (_, valeur, __) => SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                onPressed: valeur.text.trim().isEmpty ? null : () => _declencherConnexion(),
                icon: const Icon(Icons.wifi_rounded),
                label: const Text('Me connecter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return const Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_user_outlined, size: 15, color: AppColors.textMuted),
            SizedBox(width: 6),
            Text('Paiement sécurisé · Propulsé par NafaCloud', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ],
    );
  }


  void _showVideoTutorialModal(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final screenWidth = MediaQuery.of(ctx).size.width;
        final screenHeight = MediaQuery.of(ctx).size.height;
        final isMobile = screenWidth < 600;

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: isMobile ? 10 : 20,
            vertical: isMobile ? 14 : 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isMobile ? double.infinity : 620,
              maxHeight: screenHeight * 0.94,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                ],
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // En-tête bleu foncé prestige
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: isMobile ? 14 : 20, vertical: 14),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF071E42), Color(0xFF034694)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(21)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFF38BDF8), size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tutoriel Vidéo : Achat & Connexion',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Démonstration complète de la connexion en direct',
                                style: TextStyle(
                                  color: Color(0xFFBAE6FD),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, color: Colors.white70),
                          tooltip: 'Fermer',
                        ),
                      ],
                    ),
                  ),

                  // Contenu : Vidéo grand format plein écran sans texte superflu
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(isMobile ? 10 : 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black,
                            border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.3)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: AspectRatio(
                            aspectRatio: 580 / 641,
                            child: Image.asset(
                              'assets/images/demo_tutoriel_achat.webp',
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) {
                                return const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.video_library_rounded, size: 48, color: Color(0xFF38BDF8)),
                                        SizedBox(height: 12),
                                        Text(
                                          'Chargement du tutoriel vidéo...',
                                          style: TextStyle(color: Colors.white70, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Pied du dialogue
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(21)),
                      border: Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                          label: const Text('Fermer et continuer', style: TextStyle(fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
