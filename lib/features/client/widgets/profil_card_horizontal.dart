import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

class ProfilCardHorizontal extends StatelessWidget {
  final String id;
  final String nom;
  final int dureeMinutes;
  final String debit;
  final double prix;
  final int stockDisponible;
  final bool isSelected;
  final VoidCallback? onSelect;
  final double? width;
  final EdgeInsetsGeometry? margin;

  const ProfilCardHorizontal({
    super.key,
    required this.id,
    required this.nom,
    required this.dureeMinutes,
    required this.debit,
    required this.prix,
    required this.stockDisponible,
    this.isSelected = false,
    this.onSelect,
    this.width,
    this.margin,
  });

  String _formatDuree(int minutes) {
    if (minutes < 60) return '$minutes min';
    if (minutes < 1440) return '${minutes ~/ 60}h';
    if (minutes < 43200) return '${minutes ~/ 1440}j';
    return '${minutes ~/ 43200} mois';
  }

  IconData _getProfilIcon() {
    if (dureeMinutes <= 60) return Icons.bolt_rounded;
    if (dureeMinutes <= 360) return Icons.timer_rounded;
    if (dureeMinutes <= 1440) return Icons.wb_sunny_rounded;
    if (dureeMinutes <= 10080) return Icons.calendar_view_week_rounded;
    return Icons.all_inclusive_rounded;
  }

  Color _getAccentColor() {
    if (dureeMinutes <= 60) return AppColors.primary;
    if (dureeMinutes <= 180) return const Color(0xFF0284C7);
    if (dureeMinutes <= 720) return const Color(0xFF0D9488);
    if (dureeMinutes <= 1440) return AppColors.warning;
    if (dureeMinutes <= 10080) return AppColors.secondary;
    return AppColors.warning;
  }

  @override
  Widget build(BuildContext context) {
    final bool isEpuise = stockDisponible <= 0;
    final accentColor = _getAccentColor();

    return Container(
      width: width,
      margin: margin,
      decoration: BoxDecoration(
        color: isSelected
            ? accentColor.withValues(alpha: 0.09)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelected
              ? accentColor
              : isEpuise
                  ? AppColors.border.withValues(alpha: 0.5)
                  : AppColors.border,
          width: isSelected ? 2.5 : 1,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: isEpuise ? null : onSelect,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // 1. Haut : Badge durée + Débit
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: accentColor.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        _formatDuree(dureeMinutes),
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.speed_rounded, size: 12, color: AppColors.textMuted),
                          const SizedBox(width: 3),
                          Text(
                            debit,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // 2. Centre : Icône stylisée + Nom du pass
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: isEpuise
                            ? AppColors.surfaceElevated
                            : accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isEpuise
                              ? AppColors.border
                              : accentColor.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Icon(
                        _getProfilIcon(),
                        color: isEpuise ? AppColors.textMuted : accentColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nom,
                            style: TextStyle(
                              color: isEpuise ? AppColors.textMuted : AppColors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          if (isEpuise)
                            const Text(
                              'Épuisé',
                              style: TextStyle(
                                color: AppColors.error,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else if (stockDisponible <= 10)
                            Text(
                              '$stockDisponible restant${stockDisponible > 1 ? 's' : ''}',
                              style: const TextStyle(
                                color: AppColors.warning,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else
                            Text(
                              '$stockDisponible dispo',
                              style: TextStyle(
                                color: AppColors.success.withValues(alpha: 0.85),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // 3. Bas : Prix + Coche de sélection
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tarif',
                          style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                        ),
                        Text(
                          '${prix.toInt()} F',
                          style: TextStyle(
                            color: isEpuise ? AppColors.textMuted : AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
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
                                  ? AppColors.border.withValues(alpha: 0.4)
                                  : AppColors.border,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Icon(
                        isSelected
                            ? Icons.check_rounded
                            : isEpuise
                                ? Icons.block_rounded
                                : Icons.arrow_forward_rounded,
                        color: isSelected
                            ? Colors.white
                            : isEpuise
                                ? AppColors.textMuted
                                : AppColors.textSecondary,
                        size: isSelected ? 16 : 13,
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
