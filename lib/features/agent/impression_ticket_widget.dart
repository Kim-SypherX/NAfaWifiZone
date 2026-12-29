import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/models/ticket_model.dart';
import '../../shared/utils/formatters.dart';

enum FormatPlanche {
  a4Economique24, // 24 tickets / page (3 x 8) — Idéal pour 300 tickets (13 feuilles)
  a4Standard12,   // 12 tickets / page (3 x 4)
  a4Grand8,       // 8 tickets / page (2 x 4) — Format carte grand confort
  rouleau80mm,    // Rouleau thermique de caisse standard
  rouleau58mm,    // Mini imprimante thermique portable de poche
}

class ImpressionTicketWidget {
  /// Génère le reçu au format PDF (optimisé pour imprimante thermique 80mm ou page standard)
  static Future<void> printTicket(BuildContext context, TicketModel ticket) async {
    if (ticket.isCommissionVente) {
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.block_rounded, color: Colors.red, size: 24),
                SizedBox(width: 8),
                Text('Impression non autorisée', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: const Text(
              "Ce ticket relève du modèle 'Commission sur vente'.\n\n"
              "L'impression papier est formellement refusée car le ticket doit obligatoirement être vendu en ligne (portail captif / Mobile Money) afin de permettre la perception automatique de la commission NafaCloud.",
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('J\'ai compris'),
              ),
            ],
          ),
        );
      }
      return;
    }

    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(8),
        build: (pw.Context ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Text(
                'NAFA WIFI ZONE',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16),
              ),
              pw.Text(
                ticket.siteNom ?? 'Station WiFi',
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.Divider(thickness: 1),
              pw.SizedBox(height: 6),

              pw.Text('VOTRE CODE DE CONNEXION :'),
              pw.SizedBox(height: 4),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(width: 1.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Text(
                  ticket.code,
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ),
              pw.SizedBox(height: 8),

              if (ticket.profil != null) ...[
                pw.Text('Formule : ${ticket.profil!.nom}'),
                pw.Text('Durée : ${ticket.profil!.formattedDuree}'),
                pw.Text(
                  'Prix : ${Formatters.currency(ticket.profil!.prix)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
                ),
              ],

              pw.SizedBox(height: 8),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: ticket.code,
                width: 90,
                height: 90,
              ),

              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.5),
              pw.Text(
                '1. Connectez-vous au WiFi "${ticket.siteNom ?? "Nafa-Wifi"}"\n2. Saisissez votre code sur la page d\'accueil',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Date: ${Formatters.date(ticket.createdAt)}',
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Text(
                'Merci et bonne navigation !',
                style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic),
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Ticket_${ticket.code}',
    );
  }

  /// Génère une planche de plusieurs tickets avec le format de page et de grille choisi
  static Future<void> printBatchTickets(
    BuildContext context,
    List<TicketModel> tickets, {
    String siteNom = 'Station WiFi',
    FormatPlanche format = FormatPlanche.a4Economique24,
  }) async {
    // Filtrage strict : exclure tout ticket sous le modèle COMMISSION_VENTE
    final printableTickets = tickets.where((t) => t.canBePrinted).toList();
    if (printableTickets.isEmpty) {
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.block_rounded, color: Colors.red, size: 24),
                SizedBox(width: 8),
                Text('Impression non autorisée', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: const Text(
              "Les tickets sélectionnés relèvent du modèle 'Commission sur vente'.\n\n"
              "L'impression papier est strictement refusée afin de garantir la perception automatique des commissions de la plateforme par le biais des ventes en ligne (portail captif / Mobile Money).",
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('J\'ai compris'),
              ),
            ],
          ),
        );
      }
      return;
    }

    final pdf = pw.Document();

    if (format == FormatPlanche.rouleau80mm || format == FormatPlanche.rouleau58mm) {
      final rollFormat = format == FormatPlanche.rouleau58mm ? PdfPageFormat.roll57 : PdfPageFormat.roll80;
      for (final t in printableTickets) {
        pdf.addPage(
          pw.Page(
            pageFormat: rollFormat,
            margin: const pw.EdgeInsets.all(6),
            build: (pw.Context ctx) => _buildRollTicket(t, siteNom, format == FormatPlanche.rouleau58mm),
          ),
        );
      }
    } else {
      int ticketsPerPage;
      int crossAxisCount;
      double aspectRatio;
      double margin;

      switch (format) {
        case FormatPlanche.a4Economique24:
          ticketsPerPage = 24;
          crossAxisCount = 3;
          aspectRatio = 1.95;
          margin = 12;
          break;
        case FormatPlanche.a4Standard12:
          ticketsPerPage = 12;
          crossAxisCount = 3;
          aspectRatio = 1.6;
          margin = 16;
          break;
        case FormatPlanche.a4Grand8:
        default:
          ticketsPerPage = 8;
          crossAxisCount = 2;
          aspectRatio = 1.6;
          margin = 20;
          break;
      }

      for (int i = 0; i < printableTickets.length; i += ticketsPerPage) {
        final batch = printableTickets.skip(i).take(ticketsPerPage).toList();
        final pageNum = (i ~/ ticketsPerPage) + 1;
        final totalPages = (printableTickets.length / ticketsPerPage).ceil();

        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.all(margin),
            build: (pw.Context ctx) {
              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'NAFA WIFI ZONE — PLANCHE DE TICKETS (${tickets.length} tickets)',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
                      ),
                      pw.Text(
                        '$siteNom • Page $pageNum/$totalPages',
                        style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                  pw.Divider(thickness: 0.8),
                  pw.SizedBox(height: 6),
                  pw.Expanded(
                    child: pw.GridView(
                      crossAxisCount: crossAxisCount,
                      childAspectRatio: aspectRatio,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      children: batch
                          .map((t) => _buildVoucherCard(
                                t,
                                siteNom,
                                isCompact: format == FormatPlanche.a4Economique24,
                              ))
                          .toList(),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      }
    }

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat fmt) async => pdf.save(),
      name: 'Planche_Tickets_${tickets.length}_${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  static pw.Widget _buildVoucherCard(TicketModel t, String siteNom, {bool isCompact = false}) {
    return pw.Container(
      padding: pw.EdgeInsets.all(isCompact ? 5 : 8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey600, width: 0.8, style: pw.BorderStyle.dashed),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text(
                  'NAFA WIFI ZONE',
                  style: pw.TextStyle(fontSize: isCompact ? 7 : 9, fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  siteNom,
                  style: pw.TextStyle(fontSize: isCompact ? 5.5 : 7, color: PdfColors.grey700),
                  maxLines: 1,
                ),
                pw.SizedBox(height: isCompact ? 2 : 4),
                if (t.profil != null) ...[
                  pw.Text(
                    t.profil!.nom,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: isCompact ? 8 : 10),
                  ),
                  pw.Text(
                    '${Formatters.currency(t.profil!.prix)} • ${t.profil!.formattedDuree}',
                    style: pw.TextStyle(fontSize: isCompact ? 6.5 : 8),
                  ),
                ],
                pw.SizedBox(height: isCompact ? 3 : 5),
                pw.Container(
                  padding: pw.EdgeInsets.symmetric(horizontal: isCompact ? 4 : 6, vertical: 2),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey200,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
                  ),
                  child: pw.Text(
                    t.code,
                    style: pw.TextStyle(
                      fontSize: isCompact ? 10.5 : 13,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: isCompact ? 0.8 : 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 4),
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: t.code,
            width: isCompact ? 36 : 48,
            height: isCompact ? 36 : 48,
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildRollTicket(TicketModel t, String siteNom, bool is58mm) {
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text('NAFA WIFI', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: is58mm ? 11 : 13)),
        pw.Text(siteNom, style: pw.TextStyle(fontSize: is58mm ? 7 : 8)),
        pw.Divider(thickness: 0.5),
        pw.Text('CODE DE CONNEXION :', style: pw.TextStyle(fontSize: is58mm ? 7 : 8)),
        pw.SizedBox(height: 2),
        pw.Text(
          t.code,
          style: pw.TextStyle(fontSize: is58mm ? 14 : 17, fontWeight: pw.FontWeight.bold, letterSpacing: 1.5),
        ),
        pw.SizedBox(height: 3),
        if (t.profil != null) ...[
          pw.Text('${t.profil!.nom} — ${Formatters.currency(t.profil!.prix)}', style: pw.TextStyle(fontSize: is58mm ? 7 : 8)),
          pw.Text('Durée : ${t.profil!.formattedDuree}', style: pw.TextStyle(fontSize: is58mm ? 6.5 : 7.5)),
        ],
        pw.SizedBox(height: 4),
        pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: t.code,
          width: is58mm ? 55 : 75,
          height: is58mm ? 55 : 75,
        ),
        pw.SizedBox(height: 4),
        pw.Text('Connectez-vous au WiFi et entrez ce code', style: pw.TextStyle(fontSize: is58mm ? 5.5 : 6.5)),
        pw.Divider(thickness: 0.5),
      ],
    );
  }

  /// Exporte la liste des tickets au format CSV
  static String exportCsvString(List<TicketModel> tickets, {String siteNom = 'Station WiFi'}) {
    final buffer = StringBuffer();
    buffer.writeln('ID;CODE;SITE;FORFAIT;PRIX_FCFA;DUREE;STATUT;DATE_CREATION');
    for (final t in tickets) {
      final profilNom = t.profil?.nom ?? 'Pass WiFi';
      final prix = t.profil?.prix ?? 0;
      final duree = t.profil?.formattedDuree ?? '';
      final statut = t.statut.name;
      final date = Formatters.date(t.createdAt);
      buffer.writeln('${t.id};${t.code};"$siteNom";"$profilNom";$prix;"$duree";$statut;"$date"');
    }
    return buffer.toString();
  }
}
