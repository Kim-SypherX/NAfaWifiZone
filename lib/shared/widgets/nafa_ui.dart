import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Composants visuels communs NafaCloud (thème clair et chaleureux).

/// Logo + nom de la marque.
class NafaBrand extends StatelessWidget {
  final double size;
  final bool showName;
  final Color nameColor;

  const NafaBrand({super.key, this.size = 36, this.showName = true, this.nameColor = AppColors.primaryDark});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.08),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(size * 0.28),
            border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
            boxShadow: [
              BoxShadow(
                color: AppColors.accentBright.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          // Symbole seul, léger (41 Ko) : le portail captif s'ouvre souvent sur une connexion lente
          child: Image.asset(
            'assets/images/nafacloud_mark.png',
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(Icons.wifi_rounded, color: AppColors.primary, size: size * 0.6),
          ),
        ),
        if (showName) ...[
          SizedBox(width: size * 0.3),
          Text(
            'NafaCloud',
            style: TextStyle(
              fontSize: size * 0.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: nameColor,
            ),
          ),
        ],
      ],
    );
  }
}

/// Pastille animée pour signaler un état réseau en direct (VPN, station en ligne).
class NafaPulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const NafaPulseDot({super.key, this.color = AppColors.success, this.size = 8});

  @override
  State<NafaPulseDot> createState() => _NafaPulseDotState();
}

class _NafaPulseDotState extends State<NafaPulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2,
      height: s * 2,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          final t = _controller.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: s + s * t,
                height: s + s * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.42 * (1 - t)),
                ),
              ),
              Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Carte blanche à ombre douce teintée bleu nuit, avec élévation subtile au survol.
class NafaCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final Color? accentTopColor;
  final bool hoverable;
  final VoidCallback? onTap;

  const NafaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.borderColor,
    this.accentTopColor,
    this.hoverable = false,
    this.onTap,
  });

  @override
  State<NafaCard> createState() => _NafaCardState();
}

class _NafaCardState extends State<NafaCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null || widget.hoverable;
    final lifted = interactive && _hovered;
    final accent = widget.accentTopColor;
    final inner = Padding(padding: widget.padding, child: widget.child);

    Widget content = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: widget.onTap == null ? inner : InkWell(onTap: widget.onTap, child: inner),
    );

    if (accent != null) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Stack(
          children: [
            content,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent.withValues(alpha: 0.9), accent.withValues(alpha: 0.25)],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
      decoration: BoxDecoration(
        color: widget.color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: lifted
              ? (accent ?? AppColors.primary).withValues(alpha: 0.35)
              : (widget.borderColor ?? AppColors.border.withValues(alpha: 0.85)),
        ),
        boxShadow: lifted ? AppShadows.cardHover : AppShadows.card,
      ),
      child: content,
    );

    if (!interactive) return card;
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: card,
    );
  }
}

/// Pastille de statut (fond doux + bord fin + texte de couleur + impulsion optionnelle).
class NafaPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color? background;
  final IconData? icon;
  final bool pulse;

  const NafaPill({
    super.key,
    required this.label,
    this.color = AppColors.primary,
    this.background,
    this.icon,
    this.pulse = false,
  });

  const NafaPill.success(this.label, {super.key, this.icon, this.pulse = false})
      : color = AppColors.success,
        background = AppColors.successSoft;

  const NafaPill.warning(this.label, {super.key, this.icon, this.pulse = false})
      : color = AppColors.warning,
        background = AppColors.warningSoft;

  const NafaPill.danger(this.label, {super.key, this.icon, this.pulse = false})
      : color = AppColors.danger,
        background = AppColors.dangerSoft;

  const NafaPill.neutral(this.label, {super.key, this.icon, this.pulse = false})
      : color = AppColors.textSecondary,
        background = AppColors.surfaceElevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pulse ? 8 : 10, vertical: 4),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulse) ...[
            NafaPulseDot(color: color, size: 6.5),
            const SizedBox(width: 4),
          ] else if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Étape numérotée d'un parcours (« 1  Choisissez votre pass »).
class NafaStep extends StatelessWidget {
  final int numero;
  final String titre;
  final String? sousTitre;
  final bool fait;

  const NafaStep({super.key, required this.numero, required this.titre, this.sousTitre, this.fait = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fait ? AppColors.success : AppColors.primaryDark,
            shape: BoxShape.circle,
          ),
          child: fait
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : Text('$numero', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 3),
              Text(titre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
              if (sousTitre != null) ...[
                const SizedBox(height: 2),
                Text(sousTitre!, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Tuile de chiffre clé (tableaux de bord).
class NafaStatTile extends StatelessWidget {
  final String label;
  final String valeur;
  final IconData icon;
  final Color color;
  final String? detail;

  const NafaStatTile({super.key, required this.label, required this.valeur, required this.icon, this.color = AppColors.primary, this.detail});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Tuile étroite (2 colonnes sur téléphone) : l'icône passe au-dessus pour laisser la place au libellé
      final etroit = c.maxWidth < 220;
      final pastille = Container(
        width: etroit ? 38 : 46,
        height: etroit ? 38 : 46,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: 0.16),
              color.withValues(alpha: 0.06),
            ],
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Icon(icon, color: color, size: etroit ? 19 : 22),
      );
      final textes = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, height: 1.2, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valeur, style: const TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: AppColors.primaryDark)),
          ),
          if (detail != null) Text(detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
      );
      return NafaCard(
        hoverable: true,
        accentTopColor: color,
        padding: EdgeInsets.symmetric(horizontal: etroit ? 14 : 16, vertical: 14),
        child: etroit
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [pastille, const SizedBox(height: 10), textes])
            : Row(children: [pastille, const SizedBox(width: 14), Expanded(child: textes)]),
      );
    });
  }
}

/// État vide ou erreur, avec action facultative.
class NafaEmptyState extends StatelessWidget {
  final IconData icon;
  final String titre;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const NafaEmptyState({super.key, required this.icon, required this.titre, this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(color: AppColors.surfaceElevated, shape: BoxShape.circle),
            child: Icon(icon, size: 30, color: AppColors.textMuted),
          ),
          const SizedBox(height: 14),
          Text(titre, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.textMuted)),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(onPressed: onAction, icon: const Icon(Icons.refresh_rounded, size: 18), label: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Bandeau d'information ou d'erreur dans une page.
class NafaNotice extends StatelessWidget {
  final String message;
  final Color color;
  final Color background;
  final IconData icon;

  const NafaNotice.error(this.message, {super.key})
      : color = AppColors.danger,
        background = AppColors.dangerSoft,
        icon = Icons.error_outline_rounded;

  const NafaNotice.info(this.message, {super.key})
      : color = AppColors.info,
        background = AppColors.infoSoft,
        icon = Icons.info_outline_rounded;

  const NafaNotice.warning(this.message, {super.key})
      : color = AppColors.warning,
        background = AppColors.warningSoft,
        icon = Icons.warning_amber_rounded;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w500, height: 1.35))),
        ],
      ),
    );
  }
}

/// Formatage commun.
String formatDuree(int minutes) {
  if (minutes < 60) return '$minutes min';
  if (minutes < 1440) {
    final h = minutes ~/ 60;
    return '$h heure${h > 1 ? 's' : ''}';
  }
  if (minutes < 43200) {
    final j = minutes ~/ 1440;
    return '$j jour${j > 1 ? 's' : ''}';
  }
  return '${minutes ~/ 43200} mois';
}

String formatFcfa(num montant) {
  final s = montant.round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return '$buf F';
}
