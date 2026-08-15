// Test básico de la aplicación GPS Tracker.
import 'package:flutter_test/flutter_test.dart';

import 'package:gps_tracker/main.dart';

void main() {
  testWidgets('La app GPS Tracker se construye sin errores', (tester) async {
    // Construye la app y dispara un frame.
    await tester.pumpWidget(const GpsTrackerApp());
    await tester.pump();

    // Verifica que el título de la app principal esté presente.
    expect(find.text('Mi Flota'), findsOneWidget);
  });
}
