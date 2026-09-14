import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/ticket_model.dart';
import '../../core/models/profil_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import 'impression_ticket_widget.dart';

class HistoriqueVentesScreen extends StatefulWidget {
  const HistoriqueVentesScreen({super.key});

  @override
  State<HistoriqueVentesScreen> createState() => _HistoriqueVentesScreenState();
}

class _HistoriqueVentesScreenState extends State<HistoriqueVentesScreen> {
  bool _isLoading = false;
  List<TicketModel> _tickets = [];

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(
        Endpoints.tickets,
        queryParameters: {'limit': 50},
      );

      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['tickets'] ?? [];
        setState(() {
          _tickets = list.map((item) => TicketModel.fromJson(item)).toList();
        });
      }
    } catch (_) {
      // Données de simulation si backend indisponible
      setState(() {
        _tickets = [
          TicketModel(
            id: 't-1',
            code: '7K39B2',
            profilId: 'p-1',
            profil: ProfilModel(id: 'p-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100, siteId: 's-1'),
            siteId: 's-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.actif,
            modePaiement: 'ESPECES',
            createdAt: DateTime.now().subtract(const Duration(minutes: 12)),
          ),
          TicketModel(
            id: 't-2',
            code: '9M44X8',
            profilId: 'p-3',
            profil: ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500, siteId: 's-1'),
            siteId: 's-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.disponible,
            modePaiement: 'WAVE',
            createdAt: DateTime.now().subtract(const Duration(minutes: 35)),
          ),
          TicketModel(
            id: 't-3',
            code: '2L81C5',
            profilId: 'p-2',
            profil: ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250, siteId: 's-1'),
            siteId: 's-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.expire,
            modePaiement: 'ORANGE_MONEY',
            createdAt: DateTime.now().subtract(const Duration(hours: 4)),
          ),
          TicketModel(
            id: 't-4',
            code: '8X91P0',
            profilId: 'p-5',
            profil: ProfilModel(id: 'p-5', nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000, siteId: 's-1'),
            siteId: 's-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.actif,
            modePaiement: 'WAVE',
            createdAt: DateTime.now().subtract(const Duration(days: 2)),
          ),
        ];
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalEncaisse = _tickets.fold<double>(
      0,
      (sum, t) => sum + (t.profil?.prix ?? 0),
    );

    return Scaffold(
      body: Column(
        children: [
          // Bandeau récapitulatif
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AppColors.primary.withValues(alpha: 0.08),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_tickets.length} tickets émis',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Total : ${Formatters.currency(totalEncaisse)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 15),
                ),
              ],
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _tickets.isEmpty
                    ? const Center(child: Text('Aucune vente enregistrée.'))
                    : RefreshIndicator(
                        onRefresh: _fetchHistory,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _tickets.length,
                          itemBuilder: (context, index) {
                            final ticket = _tickets[index];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.wifi, color: AppColors.primary, size: 20),
                                ),
                                title: Row(
                                  children: [
                                    Text(
                                      ticket.code,
                                      style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '(${ticket.modePaiement})',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textMutedLight),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  '${ticket.profil?.nom ?? "Formule"} • ${Formatters.date(ticket.createdAt)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      Formatters.currency(ticket.profil?.prix ?? 0),
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      icon: const Icon(Icons.print, size: 20),
                                      tooltip: 'Réimprimer',
                                      onPressed: () => ImpressionTicketWidget.printTicket(context, ticket),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
