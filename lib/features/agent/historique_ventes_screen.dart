import '../../core/api/api_client.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/ticket_model.dart';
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
          _tickets = list.map((item) => TicketModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _tickets = []);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppColors.danger, content: Text(ApiClient.messageErreur(e))),
        );
      }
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
            color: AppColors.primarySoft,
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
                                    color: AppColors.primarySoft,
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
                                      icon: Icon(
                                        ticket.isCommissionVente ? Icons.print_disabled : Icons.print,
                                        size: 20,
                                        color: ticket.isCommissionVente ? AppColors.error : null,
                                      ),
                                      tooltip: ticket.isCommissionVente ? 'Impression refusée (Commission vente)' : 'Réimprimer',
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
