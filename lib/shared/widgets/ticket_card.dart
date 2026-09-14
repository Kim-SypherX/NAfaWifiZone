import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../utils/formatters.dart';

class TicketCard extends StatelessWidget {
  final TicketModel ticket;
  final VoidCallback? onPrint;

  const TicketCard({
    super.key,
    required this.ticket,
    this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.borderLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header : Nom du site & statut
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.wifi, size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Text(
                      ticket.siteNom ?? 'WiFi Zone',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                _buildStatusBadge(ticket.statut),
              ],
            ),
            const SizedBox(height: 12),

            // Code Ticket centralisé
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CODE DE CONNEXION',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: AppColors.textMutedLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ticket.code,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, color: AppColors.primary),
                    tooltip: 'Copier le code',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: ticket.code));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Code copié dans le presse-papier !'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Profil & Durée & Prix
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (ticket.profil != null) ...[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ticket.profil!.nom,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                      Text(
                        'Débit: ${ticket.profil!.debit} • ${ticket.profil!.formattedDuree}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMutedLight),
                      ),
                    ],
                  ),
                  Text(
                    Formatters.currency(ticket.profil!.prix),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ],
            ),

            const Divider(height: 24),

            // Footer : date & bouton impression
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Émis le ${Formatters.date(ticket.createdAt)}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMutedLight),
                ),
                if (onPrint != null)
                  ElevatedButton.icon(
                    onPressed: onPrint,
                    icon: const Icon(Icons.print, size: 16),
                    label: const Text('Imprimer'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(TicketStatus statut) {
    Color color;
    String text;

    switch (statut) {
      case TicketStatus.disponible:
        color = AppColors.success;
        text = 'Disponible';
        break;
      case TicketStatus.actif:
        color = AppColors.info;
        text = 'Actif';
        break;
      case TicketStatus.expire:
        color = AppColors.danger;
        text = 'Expiré';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
