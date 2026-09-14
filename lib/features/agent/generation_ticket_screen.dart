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

    // Profils par défaut si siteId absent ou offline
    if (_profils.isEmpty) {
      setState(() {
        _profils = [
          ProfilModel(id: 'p-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100, siteId: 'site-demo'),
          ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250, siteId: 'site-demo'),
          ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500, siteId: 'site-demo'),
          ProfilModel(id: 'p-4', nom: 'Pass 7 Jours', duree: 10080, debit: '5M/5M', prix: 2500, siteId: 'site-demo'),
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
      // Simulation locale en cas d'indisponibilité du serveur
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
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success),
            SizedBox(width: 8),
            Text('Ticket Généré !', style: TextStyle(fontSize: 18)),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TicketCard(
                ticket: ticket,
                onPrint: () => ImpressionTicketWidget.printTicket(context, ticket),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              ImpressionTicketWidget.printTicket(context, ticket);
            },
            icon: const Icon(Icons.print),
            label: const Text('Imprimer'),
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
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Guichet Agent', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              authService.currentUser?.siteNom ?? 'WiFi Zone',
              style: const TextStyle(fontSize: 12, color: AppColors.textMutedLight),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Historique des ventes',
            onPressed: () => setState(() => _currentIndex = 1),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: () => authService.logout(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Carte information agent
                  Card(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            child: Icon(Icons.person),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  authService.currentUser?.nom ?? 'Agent',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                Text(
                                  'Guichet rattaché : ${authService.currentUser?.siteNom ?? "Site principal"}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMutedLight),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  const Text(
                    '1. Sélectionnez la formule WiFi',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  // Grille des profils de pass
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.35,
                    ),
                    itemCount: _profils.length,
                    itemBuilder: (context, index) {
                      final p = _profils[index];
                      final isSelected = _selectedProfil?.id == p.id;

                      return InkWell(
                        onTap: () => setState(() => _selectedProfil = p),
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected ? AppColors.primary.withValues(alpha: 0.12) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? AppColors.primary : AppColors.borderLight,
                              width: isSelected ? 2 : 1,
                            ),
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
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  if (isSelected)
                                    const Icon(Icons.check_circle, color: AppColors.primary, size: 18),
                                ],
                              ),
                              Text('Débit : ${p.debit}', style: const TextStyle(fontSize: 11, color: AppColors.textMutedLight)),
                              Text(
                                Formatters.currency(p.prix),
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.success),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),

                  const Text(
                    '2. Mode de Paiement',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  Row(
                    children: [
                      _buildPaymentChip('Espèces', 'ESPECES', Icons.money),
                      const SizedBox(width: 8),
                      _buildPaymentChip('Wave', 'WAVE', Icons.waves),
                      const SizedBox(width: 8),
                      _buildPaymentChip('Orange Money', 'ORANGE_MONEY', Icons.phone_android),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Bouton d'action Génération
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: _isGenerating ? null : _genererTicket,
                      icon: _isGenerating
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.confirmation_number),
                      label: Text(
                        _isGenerating ? 'Création sur le Mikrotik...' : 'Générer & Encaisser (${Formatters.currency(_selectedProfil?.prix ?? 0)})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                    ),
                  ),

                  if (_lastGeneratedTicket != null) ...[
                    const SizedBox(height: 28),
                    const Text('Dernier ticket émis :', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    TicketCard(
                      ticket: _lastGeneratedTicket!,
                      onPrint: () => ImpressionTicketWidget.printTicket(context, _lastGeneratedTicket!),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildPaymentChip(String label, String value, IconData icon) {
    final isSelected = _modePaiement == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _modePaiement = value),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primaryDark : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.primaryDark : AppColors.borderLight,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: isSelected ? Colors.white : AppColors.textLight),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? Colors.white : AppColors.textLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
