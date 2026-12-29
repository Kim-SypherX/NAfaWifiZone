import '../../core/api/api_client.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/profil_model.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/ticket_card.dart';
import '../../shared/widgets/responsive_app_shell.dart';
import 'historique_ventes_screen.dart';
import 'impression_ticket_widget.dart';
import '../../routes/app_router.dart';

class GenerationTicketScreen extends StatefulWidget {
  const GenerationTicketScreen({super.key});

  @override
  State<GenerationTicketScreen> createState() => _GenerationTicketScreenState();
}

class _GenerationTicketScreenState extends State<GenerationTicketScreen> {
  int _currentIndex = 0;
  bool _isLoading = false;
  bool _isGenerating = false;
  List<ProfilModel> _profils = [];
  ProfilModel? _selectedProfil;
  String _modePaiement = 'ESPECES';
  TicketModel? _lastGeneratedTicket;

  @override
  void initState() {
    super.initState();
    _loadProfils();
  }

  Future<void> _loadProfils() async {
    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();
    final siteId = auth.currentUser?.siteId;

    if (siteId != null) {
      try {
        final response = await auth.apiClient.get(Endpoints.siteDetails(siteId));
        if (response.statusCode == 200 && response.data['success'] == true) {
          final List list = response.data['site']?['profils'] ?? [];
          setState(() {
            _profils = list.map((p) => ProfilModel.fromJson(p)).toList();
            if (_profils.isNotEmpty) _selectedProfil = _profils.first;
          });
        }
      } catch (e) {
        _erreur(e);
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _genererTicket() async {
    if (_selectedProfil == null) return;
    setState(() => _isGenerating = true);

    final auth = context.read<AuthService>();
    try {
      final response = await auth.apiClient.post(
        Endpoints.genererTicket,
        data: {
          'siteId': auth.currentUser?.siteId ?? _selectedProfil!.siteId,
          'profilId': _selectedProfil!.id,
          'modePaiement': _modePaiement,
        },
      );

      if (response.statusCode == 201 && response.data['success'] == true) {
        final brut = Map<String, dynamic>.from(response.data['ticket'] as Map);
        // L'API renvoie { ticket: { ticket, qrCode } }
        final ticket = TicketModel.fromJson(
          brut['ticket'] is Map ? Map<String, dynamic>.from(brut['ticket'] as Map) : brut,
        );
        setState(() {
          _lastGeneratedTicket = ticket;
        });
        if (mounted) {
          _showTicketDialog(ticket);
        }
      }
    } catch (e) {
      // Jamais de code inventé : un ticket absent de la base serait refusé par le routeur
      _erreur(e);
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  void _erreur(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: AppColors.danger, content: Text(ApiClient.messageErreur(e))),
    );
  }

  void _showTicketDialog(TicketModel ticket) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Ticket Créé & Validé !',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: TicketCard(
            ticket: ticket,
            compact: true,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                  child: const Text('Fermer', style: TextStyle(color: AppColors.textSecondary)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ticket.isCommissionVente
                    ? OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: AppColors.error,
                              content: Text('Impression refusée : Ce ticket est sous le modèle Commission sur vente.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.print_disabled, size: 16, color: AppColors.error),
                        label: const Text('Impression Refusée', style: TextStyle(color: AppColors.error), overflow: TextOverflow.ellipsis),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.error),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      )
                    : ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          ImpressionTicketWidget.printTicket(context, ticket);
                        },
                        icon: const Icon(Icons.print, size: 16),
                        label: const Text('Imprimer Reçu (80mm)', overflow: TextOverflow.ellipsis),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();

    return ResponsiveAppShell(
      title: 'Caisse',
      subtitle: '${authService.currentUser?.nom ?? "Agent"} • ${authService.currentUser?.siteNom ?? "Station Active"}',
      roleLabel: 'Agent de caisse',
      roleColor: AppColors.secondary,
      userName: authService.currentUser?.nom ?? 'Agent Guichet',
      currentIndex: _currentIndex,
      onIndexChanged: (index) => setState(() => _currentIndex = index),
      onLogout: () async {
        await authService.logout();
        if (context.mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(AppRouter.login, (route) => false);
        }
      },
      onRefresh: _loadProfils,
      items: const [
        NavShellItem(icon: Icons.point_of_sale_outlined, activeIcon: Icons.point_of_sale, label: 'Caisse', shortLabel: 'Caisse'),
        NavShellItem(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long, label: 'Historique des ventes', shortLabel: 'Historique'),
      ],
      body: _buildBody(context, authService),
    );
  }

  Widget _buildBody(BuildContext context, AuthService authService) {
    if (_currentIndex == 1) {
      return const HistoriqueVentesScreen();
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final mobile = MediaQuery.sizeOf(context).width < 700;
    final contenu = SingleChildScrollView(
      padding: EdgeInsets.all(mobile ? 16.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
                      // Bandeau Station
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.storefront, color: AppColors.primary, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    authService.currentUser?.siteNom ?? 'Station WiFi Zone',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.textPrimary),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Choisissez la formule, encaissez, remettez le code au client',
                                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      const Text(
                        '1. CHOISISSEZ LA FORMULE DEMANDÉE PAR LE CLIENT',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 14),

                      // Grille des formules
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: MediaQuery.of(context).size.width > 900 ? 4 : (MediaQuery.of(context).size.width > 600 ? 3 : 2),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.55,
                        ),
                        itemCount: _profils.length,
                        itemBuilder: (context, index) {
                          final p = _profils[index];
                          final isSelected = _selectedProfil?.id == p.id;

                          return InkWell(
                            onTap: () => setState(() => _selectedProfil = p),
                            borderRadius: BorderRadius.circular(16),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isSelected ? AppColors.primarySoft : AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected ? AppColors.primary : AppColors.border,
                                  width: isSelected ? 2 : 1,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: AppColors.primary.withValues(alpha: 0.25),
                                          blurRadius: 16,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        p.formattedDuree,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary),
                                      ),
                                      if (isSelected) const Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceElevated,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Débit: ${p.debit}',
                                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppColors.secondary),
                                    ),
                                  ),
                                  Text(
                                    Formatters.currency(p.prix),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.success,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 28),

                      const Text(
                        '2. MOYEN D\'ENCAISSEMENT',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 14),

                      Row(
                        children: [
                          _buildPaymentTile('Espèces', 'ESPECES', icon: Icons.payments_outlined, color: AppColors.cashGreen),
                          const SizedBox(width: 8),
                          _buildPaymentTile('Wave', 'WAVE', imageAsset: 'assets/images/wave.png', color: AppColors.waveBlue),
                          const SizedBox(width: 8),
                          _buildPaymentTile('Orange', 'ORANGE_MONEY', imageAsset: 'assets/images/orange_money.jpg', color: AppColors.orangeMoney),
                          const SizedBox(width: 8),
                          _buildPaymentTile('Moov', 'MOOV_MONEY', imageAsset: 'assets/images/moov_money.jpg', color: AppColors.primaryDark),
                        ],
                      ),
                      const SizedBox(height: 32),

                      if (!mobile) _boutonEncaisser(),

                      if (_lastGeneratedTicket != null) ...[
                        const SizedBox(height: 32),
                        const Text(
                          'DERNIER TICKET ÉMIS',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 12),
                        TicketCard(
                          ticket: _lastGeneratedTicket!,
                          onPrint: () => ImpressionTicketWidget.printTicket(context, _lastGeneratedTicket!),
                        ),
                      ],
                    ],
                  ),
                );
    if (!mobile) return contenu;
    // Sur téléphone, le bouton d'encaissement reste toujours visible en bas de l'écran
    return Column(
      children: [
        Expanded(child: contenu),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: _boutonEncaisser(),
        ),
      ],
    );
  }

  Widget _boutonEncaisser() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _isGenerating || _selectedProfil == null ? null : _genererTicket,
        icon: _isGenerating
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.confirmation_number_outlined),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _isGenerating ? 'Création du ticket…' : 'Encaisser ${Formatters.currency(_selectedProfil?.prix ?? 0)}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentTile(String label, String value, {IconData? icon, String? imageAsset, required Color color}) {
    final isSelected = _modePaiement == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _modePaiement = value),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.15) : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? color : AppColors.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (imageAsset != null)
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    imageAsset,
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, stack) => Icon(icon ?? Icons.payments_outlined, size: 20, color: isSelected ? color : AppColors.textSecondary),
                  ),
                )
              else
                Icon(icon ?? Icons.payments_outlined, size: 22, color: isSelected ? color : AppColors.textSecondary),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? color : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
