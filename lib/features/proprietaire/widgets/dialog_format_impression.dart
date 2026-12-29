import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/ticket_model.dart';
import '../../../core/theme/app_theme.dart';
import '../../agent/impression_ticket_widget.dart';

class DialogFormatImpression extends StatefulWidget {
  final List<TicketModel> tickets;
  final String siteNom;
  final void Function(List<TicketModel> printedTickets)? onTicketsPrinted;

  const DialogFormatImpression({
    super.key,
    required this.tickets,
    required this.siteNom,
    this.onTicketsPrinted,
  });

  static Future<void> show(
    BuildContext context, {
    required List<TicketModel> tickets,
    required String siteNom,
    void Function(List<TicketModel> printedTickets)? onTicketsPrinted,
  }) {
    if (tickets.isEmpty) return Future.value();

    final printable = tickets.where((t) => t.canBePrinted).toList();
    if (printable.isEmpty) {
      return showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.block_rounded, color: AppColors.error, size: 26),
              SizedBox(width: 10),
              Expanded(
                child: Text('Impression non autorisée', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: AppColors.error, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Modèle Commission sur Vente',
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.error, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'L\'impression de tickets physiques est strictement refusée pour les tickets configurés sous le modèle "Commission sur vente".\n\n'
                'Raison : Les tickets doivent impérativement être vendus en ligne (portail captif / Mobile Money) afin que la plateforme puisse prélever sa commission sur vente.',
                style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('J\'ai compris'),
            ),
          ],
        ),
      );
    }

    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => DialogFormatImpression(
        tickets: printable,
        siteNom: siteNom,
        onTicketsPrinted: onTicketsPrinted,
      ),
    );
  }

  @override
  State<DialogFormatImpression> createState() => _DialogFormatImpressionState();
}

class _DialogFormatImpressionState extends State<DialogFormatImpression> {
  FormatPlanche _selectedFormat = FormatPlanche.a4Economique24;
  List<TicketModel> get _sanitizedTickets => widget.tickets.where((t) => t.canBePrinted).toList();
  late int _quantiteAImprimer;
  late TextEditingController _quantiteController;

  @override
  void initState() {
    super.initState();
    _quantiteAImprimer = _sanitizedTickets.length;
    _quantiteController = TextEditingController(text: '$_quantiteAImprimer');
  }

  @override
  void dispose() {
    _quantiteController.dispose();
    super.dispose();
  }

  List<TicketModel> get _ticketsToPrint {
    final count = _quantiteAImprimer.clamp(1, _sanitizedTickets.isNotEmpty ? _sanitizedTickets.length : 1);
    return _sanitizedTickets.take(count).toList();
  }

  int _calculatePages(FormatPlanche format) {
    final count = _ticketsToPrint.length;
    switch (format) {
      case FormatPlanche.a4Economique24:
        return (count / 24).ceil();
      case FormatPlanche.a4Standard12:
        return (count / 12).ceil();
      case FormatPlanche.a4Grand8:
        return (count / 8).ceil();
      case FormatPlanche.rouleau80mm:
      case FormatPlanche.rouleau58mm:
        return count; // 1 ticket par coupon déroulant
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 860;
    final pageCount = _calculatePages(_selectedFormat);

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: EdgeInsets.symmetric(horizontal: isWide ? 20 : 10, vertical: isWide ? 24 : 14),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isWide ? 960 : 540,
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // En-tête du dialogue
            _buildDialogHeader(isWide),

            const Divider(height: 1, color: AppColors.border),

            // Corps du dialogue : Deux colonnes sur grand écran
            Flexible(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Colonne Gauche : Liste des Formats
                        Expanded(
                          flex: 5,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(22),
                            child: _buildFormatList(),
                          ),
                        ),
                        Container(width: 1, color: AppColors.border),
                        // Colonne Droite : Prévisualisation Visuelle Réaliste
                        Expanded(
                          flex: 6,
                          child: Container(
                            color: AppColors.surfaceElevated, // Fond neutre pour faire ressortir la feuille blanche
                            padding: const EdgeInsets.all(20),
                            child: _buildPreviewPane(pageCount),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFormatList(),
                          const SizedBox(height: 20),
                          const Text(
                            'APERÇU DU FORMAT SÉLECTIONNÉ :',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            height: 380,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: _buildPreviewPane(pageCount),
                          ),
                        ],
                      ),
                    ),
            ),

            const Divider(height: 1, color: AppColors.border),

            // Barre d'actions en bas
            _buildDialogFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildDialogHeader(bool isWide) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 24 : 14,
        vertical: isWide ? 18 : 12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.primaryDark, // Bleu Nuit Royal NafaCloud
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(isWide ? 10 : 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.print_rounded, color: AppColors.primary, size: isWide ? 24 : 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Format d\'Impression & Export des Tickets',
                  style: TextStyle(
                    fontSize: isWide ? 18 : 14.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_ticketsToPrint.length} sur ${widget.tickets.length} tickets sélectionnés pour « ${widget.siteNom} »',
                  style: TextStyle(fontSize: isWide ? 12 : 11, color: AppColors.primarySoft),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: Colors.white70),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Fermer',
          ),
        ],
      ),
    );
  }

  Widget _buildPlageSelector() {
    final total = widget.tickets.length;
    final restantsEnLigne = total - _quantiteAImprimer;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.tune_rounded, size: 16, color: AppColors.primary),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '0. CHOIX DE LA PLAGE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$_quantiteAImprimer / $total tickets',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Suggestions rapides si plusieurs tickets
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <int>{
              if (total >= 10) 10,
              if (total >= 20) 20,
              if (total >= 30) 30,
              if (total >= 50) 50,
              if (total >= 100) 100,
              total,
            }.map((qty) {
              final isSel = _quantiteAImprimer == qty;
              final isAll = qty == total;
              return ChoiceChip(
                label: Text(
                  isAll ? 'Tout le lot ($qty)' : '$qty tickets',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                    color: isSel ? Colors.white : AppColors.textPrimary,
                  ),
                ),
                selected: isSel,
                selectedColor: AppColors.primary,
                backgroundColor: Colors.white,
                onSelected: (selected) {
                  if (selected) {
                    setState(() {
                      _quantiteAImprimer = qty;
                      _quantiteController.text = '$qty';
                    });
                  }
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          // Slider et champ personnalisé
          Row(
            children: [
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: AppColors.primary,
                    thumbColor: AppColors.primary,
                    trackHeight: 4,
                  ),
                  child: Slider(
                    value: _quantiteAImprimer.toDouble(),
                    min: 1,
                    max: total.toDouble(),
                    divisions: total > 1 ? total - 1 : 1,
                    onChanged: (val) {
                      setState(() {
                        _quantiteAImprimer = val.round();
                        _quantiteController.text = '$_quantiteAImprimer';
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 65,
                child: TextField(
                  controller: _quantiteController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) {
                    final parsed = int.tryParse(val);
                    if (parsed != null && parsed >= 1 && parsed <= total) {
                      setState(() => _quantiteAImprimer = parsed);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Note Anti-collision explicative
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined, size: 16, color: Color(0xFF16A34A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Anti-collision actif : Les $_quantiteAImprimer ticket(s) imprimé(s) seront automatiquement retirés de la vente en ligne en libre-service. ${restantsEnLigne > 0 ? "Les $restantsEnLigne tickets restants demeurent disponibles en ligne." : "Tout le lot est réservé à la vente physique."}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF166534),
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPlageSelector(),
        const Text(
          '1. CHOISISSEZ LE SUPPORT DE SORTIE :',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.textMuted,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),

        // Planche A4 Économique 24
        _buildFormatCard(
          format: FormatPlanche.a4Economique24,
          title: 'Planche A4 Économique',
          subtitle: '24 tickets / feuille • Grille 3 × 8',
          description: 'Idéal gros volumes. 300 tickets = 13 feuilles A4 seulement !',
          badge: 'Économique & Recommandé',
          badgeColor: AppColors.success,
          thumbnail: _buildGridThumbnail(cols: 3, rows: 4),
        ),
        const SizedBox(height: 10),

        // Planche A4 Standard 12
        _buildFormatCard(
          format: FormatPlanche.a4Standard12,
          title: 'Planche A4 Standard',
          subtitle: '12 tickets / feuille • Grille 3 × 4',
          description: 'Format équilibré avec QR Code bien visible pour scan rapide.',
          badge: 'Équilibré',
          badgeColor: AppColors.primary,
          thumbnail: _buildGridThumbnail(cols: 3, rows: 2),
        ),
        const SizedBox(height: 10),

        // Planche A4 Grand Format 8
        _buildFormatCard(
          format: FormatPlanche.a4Grand8,
          title: 'Planche A4 Grand Format',
          subtitle: '8 tickets / feuille • Grille 2 × 4',
          description: 'Format carte de visite avec consignes complètes et grand logo.',
          badge: 'Grand Format',
          badgeColor: AppColors.secondary,
          thumbnail: _buildGridThumbnail(cols: 2, rows: 2),
        ),
        const SizedBox(height: 10),

        // Rouleau Thermique Caisse 80 mm
        _buildFormatCard(
          format: FormatPlanche.rouleau80mm,
          title: 'Rouleau Thermique Caisse (80 mm)',
          subtitle: 'Imprimante POS / Caisse de comptoir',
          description: 'Impression en continu ticket par ticket avec découpe automatique.',
          badge: 'Imprimante Caisse',
          badgeColor: AppColors.warning,
          thumbnail: _buildRollThumbnail(isWide: true),
        ),
        const SizedBox(height: 10),

        // Rouleau Thermique Portable 58 mm
        _buildFormatCard(
          format: FormatPlanche.rouleau58mm,
          title: 'Rouleau Thermique Mobile (58 mm)',
          subtitle: 'Mini imprimante Bluetooth de poche',
          description: 'Format ultra-compact pour vente ambulante ou agents de terrain.',
          badge: 'Vente Nomade',
          badgeColor: AppColors.warning,
          thumbnail: _buildRollThumbnail(isWide: false),
        ),

        const SizedBox(height: 16),
        const Divider(color: AppColors.border),
        const SizedBox(height: 10),

        // Option Export CSV
        InkWell(
          onTap: () {
            Navigator.of(context).pop();
            final csv = ImpressionTicketWidget.exportCsvString(
              _ticketsToPrint,
              siteNom: widget.siteNom,
            );
            Clipboard.setData(ClipboardData(text: csv));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: AppColors.success,
                content: Text(
                  'Liste de ${_ticketsToPrint.length} tickets copiée au format CSV (compatible Excel) !',
                ),
              ),
            );
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.table_chart_outlined, color: AppColors.warning, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Exporter la liste en CSV (Excel)',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      Text(
                        'Copie tous les codes, formules et prix dans le presse-papier',
                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.copy_rounded, size: 18, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFormatCard({
    required FormatPlanche format,
    required String title,
    required String subtitle,
    required String description,
    required String badge,
    required Color badgeColor,
    required Widget thumbnail,
  }) {
    final bool isSelected = _selectedFormat == format;

    return InkWell(
      onTap: () => setState(() => _selectedFormat = format),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF0F9FF) : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primarySoft,
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  )
                ]
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Radio Indicator
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: isSelected ? AppColors.primary : AppColors.textMuted,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),

            // Miniature schéma
            thumbnail,
            const SizedBox(width: 12),

            // Informations du format
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                            fontSize: 13,
                            color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridThumbnail({required int cols, required int rows}) {
    return Container(
      width: 44,
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(
          rows,
          (r) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(
              cols,
              (c) => Container(
                width: (32 / cols),
                height: (38 / rows),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(1.5),
                  border: Border.all(color: AppColors.primary, width: 0.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRollThumbnail({required bool isWide}) {
    return Container(
      width: 44,
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Container(
        width: isWide ? 26 : 18,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: AppColors.warning, width: 0.8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Container(width: isWide ? 18 : 12, height: 2, color: AppColors.warning),
            Container(width: isWide ? 14 : 10, height: 3, color: const Color(0xFFB45309)),
            Container(width: isWide ? 10 : 8, height: 10, color: const Color(0xFFFDE68A)),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // PANNEAU DE PRÉVISUALISATION VISUELLE RÉALISTE
  // ===========================================================================

  Widget _buildPreviewPane(int pageCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // En-tête de la prévisualisation
        Row(
          children: [
            const Icon(Icons.visibility_rounded, color: AppColors.primaryDark, size: 16),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Aperçu Réaliste de Mise en Page',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                _selectedFormat == FormatPlanche.rouleau80mm || _selectedFormat == FormatPlanche.rouleau58mm
                    ? '${_ticketsToPrint.length} ticket(s)'
                    : '$pageCount page(s) A4',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Conteneur de simulation de feuille / rouleau
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: animation, child: child),
              ),
              child: _buildSimulatedPage(),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Fiche mémo des caractéristiques techniques
        _buildSpecsCard(pageCount),
      ],
    );
  }

  Widget _buildSimulatedPage() {
    switch (_selectedFormat) {
      case FormatPlanche.a4Economique24:
        return _buildSimulatedA4(
          key: const ValueKey('a4_24'),
          title: 'Planche A4 — 24 coupons (Grille 3 × 8)',
          gridChild: _buildA4Grid24(),
        );
      case FormatPlanche.a4Standard12:
        return _buildSimulatedA4(
          key: const ValueKey('a4_12'),
          title: 'Planche A4 — 12 tickets (Grille 3 × 4)',
          gridChild: _buildA4Grid12(),
        );
      case FormatPlanche.a4Grand8:
        return _buildSimulatedA4(
          key: const ValueKey('a4_8'),
          title: 'Planche A4 — 8 cartes (Grille 2 × 4)',
          gridChild: _buildA4Grid8(),
        );
      case FormatPlanche.rouleau80mm:
        return _buildSimulatedRoll(
          key: const ValueKey('roll_80'),
          width: 220,
          label: 'Ticket Rouleau Caisse 80mm',
          is58mm: false,
        );
      case FormatPlanche.rouleau58mm:
        return _buildSimulatedRoll(
          key: const ValueKey('roll_58'),
          width: 170,
          label: 'Ticket Rouleau Portable 58mm',
          is58mm: true,
        );
    }
  }

  /// Feuille A4 blanche simulée avec ratio 1:1.41
  Widget _buildSimulatedA4({
    required Key key,
    required String title,
    required Widget gridChild,
  }) {
    return AspectRatio(
      key: key,
      aspectRatio: 1 / 1.35, // Ratio A4 compacté pour tenir dans le viewport
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            // Entête miniature de la feuille A4
            Row(
              children: [
                const Icon(Icons.wifi, size: 10, color: AppColors.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'NAFACLOUD • ${widget.siteNom.toUpperCase()} • PAGE 1',
                    style: const TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryDark,
                      letterSpacing: 0.4,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  title,
                  style: const TextStyle(fontSize: 7, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Container(height: 0.8, color: AppColors.border),
            const SizedBox(height: 6),

            // Grille des coupons
            Expanded(child: gridChild),
          ],
        ),
      ),
    );
  }

  /// Grille 3x8 = 24 tickets (A4 Économique)
  Widget _buildA4Grid24() {
    return Column(
      children: List.generate(
        8,
        (r) => Expanded(
          child: Row(
            children: List.generate(
              3,
              (c) => Expanded(
                child: Container(
                  margin: const EdgeInsets.all(1.5),
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(2.5),
                    border: Border.all(color: AppColors.border, width: 0.7),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: const [
                                Text('NAFA', style: TextStyle(fontSize: 5, fontWeight: FontWeight.bold, color: AppColors.primary)),
                                Spacer(),
                                Text('100 F', style: TextStyle(fontSize: 5, fontWeight: FontWeight.bold, color: AppColors.success)),
                              ],
                            ),
                            const Text(
                              '7K39B2',
                              style: TextStyle(
                                fontSize: 6.5,
                                fontWeight: FontWeight.w900,
                                fontFamily: 'monospace',
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      // Mini QR placeholder
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(1),
                        ),
                        child: const Icon(Icons.qr_code_2, size: 12, color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Grille 3x4 = 12 tickets (A4 Standard)
  Widget _buildA4Grid12() {
    return Column(
      children: List.generate(
        4,
        (r) => Expanded(
          child: Row(
            children: List.generate(
              3,
              (c) => Expanded(
                child: Container(
                  margin: const EdgeInsets.all(2.5),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFF93C5FD), width: 0.9),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.wifi, size: 8, color: AppColors.primary),
                          SizedBox(width: 2),
                          Text('NAFA WIFI', style: TextStyle(fontSize: 6, fontWeight: FontWeight.w800, color: AppColors.primary)),
                          Spacer(),
                          Text('Pass 1h • 100 F', style: TextStyle(fontSize: 5.5, fontWeight: FontWeight.bold, color: AppColors.success)),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Text('CODE WIFI :', style: TextStyle(fontSize: 4.5, color: AppColors.textMuted)),
                                Text(
                                  '7K39B2',
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, fontFamily: 'monospace', color: AppColors.primaryDark),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: AppColors.border, width: 0.5),
                            ),
                            child: const Icon(Icons.qr_code, size: 18, color: AppColors.primaryDark),
                          ),
                        ],
                      ),
                      const Text(
                        'Connectez-vous & entrez le code',
                        style: TextStyle(fontSize: 4.5, color: AppColors.textMuted),
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Grille 2x4 = 8 tickets (A4 Grand Format Carte de Visite)
  Widget _buildA4Grid8() {
    return Column(
      children: List.generate(
        4,
        (r) => Expanded(
          child: Row(
            children: List.generate(
              2,
              (c) => Expanded(
                child: Container(
                  margin: const EdgeInsets.all(3),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.primary, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryDark,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                  child: const Text('NAFACLOUD', style: TextStyle(fontSize: 5.5, fontWeight: FontWeight.bold, color: Colors.white)),
                                ),
                                const SizedBox(width: 4),
                                const Text('Pass 3 Heures', style: TextStyle(fontSize: 6, fontWeight: FontWeight.bold, color: AppColors.primary)),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: const Text(
                                'CODE : 849201',
                                style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, fontFamily: 'monospace', color: AppColors.primaryDark),
                              ),
                            ),
                            const Text('Prix : 250 FCFA • Débit 3M/3M', style: TextStyle(fontSize: 5, fontWeight: FontWeight.bold, color: AppColors.success)),
                            const Text('1. Connectez au WiFi\n2. Scannez ou tapez le code', style: TextStyle(fontSize: 4.5, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Icon(Icons.qr_code_2, size: 28, color: AppColors.primaryDark),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Rouleau thermique caisse (80mm ou 58mm)
  Widget _buildSimulatedRoll({
    required Key key,
    required double width,
    required String label,
    required bool is58mm,
  }) {
    return Container(
      key: key,
      width: width,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dents de découpe supérieures
          _buildTearZigzag(),

          Padding(
            padding: EdgeInsets.symmetric(horizontal: is58mm ? 10 : 16, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'NAFA WIFI ZONE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: AppColors.primaryDark,
                  ),
                ),
                Text(
                  widget.siteNom,
                  style: const TextStyle(fontSize: 9, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                const Text(
                  '----------------------------------------',
                  style: TextStyle(fontSize: 7, color: AppColors.border),
                  maxLines: 1,
                ),
                const SizedBox(height: 4),

                const Text('CODE DE CONNEXION :', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.primaryDark, width: 1.2),
                  ),
                  child: const Text(
                    '7K39B2',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      fontFamily: 'monospace',
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                const Text('Pass 1 Heure — 100 FCFA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primary)),
                const Text('Débit : 2M/2M • 1 Appareil', style: TextStyle(fontSize: 8.5, color: AppColors.textSecondary)),
                const SizedBox(height: 10),

                // QR Code
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Icon(Icons.qr_code, size: is58mm ? 65 : 85, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 8),

                const Text(
                  '1. Connectez au WiFi du site\n2. Ouvrez le navigateur pour naviguer',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 8, color: AppColors.textMuted),
                ),
                const SizedBox(height: 6),
                Text(
                  'Merci et bonne connexion !',
                  style: TextStyle(fontSize: 8, fontStyle: FontStyle.italic, color: AppColors.textMuted.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),

          // Dents de découpe inférieures
          _buildTearZigzag(),
        ],
      ),
    );
  }

  Widget _buildTearZigzag() {
    return Container(
      height: 6,
      decoration: const BoxDecoration(
        color: AppColors.surfaceElevated,
      ),
      child: Row(
        children: List.generate(
          20,
          (index) => Expanded(
            child: Container(
              color: index.isEven ? AppColors.border : Colors.transparent,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpecsCard(int pageCount) {
    String dimension;
    String recommendation;
    IconData icon;

    switch (_selectedFormat) {
      case FormatPlanche.a4Economique24:
        dimension = 'Coupon compact (65 × 34 mm)';
        recommendation = 'Format le plus économique. Idéal pour 300 tickets (13 feuilles A4). Découpe facile au massicot.';
        icon = Icons.grid_view_rounded;
        break;
      case FormatPlanche.a4Standard12:
        dimension = 'Ticket intermédiaire (65 × 68 mm)';
        recommendation = 'Excellent compromis : QR Code grand et bien lisible par tous les smartphones.';
        icon = Icons.view_module_rounded;
        break;
      case FormatPlanche.a4Grand8:
        dimension = 'Format Carte de Visite (95 × 68 mm)';
        recommendation = 'Très qualitatif. Format grand confort avec consignes pas-à-pas et visibilité maximale.';
        icon = Icons.branding_watermark_outlined;
        break;
      case FormatPlanche.rouleau80mm:
        dimension = 'Rouleau thermique standard (Largeur 80 mm)';
        recommendation = 'Compatible avec toutes les imprimantes de caisse POS-80 (Epson, Xprinter, etc.). Découpe auto.';
        icon = Icons.receipt_long_rounded;
        break;
      case FormatPlanche.rouleau58mm:
        dimension = 'Rouleau thermique portable (Largeur 58 mm)';
        recommendation = 'Compatible mini imprimantes thermiques Bluetooth de poche pour vendeurs nomades.';
        icon = Icons.point_of_sale_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dimension,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 2),
                Text(
                  recommendation,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogFooter() {
    final isWide = MediaQuery.of(context).size.width >= 860;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 24 : 12,
        vertical: isWide ? 16 : 12,
      ),
      child: Row(
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: isWide ? 16 : 10, vertical: 12),
            ),
            child: const Text(
              'Annuler',
              style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () {
                final toPrint = _ticketsToPrint;
                Navigator.of(context).pop();
                widget.onTicketsPrinted?.call(toPrint);
                ImpressionTicketWidget.printBatchTickets(
                  context,
                  toPrint,
                  siteNom: widget.siteNom,
                  format: _selectedFormat,
                );
              },
              icon: const Icon(Icons.print_rounded, size: 18),
              label: Text(
                isWide
                    ? 'Lancer l\'impression (${_ticketsToPrint.length} tickets • ${_formatLabel()})'
                    : 'Imprimer (${_ticketsToPrint.length} tickets • ${_selectedFormat == FormatPlanche.rouleau80mm || _selectedFormat == FormatPlanche.rouleau58mm ? "Rouleau" : "A4"})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: isWide ? 20 : 12, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatLabel() {
    switch (_selectedFormat) {
      case FormatPlanche.a4Economique24:
        return 'A4 • 24 / page';
      case FormatPlanche.a4Standard12:
        return 'A4 • 12 / page';
      case FormatPlanche.a4Grand8:
        return 'A4 • 8 / page';
      case FormatPlanche.rouleau80mm:
        return 'Rouleau 80mm';
      case FormatPlanche.rouleau58mm:
        return 'Rouleau 58mm';
    }
  }
}
