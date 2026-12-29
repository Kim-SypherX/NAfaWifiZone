import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafa_wifi_zone/main.dart';

void main() {
  testWidgets('Écran de connexion sans débordement (mobile, tablette, ordinateur)', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Un seul arbre : les services de l'app sont des singletons
    for (final largeur in [390.0, 800.0, 1440.0]) {
      tester.view.physicalSize = Size(largeur, 900);
      await tester.pumpWidget(const NafaWifiApp());
      // Animations continues (statut serveur) : pas de pumpAndSettle
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('NafaCloud'), findsWidgets, reason: 'largeur $largeur');
      expect(tester.takeException(), isNull, reason: 'débordement à $largeur px');
    }
  });
}
