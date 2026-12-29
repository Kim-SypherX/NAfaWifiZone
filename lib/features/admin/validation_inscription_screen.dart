import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/api_client.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/nafa_ui.dart';

class ValidationInscriptionScreen extends StatefulWidget {
  const ValidationInscriptionScreen({super.key});

  @override
  State<ValidationInscriptionScreen> createState() => _ValidationInscriptionScreenState();
}

class _ValidationInscriptionScreenState extends State<ValidationInscriptionScreen> {
  bool _isLoading = false;
  List<SiteModel> _pendingSites = [];
  String? _activatingId;

  @override
  void initState() {
    super.initState();
    _fetchPendingSites();
  }

  Future<void> _fetchPendingSites() async {
    setState(() => _isLoading = true);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.get(Endpoints.sites);
      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['sites'] ?? [];
        final all = list.map((item) => SiteModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
        if (!mounted) return;
        setState(() {
          _pendingSites = all.where((s) => s.statut == SiteStatus.enAttente).toList();
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _pendingSites = []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(ApiClient.messageErreur(e))),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _activateSite(SiteModel site) async {
    setState(() => _activatingId = site.id);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.patch(
        Endpoints.updateSiteStatus(site.id),
        data: {'statut': 'ACTIF'},
      );

      if (mounted && response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.success,
            content: Text('Le site ${site.nom} a été validé et activé !'),
          ),
        );
        _fetchPendingSites();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text('Validation de ${site.nom} impossible : ${ApiClient.messageErreur(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _activatingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return RefreshIndicator(
      onRefresh: _fetchPendingSites,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isLoading)
                  const NafaCard(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (_pendingSites.isEmpty)
                  NafaCard(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: NafaEmptyState(
                        icon: Icons.verified_rounded,
                        titre: 'Tout est à jour !',
                        message: 'Aucune inscription de station n\'est en attente de validation pour le moment.',
                        actionLabel: 'Actualiser',
                        onAction: _fetchPendingSites,
                      ),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      NafaPill.warning('${_pendingSites.length} à valider', icon: Icons.hourglass_top_rounded),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _fetchPendingSites,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Actualiser'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  NafaCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: List.generate(_pendingSites.length, (i) {
                        final site = _pendingSites[i];
                        final busy = _activatingId == site.id;
                        return Column(
                          children: [
                            if (i > 0) const Divider(height: 1, indent: 20, endIndent: 20),
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: AppColors.warningSoft,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.warning.withValues(alpha: 0.25)),
                                    ),
                                    child: const Icon(Icons.pending_actions_rounded, color: AppColors.warning, size: 22),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                site.nom,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.primaryDark),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            const NafaPill.warning('À valider'),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 14,
                                          runSpacing: 4,
                                          children: [
                                            Text('Propriétaire : ${site.proprietaireNom ?? "Inconnu"}',
                                                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                            if (site.adresse != null)
                                              Text(site.adresse!, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                                            Text(
                                              'Sous-réseau : ${site.tunnelIp ?? "10.99.x.2/30"}',
                                              style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppColors.primaryGlow, fontWeight: FontWeight.w600),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  ElevatedButton.icon(
                                    onPressed: busy ? null : () => _activateSite(site),
                                    icon: busy
                                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : const Icon(Icons.check_rounded, size: 18),
                                    label: const Text('Valider & Activer'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.success,
                                      minimumSize: const Size(0, 42),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
