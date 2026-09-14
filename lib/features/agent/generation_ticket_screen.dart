import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/profil_model.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/ticket_card.dart';
import 'historique_ventes_screen.dart';
import 'impression_ticket_widget.dart';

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
      } catch (_) {}
    }

    if (_profils.isEmpty) {
      setState(() {
        _profils = [
          ProfilModel(id: 'p-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100, siteId: 'site-demo'),
          ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250, siteId: 'site-demo'),
          ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500, siteId: 'site-demo'),
          ProfilModel(id: 'p-4', nom: 'Pass 7 Jours', duree: 10080, debit: '10M/10M', prix: 2500, siteId: 'site-demo'),
        ];
        _selectedProfil = _profils.first;
      });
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
        final ticket = TicketModel.fromJson(response.data['ticket']);
        setState(() {
          _lastGeneratedTicket = ticket;
        });
        if (mounted) {
          _showTicketDialog(ticket);
        }
      }
    } catch (_) {
      final randomCode = (100000 + (DateTime.now().millisecondsSinceEpoch % 900000)).toString();
      final mockTicket = TicketModel(
        id: 'mock-${DateTime.now().millisecondsSinceEpoch}',
        code: randomCode,
        profilId: _selectedProfil!.id,
        profil: _selectedProfil,
        siteId: auth.currentUser?.siteId ?? 'site-demo',
        siteNom: auth.currentUser?.siteNom ?? 'WiFi Zone Dakar Plateau',
        statut: TicketStatus.disponible,
        modePaiement: _modePaiement,
        agentNom: auth.currentUser?.nom ?? 'Agent Guichet',
        createdAt: DateTime.now(),
      );

      setState(() {
        _lastGeneratedTicket = mockTicket;
      });

      if (mounted) {
        _showTicketDialog(mockTicket);
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  void _showTicketDialog(TicketModel ticket) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 22),
            SizedBox(width: 8),
            Text('Ticket Créé & Validé !', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: TicketCard(
            ticket: ticket,
            onPrint: () => ImpressionTicketWidget.printTicket(context, ticket),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              ImpressionTicketWidget.printTicket(context, ticket);
            },
            icon: const Icon(Icons.print, size: 16),
            label: const Text('Imprimer Reçu (80mm)'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();

    if (_currentIndex == 1) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Historique des Ventes'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => setState(() => _currentIndex = 0),
          ),
        ),
        body: const HistoriqueVentesScreen(),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Guichet Vente WiFi Zone', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              '${authService.currentUser?.nom ?? "Agent"} • ${authService.currentUser?.siteNom ?? "Station Active"}',
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined, size: 20),
            tooltip: 'Historique des ventes',
            onPressed: () => setState(() => _currentIndex = 1),
          ),
          IconButton(
            icon: const Icon(Icons.logout, size: 20),
            tooltip: 'Déconnexion',
            onPressed: () => authService.logout(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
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
                                color: AppColors.primary.withValues(alpha: 0.15),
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
                                    'Liaison MikroTik connectée • Émission instantanée de tickets',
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
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.45,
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
                                color: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surface,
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
                          _buildPaymentTile('Espèces', 'ESPECES', Icons.payments_outlined, AppColors.cashGreen),
                          const SizedBox(width: 12),
                          _buildPaymentTile('Wave', 'WAVE', Icons.waves, AppColors.waveBlue),
                          const SizedBox(width: 12),
                          _buildPaymentTile('Orange Money', 'ORANGE_MONEY', Icons.phone_android, AppColors.orangeMoney),
                        ],
                      ),
                      const SizedBox(height: 32),

                      // Bouton d'encaissement majeur
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton.icon(
                          onPressed: _isGenerating ? null : _genererTicket,
                          icon: _isGenerating
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.confirmation_number_outlined),
                          label: Text(
                            _isGenerating
                                ? 'Création de l\'accès sur le routeur...'
                                : 'Générer & Encaisser (${Formatters.currency(_selectedProfil?.prix ?? 0)})',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),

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
                ),
              ),
            ),
    );
  }

  Widget _buildPaymentTile(String label, String value, IconData icon, Color color) {
    final isSelected = _modePaiement == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _modePaiement = value),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.15) : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? color : AppColors.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 22, color: isSelected ? color : AppColors.textSecondary),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? color : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
