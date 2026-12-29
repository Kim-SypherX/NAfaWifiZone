import '../../core/api/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/profil_model.dart';
import '../../core/models/site_model.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../agent/impression_ticket_widget.dart';
import 'widgets/dialog_format_impression.dart';
import '../../shared/widgets/nafa_ui.dart';

class GestionTicketsTab extends StatefulWidget {
  final SiteModel? selectedSite;
  final List<SiteModel> sites;
  final ValueChanged<SiteModel>? onSiteChanged;
  final VoidCallback? onRefreshRequested;
  final VoidCallback? onGoToVenteDirecte;

  const GestionTicketsTab({
    super.key,
    required this.selectedSite,
    required this.sites,
    this.onSiteChanged,
    this.onRefreshRequested,
    this.onGoToVenteDirecte,
  });

  @override
  State<GestionTicketsTab> createState() => _GestionTicketsTabState();
}

class _GestionTicketsTabState extends State<GestionTicketsTab> {
  bool _isLoading = false;
  List<TicketModel> _tickets = [];
  String _searchQuery = '';
  String _selectedStatutFilter = 'TOUS'; // TOUS, DISPONIBLE, ACTIF, VENDU, EXPIRE
  String? _selectedProfilFilterId;

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchTickets();
  }

  @override
  void didUpdateWidget(covariant GestionTicketsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedSite?.id != widget.selectedSite?.id) {
      _fetchTickets();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchTickets() async {
    if (widget.selectedSite == null) return;
    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(
        Endpoints.tickets,
        queryParameters: {
          'siteId': widget.selectedSite!.id,
          'limit': 100,
        },
      );

      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['tickets'] ?? [];
        if (mounted) {
          setState(() {
            _tickets = list.map((item) => TicketModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _tickets = []);
        _erreur(e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _erreur(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: AppColors.danger, content: Text(ApiClient.messageErreur(e))),
    );
  }

  List<TicketModel> get _filteredTickets {
    return _tickets.where((t) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toUpperCase();
        final matchesCode = t.code.toUpperCase().contains(q);
        final matchesProfil = t.profil?.nom.toUpperCase().contains(q) ?? false;
        final matchesBeneficiaire = t.beneficiaire?.toUpperCase().contains(q) ?? false;
        if (!matchesCode && !matchesProfil && !matchesBeneficiaire) return false;
      }

      if (_selectedProfilFilterId != null && _selectedProfilFilterId!.isNotEmpty) {
        if (t.profilId != _selectedProfilFilterId) return false;
      }

      if (_selectedStatutFilter == 'DISPONIBLE') {
        return t.statut == TicketStatus.disponible;
      } else if (_selectedStatutFilter == 'EN_LIGNE') {
        return t.isEnLigne && !t.estImprime && t.statut == TicketStatus.disponible;
      } else if (_selectedStatutFilter == 'PHYSIQUE') {
        return (t.isPhysique || t.estImprime) && t.statut == TicketStatus.disponible;
      } else if (_selectedStatutFilter == 'FAMILLE_FIDELITE') {
        return t.isFamille || t.isFidelite;
      } else if (_selectedStatutFilter == 'ACTIF') {
        return t.statut == TicketStatus.actif;
      } else if (_selectedStatutFilter == 'EXPIRE') {
        return t.statut == TicketStatus.expire;
      }

      return true;
    }).toList();
  }

  void _openGenerationModal([ProfilModel? preselectedProfil]) {
    final site = widget.selectedSite ?? (widget.sites.isNotEmpty ? widget.sites.first : null);
    if (site == null || site.profils.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.danger,
          content: Text('Aucun forfait configuré pour cette station : créez d\'abord ses forfaits.'),
        ),
      );
      return;
    }
    final profils = site.profils;

    String typeLot = 'STANDARD'; // 'STANDARD', 'FAMILLE', 'FIDELITE'
    ProfilModel currentProfil = preselectedProfil != null
        ? profils.firstWhere((p) => p.id == preselectedProfil.id, orElse: () => profils.first)
        : profils.first;
    int quantite = 10;
    String canalVente = 'EN_LIGNE'; // 'EN_LIGNE' ou 'PHYSIQUE'
    String modeleFacturation = 'PACK_PREPAYE'; // 'PACK_PREPAYE' ou 'COMMISSION_VENTE'
    String mode = 'STOCK'; // 'STOCK' (Disponible) ou 'VENTE' (Actif direct)
    String modePaiement = 'ESPECES';
    String typeCode = 'NUMERIQUE'; // 'NUMERIQUE', 'ALPHANUMERIQUE', 'LETTRES_MIN'
    int longueur = 6; // 4, 6, 8
    String prefixe = ''; // '', 'NAFA-', ou personnalisé
    String dureeFamille = 'ILLIMITE'; // '1H', '24H', '7J', '30J', 'ILLIMITE'
    String dureeFidelite = '1H'; // '1H', '3H', '24H'

    final qtyController = TextEditingController(text: '10');
    final prefixController = TextEditingController(text: '');
    final beneficiaireController = TextEditingController(text: '');

    void disposeControllers() {
      qtyController.dispose();
      prefixController.dispose();
      beneficiaireController.dispose();
    }

    final isWide = MediaQuery.sizeOf(context).width >= 880;

    Widget buildModalBody(BuildContext dialogCtx, StateSetter setModalState) {
      // Profil adapté selon la catégorie
      ProfilModel lotProfil;
      if (typeLot == 'FAMILLE') {
        int dureeMinutes;
        switch (dureeFamille) {
          case '1H':
            dureeMinutes = 60;
            break;
          case '24H':
            dureeMinutes = 1440;
            break;
          case '7J':
            dureeMinutes = 10080;
            break;
          case '30J':
            dureeMinutes = 43200;
            break;
          default:
            dureeMinutes = 525600;
        }
        lotProfil = ProfilModel(
          id: 'profil-famille',
          nom: 'Accès Famille & Proches ($dureeFamille)',
          duree: dureeMinutes,
          debit: 'Illimité',
          prix: 0,
          siteId: site.id,
        );
      } else if (typeLot == 'FIDELITE') {
        final dureeMinutes = dureeFidelite == '1H' ? 60 : (dureeFidelite == '3H' ? 180 : 1440);
        lotProfil = ProfilModel(
          id: 'profil-fidelite',
          nom: 'Cadeau Fidélité ($dureeFidelite)',
          duree: dureeMinutes,
          debit: '3M/3M',
          prix: 0,
          siteId: site.id,
        );
      } else {
        lotProfil = currentProfil;
      }

      final double valeurTotale = lotProfil.prix * quantite;
      int partNafavision = 0;
      int margeProprietaire = valeurTotale.round();
      int bonusFideliteNafavision = 0;
      double ratioPlateforme = 0.45;
      double ratioProprio = 0.55;

      if (typeLot == 'STANDARD') {
        if (modeleFacturation == 'PACK_PREPAYE') {
          partNafavision = (valeurTotale * 0.45).round();
          margeProprietaire = valeurTotale.round() - partNafavision;
          ratioPlateforme = 0.45;
          ratioProprio = 0.55;
          if (quantite >= 200) bonusFideliteNafavision = 10;
        } else {
          partNafavision = 0;
          margeProprietaire = (valeurTotale * 0.60).round();
          ratioPlateforme = 0.40;
          ratioProprio = 0.60;
        }
      }

      final effPrefix = typeLot == 'FAMILLE'
          ? 'FAM-'
          : (typeLot == 'FIDELITE' ? 'CADEAU-' : prefixe);
      final sampleCode = _generateSampleCode(typeCode, longueur, effPrefix);
      final Color accent = typeLot == 'FAMILLE'
          ? AppColors.secondary
          : (typeLot == 'FIDELITE' ? AppColors.warning : AppColors.primary);
      final List<Color> previewGradient = typeLot == 'FAMILLE'
          ? const [Color(0xFF0A2E36), AppColors.secondary]
          : (typeLot == 'FIDELITE'
              ? const [Color(0xFF451A03), AppColors.warning]
              : const [Color(0xFF071A3A), AppColors.primary]);

      final isCommission = typeLot == 'STANDARD' && modeleFacturation == 'COMMISSION_VENTE';
      final effectiveCanal = isCommission ? 'EN_LIGNE' : canalVente;
      final totalTicketsAvecBonus = quantite + bonusFideliteNafavision;

      final String ctaLabel = typeLot == 'FAMILLE'
          ? 'Créer $quantite accès Famille'
          : (typeLot == 'FIDELITE'
              ? 'Générer $quantite pass Fidélité'
              : (modeleFacturation == 'PACK_PREPAYE'
                  ? 'Payer ${Formatters.currency(partNafavision)} & générer'
                  : 'Générer $quantite tickets (0 F)'));

      void submit() {
        Navigator.of(dialogCtx).pop();
        _executeBatchGeneration(
          profil: lotProfil,
          quantite: quantite,
          modePaiement: modePaiement,
          creerVente: mode == 'VENTE',
          typeCode: typeCode,
          longueur: longueur,
          prefixe: effPrefix,
          canalVente: effectiveCanal,
          typeTicket: typeLot == 'FAMILLE'
              ? 'FAMILLE'
              : (typeLot == 'FIDELITE' ? 'FIDELITE_CLIENT' : 'STANDARD'),
          beneficiaire: typeLot == 'FAMILLE'
              ? (beneficiaireController.text.trim().isNotEmpty
                  ? beneficiaireController.text.trim()
                  : 'Famille & Proches')
              : null,
          modeleFacturation: typeLot == 'STANDARD' ? modeleFacturation : 'GRATUIT',
          redevanceNafavision: partNafavision,
          estImprime: isCommission ? false : (effectiveCanal == 'PHYSIQUE'),
        );
      }

      Widget sectionTitle(String text, {Widget? trailing}) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Text(
                text,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                  letterSpacing: -0.1,
                ),
              ),
              const Spacer(),
              if (trailing != null) trailing,
            ],
          ),
        );
      }

      Widget buildHeader() {
        return Container(
          padding: EdgeInsets.fromLTRB(isWide ? 26 : 20, isWide ? 20 : 14, 16, 18),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: previewGradient,
                  ),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: AppShadows.glow(accent),
                ),
                child: Icon(
                  typeLot == 'FAMILLE'
                      ? Icons.family_restroom_rounded
                      : (typeLot == 'FIDELITE' ? Icons.card_giftcard_rounded : Icons.bolt_rounded),
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Générer un lot de tickets',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.router_rounded, size: 13, color: accent),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            site.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.of(dialogCtx).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surfaceElevated,
                  foregroundColor: AppColors.textSecondary,
                ),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
        );
      }

      Widget buildTicketPreview() {
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: previewGradient,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: AppShadows.hero,
          ),
          child: Stack(
            children: [
              Positioned(
                right: -28,
                top: -28,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1.5),
                  ),
                ),
              ),
              // Encoches de coupon à gauche / droite
              Positioned(
                left: -9,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(color: Color(0xFFF3F7FC), shape: BoxShape.circle),
                  ),
                ),
              ),
              Positioned(
                right: -9,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(color: Color(0xFFF3F7FC), shape: BoxShape.circle),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.wifi_rounded, color: Colors.white, size: 15),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  site.nom.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            typeLot == 'STANDARD' ? Formatters.currency(lotProfil.prix) : 'OFFERT',
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          sampleCode,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          lotProfil.formattedDuree,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          effectiveCanal == 'EN_LIGNE' ? 'Vente en ligne' : 'Ticket papier',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      Widget summaryRow(String label, String value, {Color? valueColor, bool bold = false}) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: bold ? 14 : 12.5,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                    color: valueColor ?? AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      Widget buildSummaryPanel() {
        final topContent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Text(
                  'APERÇU DU TICKET',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppColors.textMuted),
                ),
                const Spacer(),
                if (bonusFideliteNafavision > 0)
                  const NafaPill.warning('+10 offerts', icon: Icons.stars_rounded),
              ],
            ),
            const SizedBox(height: 10),
            buildTicketPreview(),
            const SizedBox(height: 20),
            const Text(
              'RÉCAPITULATIF',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppColors.textMuted),
            ),
            const SizedBox(height: 8),
            summaryRow(
              'Quantité',
              bonusFideliteNafavision > 0
                  ? '$quantite + $bonusFideliteNafavision = $totalTicketsAvecBonus'
                  : '$quantite ticket${quantite > 1 ? 's' : ''}',
            ),
            summaryRow('Formule', lotProfil.nom),
            summaryRow('Canal', effectiveCanal == 'EN_LIGNE' ? 'En ligne' : 'Physique (papier)', valueColor: accent),
            if (typeLot == 'STANDARD') ...[
              const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1)),
              summaryRow('Valeur totale', Formatters.currency(valeurTotale), bold: true),
              const SizedBox(height: 8),
              // Barre visuelle de répartition des revenus
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 8,
                  child: Row(
                    children: [
                      Expanded(
                        flex: (ratioProprio * 100).round(),
                        child: Container(color: AppColors.success),
                      ),
                      Expanded(
                        flex: (ratioPlateforme * 100).round(),
                        child: Container(color: accent),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              summaryRow(
                'Votre marge (${(ratioProprio * 100).round()}%)',
                Formatters.currency(margeProprietaire),
                valueColor: AppColors.success,
                bold: true,
              ),
              summaryRow(
                modeleFacturation == 'PACK_PREPAYE' ? 'À régler (45%)' : 'Commission (40%)',
                modeleFacturation == 'PACK_PREPAYE'
                    ? Formatters.currency(partNafavision)
                    : 'Au fil des ventes',
                valueColor: modeleFacturation == 'PACK_PREPAYE' ? AppColors.primaryGlow : AppColors.secondary,
              ),
            ] else ...[
              const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total à payer', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.success)),
                    Text('0 FCFA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.success)),
                  ],
                ),
              ),
            ],
          ],
        );

        final footerCta = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isCommission)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.danger),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Impression papier désactivée en mode Commission.',
                        style: TextStyle(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: AppShadows.glow(accent),
              ),
              height: 52,
              child: ElevatedButton.icon(
                onPressed: submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: Icon(
                  typeLot == 'FAMILLE'
                      ? Icons.check_circle_outline_rounded
                      : (typeLot == 'FIDELITE' ? Icons.card_giftcard_rounded : Icons.bolt_rounded),
                  size: 20,
                ),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(ctaLabel, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.sync_rounded, size: 13, color: AppColors.textMuted),
                SizedBox(width: 5),
                Text('Prêt pour MikroTik & portail captif', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ],
            ),
          ],
        );

        return Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F7FC),
            border: isWide ? const Border(left: BorderSide(color: AppColors.border)) : const Border(top: BorderSide(color: AppColors.border)),
          ),
          child: isWide
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: SingleChildScrollView(child: topContent)),
                    const SizedBox(height: 16),
                    footerCta,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    topContent,
                    const SizedBox(height: 16),
                    footerCta,
                  ],
                ),
        );
      }

      Widget buildFormColumn() {
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(isWide ? 26 : 20, 20, isWide ? 26 : 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Catégorie du lot
              sectionTitle('Type de lot'),
              Row(
                children: [
                  _buildCategoryCard(
                    title: 'Standard',
                    icon: Icons.confirmation_number_rounded,
                    subtitle: 'Vente client',
                    accentColor: AppColors.primary,
                    isSelected: typeLot == 'STANDARD',
                    onTap: () => setModalState(() {
                      typeLot = 'STANDARD';
                      quantite = 10;
                      qtyController.text = '10';
                    }),
                  ),
                  const SizedBox(width: 10),
                  _buildCategoryCard(
                    title: 'Famille',
                    icon: Icons.family_restroom_rounded,
                    subtitle: 'Accès offert',
                    accentColor: AppColors.secondary,
                    isSelected: typeLot == 'FAMILLE',
                    onTap: () => setModalState(() {
                      typeLot = 'FAMILLE';
                      canalVente = 'PHYSIQUE';
                      quantite = 2;
                      qtyController.text = '2';
                    }),
                  ),
                  const SizedBox(width: 10),
                  _buildCategoryCard(
                    title: 'Fidélité',
                    icon: Icons.card_giftcard_rounded,
                    subtitle: 'Pass cadeau',
                    accentColor: AppColors.warning,
                    isSelected: typeLot == 'FIDELITE',
                    onTap: () => setModalState(() {
                      typeLot = 'FIDELITE';
                      quantite = 5;
                      qtyController.text = '5';
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Options spécifiques Famille
              if (typeLot == 'FAMILLE') ...[
                sectionTitle('Bénéficiaire & durée'),
                TextField(
                  controller: beneficiaireController,
                  decoration: const InputDecoration(
                    labelText: 'Nom du proche ou gérant',
                    hintText: 'ex : Maman, Moussa, Boutique',
                    prefixIcon: Icon(Icons.person_outline_rounded, color: AppColors.secondary),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    {'label': '1 Heure', 'value': '1H'},
                    {'label': '24 Heures', 'value': '24H'},
                    {'label': '7 Jours', 'value': '7J'},
                    {'label': '30 Jours', 'value': '30J'},
                    {'label': 'Illimité', 'value': 'ILLIMITE'},
                  ].map((d) {
                    final sel = dureeFamille == d['value'];
                    return _buildSelectPill(
                      label: d['label']!,
                      selected: sel,
                      accentColor: AppColors.secondary,
                      onTap: () => setModalState(() => dureeFamille = d['value']!),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
              ],

              // Options spécifiques Fidélité
              if (typeLot == 'FIDELITE') ...[
                sectionTitle('Durée offerte'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    {'label': '1 Heure Cadeau', 'value': '1H'},
                    {'label': '3 Heures Cadeau', 'value': '3H'},
                    {'label': '24 Heures Cadeau', 'value': '24H'},
                  ].map((d) {
                    final sel = dureeFidelite == d['value'];
                    return _buildSelectPill(
                      label: d['label']!,
                      selected: sel,
                      accentColor: AppColors.warning,
                      onTap: () => setModalState(() => dureeFidelite = d['value']!),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
              ],

              // Options Standard
              if (typeLot == 'STANDARD') ...[
                sectionTitle('Formule tarifaire'),
                if (profils.length <= 5)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: profils.map((p) {
                      final sel = currentProfil.id == p.id;
                      return InkWell(
                        onTap: () => setModalState(() => currentProfil = p),
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                          decoration: BoxDecoration(
                            color: sel ? AppColors.primarySoft : AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: sel ? AppColors.primary : AppColors.border,
                              width: sel ? 1.8 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                p.nom,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: sel ? AppColors.primaryGlow : AppColors.primaryDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${Formatters.currency(p.prix)} · ${p.formattedDuree}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: sel ? AppColors.primary : AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: profils.any((p) => p.id == currentProfil.id) ? currentProfil.id : profils.first.id,
                        isExpanded: true,
                        items: profils.map((p) {
                          return DropdownMenuItem<String>(
                            value: p.id,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(p.nom, style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text(
                                  '${Formatters.currency(p.prix)} · ${p.formattedDuree}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => currentProfil = profils.firstWhere((p) => p.id == val, orElse: () => profils.first));
                          }
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 20),

                // Modèle économique & Canal côte à côte
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          sectionTitle('Modèle économique'),
                          _buildOptionTile(
                            title: 'Pack Prépayé',
                            subtitle: '45% · Bonus 200+',
                            icon: Icons.layers_rounded,
                            color: AppColors.primary,
                            selected: modeleFacturation == 'PACK_PREPAYE',
                            onTap: () => setModalState(() => modeleFacturation = 'PACK_PREPAYE'),
                          ),
                          const SizedBox(height: 8),
                          _buildOptionTile(
                            title: 'Commission vente',
                            subtitle: '0 F d\'avance · 40%',
                            icon: Icons.percent_rounded,
                            color: AppColors.secondary,
                            selected: modeleFacturation == 'COMMISSION_VENTE',
                            onTap: () => setModalState(() {
                              modeleFacturation = 'COMMISSION_VENTE';
                              canalVente = 'EN_LIGNE';
                            }),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          sectionTitle(
                            'Canal de vente',
                            trailing: const Tooltip(
                              message: 'Un ticket imprimé est aussitôt retiré du stock en ligne (anti-collision).',
                              child: Icon(Icons.verified_user_outlined, size: 15, color: AppColors.success),
                            ),
                          ),
                          _buildOptionTile(
                            title: 'Vente en ligne',
                            subtitle: 'Portail captif',
                            icon: Icons.public_rounded,
                            color: AppColors.primary,
                            selected: effectiveCanal == 'EN_LIGNE',
                            onTap: () => setModalState(() => canalVente = 'EN_LIGNE'),
                          ),
                          const SizedBox(height: 8),
                          _buildOptionTile(
                            title: 'Vente physique',
                            subtitle: isCommission ? 'Bloqué (Commission)' : 'Impression comptoir',
                            icon: isCommission ? Icons.lock_outline_rounded : Icons.print_outlined,
                            color: isCommission ? AppColors.textMuted : AppColors.warning,
                            disabled: isCommission,
                            selected: !isCommission && effectiveCanal == 'PHYSIQUE',
                            onTap: () {
                              if (isCommission) {
                                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.error,
                                    content: Text('Impression refusée : le modèle Commission impose la vente en ligne.'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                                return;
                              }
                              setModalState(() => canalVente = 'PHYSIQUE');
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],

              // Quantité
              sectionTitle(
                'Quantité de tickets',
                trailing: bonusFideliteNafavision > 0
                    ? const NafaPill.warning('Bonus +10 actif', icon: Icons.auto_awesome_rounded)
                    : null,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ...(typeLot == 'FAMILLE'
                          ? [1, 2, 5, 10]
                          : (typeLot == 'FIDELITE' ? [5, 10, 20, 50] : [10, 20, 50, 100, 200, 500]))
                      .map((qty) => _buildSelectPill(
                            label: '$qty',
                            selected: quantite == qty,
                            accentColor: accent,
                            onTap: () => setModalState(() {
                              quantite = qty;
                              qtyController.text = qty.toString();
                            }),
                          )),
                  Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(Icons.remove_rounded, size: 16),
                          onPressed: () {
                            if (quantite > 1) {
                              setModalState(() {
                                quantite--;
                                qtyController.text = quantite.toString();
                              });
                            }
                          },
                        ),
                        SizedBox(
                          width: 48,
                          child: TextField(
                            controller: qtyController,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              fillColor: Colors.transparent,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: (val) {
                              final parsed = int.tryParse(val);
                              if (parsed != null && parsed > 0 && parsed <= 1000) {
                                setModalState(() => quantite = parsed);
                              }
                            },
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          onPressed: () {
                            if (quantite < 1000) {
                              setModalState(() {
                                quantite++;
                                qtyController.text = quantite.toString();
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Format du code (segmenté 3 colonnes)
              sectionTitle('Format des codes'),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    _buildFormatChip(
                      label: 'PIN (1234)',
                      isSelected: typeCode == 'NUMERIQUE',
                      accentColor: accent,
                      onTap: () => setModalState(() => typeCode = 'NUMERIQUE'),
                    ),
                    _buildFormatChip(
                      label: 'Alphanum.',
                      isSelected: typeCode == 'ALPHANUMERIQUE',
                      accentColor: accent,
                      onTap: () => setModalState(() => typeCode = 'ALPHANUMERIQUE'),
                    ),
                    _buildFormatChip(
                      label: 'Minuscules',
                      isSelected: typeCode == 'LETTRES_MIN',
                      accentColor: accent,
                      onTap: () => setModalState(() => typeCode = 'LETTRES_MIN'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Longueur : ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
                      ...[4, 6, 8].map((len) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _buildSelectPill(
                              label: '$len car.',
                              selected: longueur == len,
                              accentColor: accent,
                              onTap: () => setModalState(() => longueur = len),
                            ),
                          )),
                    ],
                  ),
                  if (typeLot == 'STANDARD')
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Préfixe : ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _buildSelectPill(
                            label: 'Aucun',
                            selected: prefixe.isEmpty,
                            accentColor: accent,
                            onTap: () => setModalState(() {
                              prefixe = '';
                              prefixController.text = '';
                            }),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _buildSelectPill(
                            label: 'NAFA-',
                            selected: prefixe == 'NAFA-',
                            accentColor: accent,
                            onTap: () => setModalState(() {
                              prefixe = 'NAFA-';
                              prefixController.text = 'NAFA-';
                            }),
                          ),
                        ),
                        SizedBox(
                          width: 112,
                          height: 36,
                          child: TextField(
                            controller: prefixController,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
                              hintText: 'ex: 1H-',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onChanged: (val) => setModalState(() => prefixe = val),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        );
      }

      if (isWide) {
        final dialogHeight = (MediaQuery.sizeOf(context).height * 0.86).clamp(500.0, 660.0);
        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            width: 920,
            height: dialogHeight,
            decoration: const BoxDecoration(color: AppColors.surface),
            child: Column(
              children: [
                buildHeader(),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 3, child: buildFormColumn()),
                      SizedBox(width: 320, child: buildSummaryPanel()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }

      // Mobile / compact : bottom sheet moderne avec résumé et bouton en bas
      return Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.93),
        padding: EdgeInsets.only(bottom: MediaQuery.of(dialogCtx).viewInsets.bottom),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 32, offset: Offset(0, -8))],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              buildHeader(),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      buildFormColumn(),
                      buildSummaryPanel(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isWide) {
      showDialog(
        context: context,
        barrierColor: AppColors.primaryDark.withValues(alpha: 0.45),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: StatefulBuilder(builder: buildModalBody),
        ),
      ).whenComplete(disposeControllers);
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => StatefulBuilder(builder: buildModalBody),
      ).whenComplete(disposeControllers);
    }
  }

  Widget _buildSelectPill({
    required String label,
    required bool selected,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? accentColor : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? accentColor : AppColors.border),
          boxShadow: selected ? AppShadows.glow(accentColor) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool selected,
    bool disabled = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: disabled
              ? AppColors.surfaceElevated.withValues(alpha: 0.55)
              : (selected ? color.withValues(alpha: 0.09) : AppColors.surfaceLight),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: disabled ? AppColors.border : (selected ? color : AppColors.border),
            width: selected ? 1.7 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: (disabled ? AppColors.textMuted : color).withValues(alpha: selected ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: disabled ? AppColors.textMuted : color),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: disabled ? AppColors.textMuted : AppColors.primaryDark,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: disabled ? AppColors.danger.withValues(alpha: 0.8) : AppColors.textMuted,
                      fontWeight: disabled ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 17, color: color),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryCard({
    required String title,
    required IconData icon,
    required String subtitle,
    Color accentColor = AppColors.primary,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: isSelected ? accentColor.withValues(alpha: 0.08) : AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? accentColor : AppColors.border,
              width: isSelected ? 1.8 : 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.14),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isSelected ? accentColor : accentColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: isSelected ? Colors.white : accentColor, size: 18),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? accentColor : AppColors.primaryDark,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _generateSampleCode(String type, int length, String prefix) {
    String sample;
    if (type == 'NUMERIQUE') {
      sample = '84920153'.substring(0, length);
    } else if (type == 'ALPHANUMERIQUE') {
      sample = '7K9M2PXW'.substring(0, length);
    } else {
      sample = 'a7x9p2wb'.substring(0, length);
    }
    final cleanPrefix = prefix.trim();
    return cleanPrefix.isNotEmpty ? '$cleanPrefix$sample' : sample;
  }

  Widget _buildFormatChip({
    required String label,
    required bool isSelected,
    Color accentColor = AppColors.primary,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.primaryDark.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? accentColor : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _executeBatchGeneration({
    required ProfilModel profil,
    required int quantite,
    required String modePaiement,
    required bool creerVente,
    required String typeCode,
    required int longueur,
    required String prefixe,
    String canalVente = 'EN_LIGNE',
    String typeTicket = 'STANDARD',
    String? beneficiaire,
    String modeleFacturation = 'PACK_PREPAYE',
    int redevanceNafavision = 0,
    bool estImprime = false,
  }) async {
    final site = widget.selectedSite;
    if (site == null) return;

    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();

    final isComVente = modeleFacturation == 'COMMISSION_VENTE';
    final effectiveCanal = isComVente ? 'EN_LIGNE' : canalVente;
    final effectiveEstImprime = isComVente ? false : estImprime;

    List<TicketModel> createdTickets = [];

    try {
      final response = await auth.apiClient.post(
        Endpoints.genererLotTickets,
        data: {
          'siteId': site.id,
          'profilId': profil.id,
          'quantite': quantite,
          'modePaiement': modePaiement,
          'creerVente': creerVente,
          'typeCode': typeCode,
          'longueur': longueur,
          'prefixe': prefixe,
          'canalVente': effectiveCanal,
          'typeTicket': typeTicket,
          'beneficiaire': beneficiaire,
          'modeleFacturation': modeleFacturation,
          'redevanceNafavision': redevanceNafavision,
          'estImprime': effectiveEstImprime,
        },
      );

      if (response.statusCode == 201 && response.data['success'] == true) {
        final List list = response.data['tickets'] ?? [];
        createdTickets = list.map((item) => TicketModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
      }
    } catch (e) {
      // Jamais de codes inventés : ils n'existeraient ni en base ni sur le routeur
      if (mounted) {
        setState(() => _isLoading = false);
        _erreur(e);
      }
      return;
    }

    if (mounted) {
      setState(() {
        _tickets.insertAll(0, createdTickets);
        _isLoading = false;
      });

      _showSuccessBatchDialog(createdTickets, profil);
      widget.onRefreshRequested?.call();
    }
  }

  void _showSuccessBatchDialog(List<TicketModel> newTickets, ProfilModel profil) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: AppColors.success, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${newTickets.length} tickets créés avec succès !',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SizedBox(
            width: double.maxFinite,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Formule : ${profil.nom} (${Formatters.currency(profil.prix)}) • Synchronisés Hotspot',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: newTickets.length,
                    separatorBuilder: (_, __) => const Divider(height: 8),
                    itemBuilder: (context, idx) {
                      final t = newTickets[idx];
                      return Row(
                        children: [
                          Text('#${idx + 1}', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              t.code,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                letterSpacing: 1.5,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, size: 16, color: AppColors.textMuted),
                            tooltip: 'Copier',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: t.code));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Code ${t.code} copié !'), duration: const Duration(seconds: 1)),
                              );
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
          TextButton.icon(
            onPressed: () {
              final allCodes = newTickets.map((t) => t.code).join('\n');
              Clipboard.setData(ClipboardData(text: allCodes));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  backgroundColor: AppColors.success,
                  content: Text('Tous les codes copiés dans le presse-papier !'),
                ),
              );
            },
            icon: const Icon(Icons.copy_all, size: 16),
            label: const Text('Copier les codes'),
          ),
          if (newTickets.isNotEmpty && newTickets.first.isCommissionVente)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.block_rounded, size: 16, color: AppColors.error),
                  SizedBox(width: 8),
                  Text(
                    'Impression refusée (Commission vente)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.error),
                  ),
                ],
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                _openPrintFormatDialog(
                  context,
                  newTickets,
                  siteNom: widget.selectedSite?.nom ?? 'Station WiFi',
                );
              },
              icon: const Icon(Icons.print, size: 16),
              label: const Text('Imprimer la planche'),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            ),
        ],
      ),
    );
  }

  void _openPrintFormatDialog(BuildContext context, List<TicketModel> tickets, {required String siteNom}) {
    DialogFormatImpression.show(
      context,
      tickets: tickets,
      siteNom: siteNom,
      onTicketsPrinted: (printedTickets) async {
        final auth = context.read<AuthService>();
        final ids = printedTickets.map((t) => t.id).toList();
        try {
          await auth.apiClient.post(
            Endpoints.marquerTicketsImprimes,
            data: {'ticketIds': ids},
          );
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(this.context).showSnackBar(
              SnackBar(
                backgroundColor: AppColors.danger,
                duration: const Duration(seconds: 8),
                content: Text(
                  'ATTENTION : tickets imprimés mais non retirés de la vente en ligne (${ApiClient.messageErreur(e)}). '
                  'Relancez l\'impression une fois la connexion rétablie pour éviter une double vente.',
                ),
              ),
            );
          }
          return;
        }

        if (mounted) {
          setState(() {
            final printedIdSet = ids.toSet();
            _tickets = _tickets.map((t) {
              if (printedIdSet.contains(t.id)) {
                return t.copyWith(
                  estImprime: true,
                  canalVente: 'PHYSIQUE',
                );
              }
              return t;
            }).toList();
          });

          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: AppColors.primary,
                content: Row(
                  children: [
                    const Icon(Icons.shield_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${printedTickets.length} tickets marqués comme imprimés et retirés de la vente en ligne (Anti-Collision actif).',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                duration: const Duration(seconds: 4),
              ),
            );
          }
        }
      },
    );
  }

  void _vendreTicketRapide(TicketModel ticket) {
    String mode = 'ESPECES';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dCtx, setDState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.point_of_sale, color: AppColors.success),
              const SizedBox(width: 10),
              Text('Encaisser le ticket ${ticket.code}'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Formule : ${ticket.profil?.nom ?? "Pass WiFi"}'),
              Text('Montant à encaisser : ${Formatters.currency(ticket.profil?.prix ?? 0)}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.success)),
              const SizedBox(height: 14),
              const Text('Moyen de paiement :', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ['ESPECES', 'WAVE', 'ORANGE_MONEY', 'MOOV_MONEY'].map((m) {
                  String label;
                  Widget? avatar;
                  if (m == 'WAVE') {
                    label = 'Wave';
                    avatar = ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Image.asset('assets/images/wave.png', width: 16, height: 16, fit: BoxFit.contain),
                    );
                  } else if (m == 'ORANGE_MONEY') {
                    label = 'Orange Money';
                    avatar = ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Image.asset('assets/images/orange_money.jpg', width: 16, height: 16, fit: BoxFit.contain),
                    );
                  } else if (m == 'MOOV_MONEY') {
                    label = 'Moov Money';
                    avatar = ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Image.asset('assets/images/moov_money.jpg', width: 16, height: 16, fit: BoxFit.contain),
                    );
                  } else {
                    label = 'Espèces';
                    avatar = const Icon(Icons.payments_outlined, size: 16);
                  }

                  return ChoiceChip(
                    avatar: avatar,
                    label: Text(label),
                    selected: mode == m,
                    onSelected: (val) {
                      if (val) setDState(() => mode = m);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
              onPressed: () async {
                Navigator.of(ctx).pop();
                final auth = context.read<AuthService>();
                try {
                  // Vente atomique côté serveur : refusée si un autre caissier l'a déjà vendu
                  await auth.apiClient.post(Endpoints.vendreTicket(ticket.id), data: {'modePaiement': mode});
                } catch (e) {
                  _erreur(e);
                  _fetchTickets();
                  return;
                }
                if (!mounted) return;
                setState(() {
                  final idx = _tickets.indexWhere((t) => t.id == ticket.id);
                  if (idx != -1) {
                    _tickets[idx] = TicketModel(
                      id: ticket.id,
                      code: ticket.code,
                      profilId: ticket.profilId,
                      profil: ticket.profil,
                      siteId: ticket.siteId,
                      siteNom: ticket.siteNom,
                      statut: TicketStatus.actif,
                      modePaiement: mode,
                      createdAt: ticket.createdAt,
                    );
                  }
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.success,
                    content: Text('Ticket ${ticket.code} encaissé en $mode avec succès !'),
                  ),
                );
              },
              child: const Text('Valider la vente'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final site = widget.selectedSite;
    final etroit = MediaQuery.sizeOf(context).width < 700;
    if (site == null) {
      return const Center(
        child: Text('Veuillez sélectionner une station active.', style: TextStyle(color: AppColors.textMuted)),
      );
    }

    final profils = site.profils;

    final filtered = _filteredTickets;
    final totalTickets = _tickets.length;
    final dispoTickets = _tickets.where((t) => t.statut == TicketStatus.disponible).length;
    final actifsTickets = _tickets.where((t) => t.statut == TicketStatus.actif).length;
    final valeurStock = _tickets
        .where((t) => t.statut == TicketStatus.disponible)
        .fold<double>(0.0, (sum, t) => sum + (t.profil?.prix ?? 0.0));

    return RefreshIndicator(
      onRefresh: _fetchTickets,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 16.0 : 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==========================================
            // 1. HEADER STATION & SÉLECTEUR
            // ==========================================
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFF5F9FF), AppColors.surface],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.16)),
                boxShadow: AppShadows.card,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.primary, Color(0xFF0E7490)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: AppShadows.glow(AppColors.primary),
                    ),
                    child: const Icon(Icons.confirmation_number_rounded, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                site.nom,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: AppColors.primaryDark,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 10),
                            site.joignable
                                ? const NafaPill.success('En ligne', pulse: true)
                                : const NafaPill.danger('Hors ligne'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${profils.length} formule(s) • Passerelle 10.${site.subnetOctet}.1.1',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (widget.sites.length > 1 && !etroit) _selecteurStation(),
                ],
              ),
                  if (widget.sites.length > 1 && etroit) ...[
                    const Divider(height: 24),
                    _selecteurStation(),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ==========================================
            // 2. PROFILS TARIPHAIRES CRÉÉS DEPUIS LE DÉBUT
            // ==========================================
            Row(
              children: [
                const Icon(Icons.inventory_2_outlined, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Formules Tarifaires du Routeur',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${profils.length} formules créées',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Cartes des profils
            LayoutBuilder(
              builder: (context, constraints) {
                final crossCount = constraints.maxWidth > 1100
                    ? 4
                    : constraints.maxWidth > 750
                        ? 3
                        : constraints.maxWidth > 500
                            ? 2
                            : 1;

                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossCount,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 150,
                  ),
                  itemCount: profils.length,
                  itemBuilder: (context, index) {
                    final p = profils[index];
                    final countDispo = _tickets.where((t) => t.profilId == p.id && t.statut == TicketStatus.disponible).length;

                    return NafaCard(
                      hoverable: true,
                      accentTopColor: countDispo > 0 ? AppColors.primary : AppColors.warning,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      AppColors.primary.withValues(alpha: 0.16),
                                      AppColors.primary.withValues(alpha: 0.06),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                                ),
                                child: const Icon(Icons.wifi_rounded, color: AppColors.primary, size: 18),
                              ),
                              Text(
                                Formatters.currency(p.prix),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.3,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.nom,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${p.formattedDuree} • Débit ${p.debit}',
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '$countDispo en stock',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: countDispo > 0 ? AppColors.success : AppColors.warning,
                                ),
                              ),
                              InkWell(
                                onTap: () => _openGenerationModal(p),
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.bolt_rounded, size: 14, color: AppColors.primary),
                                      SizedBox(width: 3),
                                      Text(
                                        'Générer',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryGlow,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 28),

            // ==========================================
            // 3. BARRE D'ACTIONS & KPIS
            // ==========================================
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _openGenerationModal(),
                  icon: const Icon(Icons.bolt, color: Colors.white, size: 20),
                  label: const Text(
                    'Générer des tickets',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 4,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    if (_tickets.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Générez d'abord un lot de tickets pour imprimer une planche."),
                          backgroundColor: AppColors.info,
                        ),
                      );
                      _openGenerationModal();
                      return;
                    }
                    final dispo = _tickets.where((t) => t.statut == TicketStatus.disponible).toList();
                    final candidates = dispo.isNotEmpty ? dispo : _tickets;
                    final printable = candidates.where((t) => t.canBePrinted).toList();
                    if (printable.isEmpty) {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          title: const Row(
                            children: [
                              Icon(Icons.block_rounded, color: AppColors.error, size: 26),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text('Impression non autorisée', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                              ),
                            ],
                          ),
                          content: const Text(
                            'Tous les tickets disponibles sont sous le modèle "Commission sur vente".\n\n'
                            'L\'impression sur papier est strictement refusée afin de garantir la perception automatique des commissions de la plateforme via la vente en ligne (portail captif / Mobile Money).',
                            style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.textSecondary),
                          ),
                          actions: [
                            ElevatedButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                              child: const Text('J\'ai compris'),
                            ),
                          ],
                        ),
                      );
                      return;
                    }
                    _openPrintFormatDialog(
                      context,
                      printable,
                      siteNom: site.nom,
                    );
                  },
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text('Imprimer planche de tickets'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final codes = _tickets.where((t) => t.statut == TicketStatus.disponible).map((t) => t.code).join('\n');
                    if (codes.isNotEmpty) {
                      Clipboard.setData(ClipboardData(text: codes));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(backgroundColor: AppColors.success, content: Text('Codes en stock copiés !')),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Aucun ticket disponible à copier.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copier les codes'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Cartes KPIs
            LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 650;
                return GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isCompact ? 2 : 4,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: isCompact ? 144 : 100,
                  ),
                  children: [
                    _buildKpiCard('Total Générés', totalTickets.toString(), Icons.receipt, AppColors.primary),
                    _buildKpiCard('En Stock (Dispo)', dispoTickets.toString(), Icons.check_circle_outline, AppColors.success),
                    _buildKpiCard('Actifs en Session', actifsTickets.toString(), Icons.wifi_tethering, AppColors.secondary),
                    _buildKpiCard('Valeur du Stock', Formatters.currency(valeurStock), Icons.savings_outlined, AppColors.warning),
                  ],
                );
              },
            ),
            const SizedBox(height: 28),

            // ==========================================
            // 4. INVENTAIRE DES TICKETS GÉNÉRÉS
            // ==========================================
            Row(
              children: [
                const Icon(Icons.list_alt, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Inventaire des Tickets',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 20),
                  tooltip: 'Actualiser la liste',
                  onPressed: _fetchTickets,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Barre de recherche et filtres
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border.withValues(alpha: 0.85)),
                boxShadow: AppShadows.card,
              ),
              child: LayoutBuilder(
                builder: (context, searchConstraints) {
                  final isCompactSearch = searchConstraints.maxWidth < 520;
                  final searchField = TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Rechercher par code (ex: 7K39B2)...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  );

                  final dropdownFilter = Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: _selectedProfilFilterId,
                        hint: const Text('Toutes les formules', style: TextStyle(fontSize: 13)),
                        isExpanded: isCompactSearch,
                        dropdownColor: AppColors.surfaceElevated,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Toutes les formules', style: TextStyle(fontSize: 13)),
                          ),
                          ...profils.map((p) => DropdownMenuItem(
                                value: p.id,
                                child: Text(p.nom, style: const TextStyle(fontSize: 13)),
                              )),
                        ],
                        onChanged: (val) => setState(() => _selectedProfilFilterId = val),
                      ),
                    ),
                  );

                  return Column(
                    children: [
                      if (isCompactSearch) ...[
                        searchField,
                        const SizedBox(height: 10),
                        dropdownFilter,
                      ] else ...[
                        Row(
                          children: [
                            Expanded(child: searchField),
                            const SizedBox(width: 12),
                            dropdownFilter,
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      // Filtres de statut et canal (Suggestions 1 & 2)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                      children: [
                        _buildFilterChip('TOUS', 'Tous (${_tickets.length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('DISPONIBLE', 'Disponibles ($dispoTickets)'),
                        const SizedBox(width: 8),
                        _buildFilterChip('EN_LIGNE', 'En Ligne (${_tickets.where((t) => t.isEnLigne && !t.estImprime && t.statut == TicketStatus.disponible).length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('PHYSIQUE', 'Imprimés (${_tickets.where((t) => (t.isPhysique || t.estImprime) && t.statut == TicketStatus.disponible).length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('FAMILLE_FIDELITE', 'Famille & Fidélité (${_tickets.where((t) => t.isFamille || t.isFidelite).length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip('ACTIF', 'Actifs ($actifsTickets)'),
                        const SizedBox(width: 8),
                        _buildFilterChip('EXPIRE', 'Expirés (${_tickets.where((t) => t.statut == TicketStatus.expire).length})'),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
            const SizedBox(height: 16),

            // Liste des tickets
            if (_isLoading)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (filtered.isEmpty)
              Container(
                padding: const EdgeInsets.all(40),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Icon(Icons.confirmation_number_outlined, size: 48, color: AppColors.textMuted.withValues(alpha: 0.5)),
                    const SizedBox(height: 12),
                    const Text(
                      'Aucun ticket trouvé',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Cliquez sur "Générer des tickets" pour créer votre premier lot.',
                      style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => _openGenerationModal(),
                      icon: const Icon(Icons.bolt, size: 18),
                      label: const Text('Générer maintenant'),
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final ticket = filtered[index];
                  return _buildTicketRow(ticket);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _selecteurStation() {
    return DropdownButtonHideUnderline(
      child: DropdownButton<SiteModel>(
        value: widget.selectedSite,
        isExpanded: MediaQuery.sizeOf(context).width < 700,
        dropdownColor: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        hint: const Text('Changer de station'),
        items: widget.sites.map((s) {
          return DropdownMenuItem(
            value: s,
            child: Text(s.nom, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          );
        }).toList(),
        onChanged: (val) {
          if (val != null) widget.onSiteChanged?.call(val);
        },
      ),
    );
  }

  Widget _buildKpiCard(String title, String value, IconData icon, Color color) {
    return NafaStatTile(label: title, valeur: value, icon: icon, color: color);
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _selectedStatutFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? AppColors.primaryGlow : AppColors.textSecondary,
        ),
      ),
      selected: isSelected,
      showCheckmark: false,
      selectedColor: AppColors.primarySoft,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: isSelected ? AppColors.primary : AppColors.border),
      onSelected: (selected) {
        if (selected) setState(() => _selectedStatutFilter = value);
      },
    );
  }

  Widget _buildTicketRow(TicketModel ticket) {
    Color statusColor;
    String statusLabel;
    switch (ticket.statut) {
      case TicketStatus.disponible:
        statusColor = AppColors.success;
        statusLabel = 'DISPONIBLE';
        break;
      case TicketStatus.reserve:
        statusColor = AppColors.textMuted;
        statusLabel = 'RÉSERVÉ';
        break;
      case TicketStatus.vendu:
        statusColor = AppColors.warning;
        statusLabel = 'VENDU';
        break;
      case TicketStatus.actif:
        statusColor = AppColors.primary;
        statusLabel = 'ACTIF';
        break;
      case TicketStatus.expire:
        statusColor = AppColors.danger;
        statusLabel = 'EXPIRÉ';
        break;
    }

    final isImprime = ticket.estImprime || ticket.isPhysique;

    Widget buildCodeBox() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              ticket.code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w800,
                fontSize: 15,
                letterSpacing: 1.5,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: ticket.code));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Code ${ticket.code} copié !'), duration: const Duration(seconds: 1)),
                );
              },
              child: const Icon(Icons.copy, size: 14, color: AppColors.textMuted),
            ),
          ],
        ),
      );
    }

    Widget buildActions() {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ticket.statut == TicketStatus.disponible)
            ElevatedButton.icon(
              onPressed: () => _vendreTicketRapide(ticket),
              icon: const Icon(Icons.point_of_sale, size: 14),
              label: const Text('Vendre', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          const SizedBox(width: 6),
          if (ticket.isCommissionVente)
            IconButton(
              icon: const Icon(Icons.print_disabled_rounded, size: 18, color: AppColors.textMuted),
              tooltip: 'Impression refusée (Modèle Commission sur vente)',
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    backgroundColor: AppColors.error,
                    content: Text(
                      'Impression refusée : Ce ticket est en Commission sur vente (vente en ligne obligatoire pour le prélèvement de la commission).',
                    ),
                    duration: Duration(seconds: 3),
                  ),
                );
              },
            )
          else
            IconButton(
              icon: const Icon(Icons.print, size: 18, color: AppColors.primary),
              tooltip: 'Imprimer ticket 80mm',
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(),
              onPressed: () async {
                // Protection anti-collision automatique lors de l'impression individuelle
                final auth = context.read<AuthService>();
                try {
                  await auth.apiClient.post(
                    Endpoints.marquerTicketsImprimes,
                    data: {'ticketIds': [ticket.id]},
                  );
                } catch (e) {
                  _erreur(e);
                  return;
                }

                if (mounted) {
                  setState(() {
                    _tickets = _tickets.map((t) {
                      if (t.id == ticket.id) {
                        return t.copyWith(estImprime: true, canalVente: 'PHYSIQUE');
                      }
                      return t;
                    }).toList();
                  });
                }

                if (mounted) {
                  ImpressionTicketWidget.printTicket(context, ticket);
                }
              },
            ),
        ],
      );
    }

    List<Widget> buildBadges() {
      return [
        // Badge Statut
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            statusLabel,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: statusColor,
              letterSpacing: 0.5,
            ),
          ),
        ),
        // Badge Canal Vente & Anti-collision (Suggestion 1)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: isImprime
                ? AppColors.warning.withValues(alpha: 0.15)
                : AppColors.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isImprime ? Icons.print_rounded : Icons.public_rounded,
                size: 11,
                color: isImprime ? AppColors.warning : AppColors.primary,
              ),
              const SizedBox(width: 3),
              Text(
                isImprime ? 'Imprimé (Guichet)' : 'En Ligne',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: isImprime ? AppColors.warning : AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        // Badge Spécial Famille / Fidélité (Suggestion 2)
        if (ticket.isFamille)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.family_restroom_rounded, size: 11, color: AppColors.secondary),
                const SizedBox(width: 3),
                Text(
                  ticket.beneficiaire != null && ticket.beneficiaire!.isNotEmpty
                      ? 'Famille : ${ticket.beneficiaire}'
                      : 'Famille & Proches',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          )
        else if (ticket.isFidelite)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.card_giftcard_rounded, size: 11, color: AppColors.warning),
                const SizedBox(width: 3),
                Text(
                  ticket.typeTicket == 'BONUS_NAFAVISION'
                      ? 'Bonus Fidélité NafaVision'
                      : 'Fidélité Client',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.warning,
                  ),
                ),
              ],
            ),
          ),
        // Badge Modèle économique NafaVision (Suggestion 4)
        if (ticket.modeleFacturation == 'PACK_PREPAYE')
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: const Color(0xFF64748B).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Text(
              'Pack Grossiste',
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
            ),
          )
        else if (ticket.isCommissionVente)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.print_disabled, size: 10, color: AppColors.danger),
                SizedBox(width: 3),
                Text(
                  'Com. 40% • Non imprimable',
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.danger),
                ),
              ],
            ),
          ),
      ];
    }

    final metadataText = Text(
      '${(ticket.profil?.prix ?? 0) > 0 ? Formatters.currency(ticket.profil!.prix) : "Accès Offert (0 FCFA)"} • ${ticket.profil?.formattedDuree ?? "60 min"} • Créé le ${Formatters.date(ticket.createdAt)}',
      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
    );

    return LayoutBuilder(
      builder: (context, cardConstraints) {
        final isCompact = cardConstraints.maxWidth < 560;

        if (isCompact) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    buildCodeBox(),
                    const Spacer(),
                    buildActions(),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  ticket.profil?.nom ?? 'Pass Standard',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 3),
                metadataText,
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: buildBadges(),
                ),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              buildCodeBox(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          ticket.profil?.nom ?? 'Pass Standard',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        ...buildBadges(),
                      ],
                    ),
                    const SizedBox(height: 4),
                    metadataText,
                  ],
                ),
              ),
              const SizedBox(width: 10),
              buildActions(),
            ],
          ),
        );
      },
    );
  }
}
