import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../utils/formatters.dart';

class TicketCard extends StatelessWidget {
  final TicketModel ticket;
  final VoidCallback? onPrint;
  final bool compact;

  const TicketCard({
    super.key,
    required this.ticket,
    this.onPrint,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(vertical: compact ? 0 : 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Partie haute du coupon
          Padding(
            padding: EdgeInsets.all(compact ? 12.0 : 18.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.wifi, size: 16, color: AppColors.primary),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              ticket.siteNom ?? 'Station WiFi Zone',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildStatusBadge(ticket.statut),
                  ],
                ),
                SizedBox(height: compact ? 10 : 16),

                // Cadre du code de connexion
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 8 : 14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CODE DE CONNEXION HOTSPOT',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ticket.code,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: compact ? 22 : 26,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy, color: AppColors.secondary, size: 20),
                        tooltip: 'Copier le code',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: ticket.code));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: AppColors.surfaceElevated,
                              content: Text('Code copié dans le presse-papier !'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                SizedBox(height: compact ? 8 : 14),

                // Formule & Prix
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (ticket.profil != null) ...[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ticket.profil!.nom,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary),
                            ),
                            Text(
                              'Débit garanti : ${ticket.profil!.debit} • ${ticket.profil!.formattedDuree}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          Formatters.currency(ticket.profil!.prix),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: AppColors.success,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Ligne pointillée stylisée (effet perforation de ticket)
          Row(
            children: [
              Container(
                width: 12,
                height: compact ? 16 : 24,
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.only(
                    topRight: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                  ),
                ),
              ),
              const Expanded(
                child: SizedBox(
                  height: 2,
                  child: CustomPaint(
                    painter: DashedLinePainter(color: AppColors.border),
                  ),
                ),
              ),
              Container(
                width: 12,
                height: compact ? 16 : 24,
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                  ),
                ),
              ),
            ],
          ),

          // Partie basse du coupon (métadonnées d'encaissement)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 14.0 : 18.0, vertical: compact ? 8.0 : 12.0),
            child: Row(
              children: [
                if (ticket.modePaiement == 'WAVE')
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: Colors.white),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset('assets/images/wave.png', fit: BoxFit.contain),
                  )
                else if (ticket.modePaiement == 'ORANGE_MONEY')
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: Colors.white),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset('assets/images/orange_money.jpg', fit: BoxFit.contain),
                  )
                else if (ticket.modePaiement == 'MOOV_MONEY')
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: Colors.white),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset('assets/images/moov_money.jpg', fit: BoxFit.contain),
                  )
                else if (ticket.modePaiement == 'SIRAPAY')
                  const Icon(
                    Icons.verified_user_rounded,
                    size: 15,
                    color: AppColors.primary,
                  )
                else
                  const Icon(
                    Icons.payments_outlined,
                    size: 15,
                    color: AppColors.textMuted,
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${ticket.modePaiement} • ${Formatters.date(ticket.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          ),

          // Bouton d'action d'impression dédié pleine largeur
          if (onPrint != null) ...[
            const Divider(height: 1, thickness: 1, color: AppColors.border),
            if (ticket.isCommissionVente)
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: compact ? 10 : 13),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.05),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(17),
                    bottomRight: Radius.circular(17),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.print_disabled_rounded, size: compact ? 16 : 18, color: AppColors.textMuted),
                    const SizedBox(width: 8),
                    Text(
                      'Impression refusée (Commission vente)',
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              )
            else
              InkWell(
                onTap: onPrint,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(17),
                  bottomRight: Radius.circular(17),
                ),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(vertical: compact ? 10 : 13),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(17),
                      bottomRight: Radius.circular(17),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.print_outlined, size: compact ? 16 : 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Imprimer le Ticket (80mm)',
                        style: TextStyle(
                          fontSize: compact ? 12 : 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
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
      case TicketStatus.reserve:
        color = AppColors.textMuted;
        text = 'Réservé';
        break;
      case TicketStatus.vendu:
        color = AppColors.warning;
        text = 'Vendu';
        break;
      case TicketStatus.actif:
        color = AppColors.secondary;
        text = 'En ligne';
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
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class DashedLinePainter extends CustomPainter {
  final Color color;
  const DashedLinePainter({this.color = AppColors.border});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    const dashWidth = 5.0;
    const dashSpace = 4.0;
    double startX = 0;
    final y = size.height / 2;

    while (startX < size.width) {
      canvas.drawLine(Offset(startX, y), Offset(startX + dashWidth, y), paint);
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
