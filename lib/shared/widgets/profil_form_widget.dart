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
  final ProfilFormData profil;
  final VoidCallback onRemove;
  final ValueChanged<ProfilFormData> onChanged;

  const ProfilFormWidget({
    super.key,
    required this.profil,
    required this.onRemove,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    initialValue: profil.nom,
                    decoration: const InputDecoration(
                      labelText: 'Nom du profil',
                      hintText: 'Ex: Pass 1 Heure',
                      isDense: true,
                    ),
                    onChanged: (val) {
                      profil.nom = val;
                      onChanged(profil);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: profil.prix.toStringAsFixed(0),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Prix (FCFA)',
                      hintText: '100',
                      isDense: true,
                    ),
                    onChanged: (val) {
                      profil.prix = double.tryParse(val) ?? 0;
                      onChanged(profil);
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  onPressed: onRemove,
                  tooltip: 'Supprimer ce profil',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: profil.duree.toString(),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Durée (minutes)',
                      hintText: '60',
                      isDense: true,
                    ),
                    onChanged: (val) {
                      profil.duree = int.tryParse(val) ?? 60;
                      onChanged(profil);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    initialValue: profil.debit,
                    decoration: const InputDecoration(
                      labelText: 'Débit (Up/Down)',
                      hintText: '2M/2M',
                      isDense: true,
                    ),
                    onChanged: (val) {
                      profil.debit = val;
                      onChanged(profil);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
