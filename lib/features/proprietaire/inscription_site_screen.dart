import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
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
  final _customLanIpController = TextEditingController(text: '192.168.25.1');
  bool _useCustomLanIp = false;
  bool _isSubmitting = false;

  final List<ProfilFormData> _profils = [
    ProfilFormData(nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100),
    ProfilFormData(nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250),
    ProfilFormData(nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500),
    ProfilFormData(nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000),
  ];

  @override
  void dispose() {
    _nomController.dispose();
    _adresseController.dispose();
    _customLanIpController.dispose();
    super.dispose();
  }

  void _addProfil() {
    setState(() {
      _profils.add(
        ProfilFormData(nom: 'Pass 7 Jours', duree: 10080, debit: '10M/10M', prix: 2500),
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
    final customLanIpValue = _useCustomLanIp ? _customLanIpController.text.trim() : null;

    try {
      final response = await auth.apiClient.post(
        Endpoints.inscriptionSite,
        data: {
          'nom': _nomController.text.trim(),
          'adresse': _adresseController.text.trim(),
          if (customLanIpValue != null && customLanIpValue.isNotEmpty) 'customLanIp': customLanIpValue,
          'profils': _profils.map((p) => p.toJson()).toList(),
        },
      );

      if (response.statusCode == 201 && response.data['success'] == true) {
        final siteData = response.data['site'];
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => TelechargementScriptScreen(
                siteId: siteData['id'],
                siteNom: siteData['nom'],
                adresse: _adresseController.text.trim(),
                subnetOctet: siteData['subnetOctet'],
                customLanIp: customLanIpValue,
                profils: List.from(_profils),
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => TelechargementScriptScreen(
              siteId: 'site-simule-${DateTime.now().millisecondsSinceEpoch}',
              siteNom: _nomController.text.trim().isNotEmpty ? _nomController.text.trim() : 'Nouveau Site WiFi',
              adresse: _adresseController.text.trim(),
              subnetOctet: 10,
              customLanIp: customLanIpValue,
              profils: List.from(_profils),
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
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Enregistrer un Nouveau Point d\'Accès'),
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width < 500 ? 16.0 : 24.0,
              vertical: 20.0,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Hero Header Banner
                  Container(
                    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 14 : 22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.primary.withValues(alpha: 0.15),
                          AppColors.surfaceElevated,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(Icons.router, color: AppColors.primary, size: 28),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Provisionnement de Borne MikroTik v7',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.textPrimary),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Remplissez les informations pour allouer votre tunnel WireGuard et générer votre script .rsc automatique.',
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Section 1 : Informations du site
                  Container(
                    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 14 : 20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.business, size: 18, color: AppColors.primary),
                            SizedBox(width: 8),
                            Text(
                              'INFORMATIONS GÉNÉRALES',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _nomController,
                          decoration: const InputDecoration(
                            labelText: 'Nom de la station / Emplacement *',
                            hintText: 'Ex: WiFi Zone Dakar Plateau',
                            prefixIcon: Icon(Icons.storefront, size: 18),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) return 'Le nom du site est requis';
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _adresseController,
                          decoration: const InputDecoration(
                            labelText: 'Adresse physique ou Quartier',
                            hintText: 'Ex: Avenue Pompidou, Dakar',
                            prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 2 : Configuration Réseau LAN (Option 1 Automatique vs Option 3 Personnalisée)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.router_outlined, size: 18, color: AppColors.primary),
                            SizedBox(width: 8),
                            Text(
                              'PLAN D\'ADRESSAGE RÉSEAU (HOTSPOT)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Choisissez comment distribuer les adresses IP aux utilisateurs WiFi connectés à votre borne.',
                          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 16),

                        // Option 1 : Automatique
                        InkWell(
                          onTap: () => setState(() => _useCustomLanIp = false),
                          borderRadius: BorderRadius.circular(14),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: !_useCustomLanIp
                                  ? AppColors.primary.withValues(alpha: 0.08)
                                  : AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: !_useCustomLanIp ? AppColors.primary : AppColors.border,
                                width: !_useCustomLanIp ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Radio<bool>(
                                  value: false,
                                  groupValue: _useCustomLanIp,
                                  activeColor: AppColors.primary,
                                  onChanged: (val) => setState(() => _useCustomLanIp = false),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          const Text(
                                            'Option 1 — Attribution Automatique',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.primarySoft,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'Recommandé',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'Sous-réseau isolé et alloué automatiquement (10.x.1.1/24). Idéal pour éviter tout conflit d\'IP entre vos différents sites via WireGuard.',
                                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Option 3 : Personnalisée
                        InkWell(
                          onTap: () => setState(() => _useCustomLanIp = true),
                          borderRadius: BorderRadius.circular(14),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _useCustomLanIp
                                  ? AppColors.secondary.withValues(alpha: 0.08)
                                  : AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _useCustomLanIp ? AppColors.secondary : AppColors.border,
                                width: _useCustomLanIp ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Radio<bool>(
                                  value: true,
                                  groupValue: _useCustomLanIp,
                                  activeColor: AppColors.secondary,
                                  onChanged: (val) => setState(() => _useCustomLanIp = true),
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Option 2 — Adresse IP Personnalisée',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Entrez manuellement l\'adresse passerelle souhaitée (ex: 192.168.25.1, 10.0.0.1, 192.168.88.1).',
                                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Saisie de l'adresse personnalisée
                        if (_useCustomLanIp) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TextFormField(
                                  controller: _customLanIpController,
                                  decoration: InputDecoration(
                                    labelText: 'Adresse IP Passerelle du routeur (Gateway) *',
                                    hintText: 'Ex: 192.168.25.1 ou 10.0.0.1',
                                    prefixIcon: const Icon(Icons.settings_ethernet, size: 18),
                                    suffixIcon: IconButton(
                                      icon: const Icon(Icons.clear, size: 16),
                                      onPressed: () => _customLanIpController.clear(),
                                    ),
                                  ),
                                  onChanged: (_) => setState(() {}),
                                  validator: (val) {
                                    if (!_useCustomLanIp) return null;
                                    final text = val?.trim() ?? '';
                                    if (text.isEmpty) return 'Veuillez saisir une adresse IP';
                                    final parts = text.split('.');
                                    if (parts.length != 4 ||
                                        !parts.every((p) {
                                          final n = int.tryParse(p);
                                          return n != null && n >= 0 && n <= 255;
                                        })) {
                                      return 'Format IPv4 invalide (ex: 192.168.25.1)';
                                    }
                                    final last = int.tryParse(parts[3]) ?? 0;
                                    if (last == 0 || last == 255) {
                                      return 'Le dernier octet doit être entre 1 et 254';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Suggestions rapides :',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    '192.168.25.1',
                                    '10.0.0.1',
                                    '192.168.88.1',
                                    '192.168.1.1',
                                  ].map((ip) {
                                    final isSelected = _customLanIpController.text.trim() == ip;
                                    return ActionChip(
                                      label: Text(ip),
                                      avatar: isSelected ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
                                      backgroundColor: isSelected
                                          ? AppColors.secondary
                                          : AppColors.surface,
                                      labelStyle: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected ? Colors.white : AppColors.textSecondary,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _customLanIpController.text = ip;
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 10),
                                Builder(
                                  builder: (context) {
                                    final text = _customLanIpController.text.trim();
                                    final parts = text.split('.');
                                    if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null)) {
                                      final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
                                      final gw = int.tryParse(parts[3]) ?? 1;
                                      final startHost = gw < 10 ? 10 : (gw + 5 < 250 ? gw + 5 : 2);
                                      return Text(
                                        'Configuration calculée : Réseau $prefix.0/24 | Passerelle $text | Pool DHCP $prefix.$startHost à $prefix.254',
                                        style: const TextStyle(fontSize: 11.5, color: AppColors.success, fontWeight: FontWeight.w600),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 3 : Formules & Tarifs
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.confirmation_number_outlined, size: 18, color: AppColors.secondary),
                          SizedBox(width: 8),
                          Text(
                            'FORMULES & FORFAITS CLIENTS',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        onPressed: _addProfil,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Ajouter une formule'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.surfaceElevated,
                          foregroundColor: AppColors.secondary,
                          side: BorderSide(color: AppColors.secondary.withValues(alpha: 0.4)),
                          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _profils.length,
                    itemBuilder: (context, index) {
                      final p = _profils[index];
                      return ProfilFormWidget(
                        index: index,
                        profil: p,
                        onRemove: () {
                          if (_profils.length > 1) {
                            setState(() => _profils.removeAt(index));
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Il faut au moins une formule active.')),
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

                  // Bouton de validation
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _isSubmitting ? null : _submitInscription,
                      icon: _isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        _isSubmitting ? 'Génération du tunnel WireGuard...' : 'Inscrire le Site & Générer le Script .rsc',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
