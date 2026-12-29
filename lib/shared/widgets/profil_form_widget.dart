import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class ProfilFormData {
  String nom;
  int duree;
  String debit;
  double prix;

  ProfilFormData({
    required this.nom,
    required this.duree,
    this.debit = '2M/2M',
    required this.prix,
  });

  Map<String, dynamic> toJson() => {
        'nom': nom,
        'duree': duree,
        'debit': debit,
        'prix': prix,
      };
}

class ProfilFormWidget extends StatelessWidget {
  final int index;
  final ProfilFormData profil;
  final VoidCallback onRemove;
  final ValueChanged<ProfilFormData> onChanged;

  const ProfilFormWidget({
    super.key,
    this.index = 0,
    required this.profil,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 460;

        final nomField = TextFormField(
          initialValue: profil.nom,
          decoration: const InputDecoration(
            labelText: 'Nom du forfait',
            hintText: 'Ex: Pass 1 Heure',
            prefixIcon: Icon(Icons.confirmation_number_outlined, size: 18),
            isDense: true,
          ),
          onChanged: (val) {
            profil.nom = val;
            onChanged(profil);
          },
        );

        final prixField = TextFormField(
          initialValue: profil.prix.toStringAsFixed(0),
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Prix (FCFA)',
            hintText: '100',
            prefixIcon: Icon(Icons.payments_outlined, size: 18),
            isDense: true,
          ),
          onChanged: (val) {
            profil.prix = double.tryParse(val) ?? 0;
            onChanged(profil);
          },
        );

        final dureeField = TextFormField(
          initialValue: profil.duree.toString(),
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Durée (minutes)',
            hintText: '60',
            prefixIcon: Icon(Icons.timer_outlined, size: 18),
            isDense: true,
          ),
          onChanged: (val) {
            profil.duree = int.tryParse(val) ?? 60;
            onChanged(profil);
          },
        );

        final debitField = TextFormField(
          initialValue: profil.debit,
          decoration: const InputDecoration(
            labelText: 'Débit alloué (Up/Down)',
            hintText: '2M/2M',
            prefixIcon: Icon(Icons.speed, size: 18),
            isDense: true,
          ),
          onChanged: (val) {
            profil.debit = val;
            onChanged(profil);
          },
        );

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(16.0),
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
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'FORMULE #${index + 1}',
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            profil.nom.isNotEmpty ? profil.nom : 'Nouvelle Formule',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
                    onPressed: onRemove,
                    tooltip: 'Supprimer ce profil',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (isCompact) ...[
                nomField,
                const SizedBox(height: 10),
                prixField,
                const SizedBox(height: 10),
                dureeField,
                const SizedBox(height: 10),
                debitField,
              ] else ...[
                Row(
                  children: [
                    Expanded(flex: 3, child: nomField),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: prixField),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: dureeField),
                    const SizedBox(width: 12),
                    Expanded(child: debitField),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
