import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/models/ticket_model.dart';
import '../../shared/utils/formatters.dart';

class ImpressionTicketWidget {
  /// Génère le reçu au format PDF (optimisé pour imprimante thermique 80mm ou page standard)
  static Future<void> printTicket(BuildContext context, TicketModel ticket) async {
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
}
