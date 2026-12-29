import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

class ProfilCard extends StatelessWidget {
  final String id;
  final String nom;
  final int dureeMinutes;
  final String debit;
  final double prix;
  final int stockDisponible;
  final bool isSelected;
  final VoidCallback? onSelect;

  const ProfilCard({
    super.key,
    required this.id,
    required this.nom,
    required this.dureeMinutes,
    required this.debit,
    required this.prix,
    required this.stockDisponible,
    this.isSelected = false,
    this.onSelect,
  });

  String _formatDuree(int minutes) {
    if (minutes < 60) return '$minutes min';
    if (minutes < 1440) return '${minutes ~/ 60}h';
    if (minutes < 43200) return '${minutes ~/ 1440}j';
    return '${minutes ~/ 43200} mois';
  }

  IconData _getProfilIcon() {
    if (dureeMinutes <= 180) return Icons.bolt_rounded;
    if (dureeMinutes <= 1440) return Icons.wb_sunny_rounded;
    if (dureeMinutes <= 10080) return Icons.calendar_view_week_rounded;
    return Icons.all_inclusive_rounded;
  }

  Color _getAccentColor() {
    if (dureeMinutes <= 60) return AppColors.primary;
    if (dureeMinutes <= 180) return AppColors.secondary;
    if (dureeMinutes <= 1440) return AppColors.warning;
    if (dureeMinutes <= 10080) return AppColors.secondary;
    return AppColors.warning;
  }

  @override
  Widget build(BuildContext context) {
    final bool isEpuise = stockDisponible <= 0;
    final accentColor = _getAccentColor();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isSelected
            ? accentColor.withValues(alpha: 0.08)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? accentColor
              : isEpuise
                  ? AppColors.border.withValues(alpha: 0.5)
                  : AppColors.border,
          width: isSelected ? 2 : 1,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.20),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                )
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isEpuise ? null : onSelect,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Icône dynamique du forfait
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: isEpuise
                        ? AppColors.surfaceElevated
                        : accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isEpuise
                          ? AppColors.border
                          : accentColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Icon(
                    _getProfilIcon(),
                    color: isEpuise ? AppColors.textMuted : accentColor,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 16),

                // Informations du forfait
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              nom,
                              style: TextStyle(
                                color: isEpuise ? AppColors.textMuted : AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Badge Durée
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _formatDuree(dureeMinutes),
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.speed_rounded, size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Text(
                            debit,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Indicateur de stock
                          if (isEpuise)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Rupture de stock',
                                style: TextStyle(
                                  color: AppColors.error,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          else if (stockDisponible <= 10)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Plus que $stockDisponible dispo',
                                style: const TextStyle(
                                  color: AppColors.warning,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          else
                            Text(
                              '$stockDisponible disponibles',
                              style: TextStyle(
                                color: AppColors.success.withValues(alpha: 0.8),
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Prix & Bouton sélection
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${prix.toInt()} F',
                      style: TextStyle(
                        color: isEpuise ? AppColors.textMuted : AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? accentColor
                            : isEpuise
                                ? Colors.transparent
                                : AppColors.surfaceElevated,
                        border: Border.all(
                          color: isSelected
                              ? accentColor
                              : isEpuise
                                  ? AppColors.border.withValues(alpha: 0.5)
                                  : AppColors.border,
                        ),
                      ),
                      child: Icon(
                        isSelected
                            ? Icons.check_rounded
                            : isEpuise
                                ? Icons.block_rounded
                                : Icons.arrow_forward_ios_rounded,
                        color: isSelected
                            ? Colors.white
                            : isEpuise
                                ? AppColors.textMuted
                                : AppColors.textSecondary,
                        size: isSelected ? 18 : 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
