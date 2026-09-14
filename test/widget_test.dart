import 'package:flutter_test/flutter_test.dart';
import 'package:nafa_wifi_zone/main.dart';

void main() {
  testWidgets('App smoke test and login screen display', (WidgetTester tester) async {
    await tester.pumpWidget(const NafaWifiApp());
    await tester.pumpAndSettle();

    // Vérifie que l'écran de login s'affiche avec le titre de la plateforme
    expect(find.text('Nafa WiFi Zone'), findsOneWidget);
  });
}
