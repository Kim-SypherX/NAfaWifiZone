import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../shared/widgets/profil_form_widget.dart';
import 'telechargement_script_screen.dart';

class InscriptionSiteScreen extends StatefulWidget {
  const InscriptionSiteScreen({super.key});

  @override
  State<InscriptionSiteScreen> createState() => _InscriptionSiteScreenState();
}

class _InscriptionSiteScreenState extends State<InscriptionSiteScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _adresseController = TextEditingController();
  bool _isSubmitting = false;

  final List<ProfilFormData> _profils = [
    ProfilFormData(nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100),
    ProfilFormData(nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250),
    ProfilFormData(nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500),
  ];

  @override
  void dispose() {
    _nomController.dispose();
    _adresseController.dispose();
    super.dispose();
  }

  void _addProfil() {
    setState(() {
      _profils.add(
        ProfilFormData(nom: 'Pass 7 Jours', duree: 10080, debit: '5M/5M', prix: 2500),
      );
    });
  }

  Future<void> _submitInscription() async {
    if (!_formKey.currentState!.validate()) return;
    if (_profils.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez ajouter au moins un profil tarifaire.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.post(
        Endpoints.inscriptionSite,
        data: {
          'nom': _nomController.text.trim(),
          'adresse': _adresseController.text.trim(),
          'profils': _profils.map((p) => p.toJson()).toList(),
        },
      );

      if (response.statusCode == 201 && response.data['success'] == true) {
        final siteData = response.data['site'];
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TelechargementScriptScreen(
                siteId: siteData['id'],
                siteNom: siteData['nom'],
              ),
            ),
          );
        }
      }
    } catch (_) {
      // Simulation locale en cas de backend non démarré
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TelechargementScriptScreen(
              siteId: 'site-simule-${DateTime.now().millisecondsSinceEpoch}',
              siteNom: _nomController.text.trim().isNotEmpty ? _nomController.text.trim() : 'Nouveau Site WiFi',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inscription d\'un nouveau site'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informations du Site WiFi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _nomController,
                decoration: const InputDecoration(
                  labelText: 'Nom du site / Localisation',
                  hintText: 'Ex: WiFi Zone Dakar Plateau',
                  prefixIcon: Icon(Icons.store),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Le nom du site est requis';
                  return null;
                },
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _adresseController,
                decoration: const InputDecoration(
                  labelText: 'Adresse physique / Quartier',
                  hintText: 'Ex: Rue 10, Dakar',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 24),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Formules & Tarifs Souhaités',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: _addProfil,
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter un profil'),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _profils.length,
                itemBuilder: (context, index) {
                  final p = _profils[index];
                  return ProfilFormWidget(
                    profil: p,
                    onRemove: () {
                      if (_profils.length > 1) {
                        setState(() => _profils.removeAt(index));
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Il faut au moins un profil actif.')),
                        );
                      }
                    },
                    onChanged: (updated) {
                      setState(() => _profils[index] = updated);
                    },
                  );
                },
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submitInscription,
                  icon: _isSubmitting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.save),
                  label: const Text('Inscrire le site & Générer le script Mikrotik', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
