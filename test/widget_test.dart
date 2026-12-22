import 'package:flutter_test/flutter_test.dart';
import 'package:gajiin/main.dart';

void main() {
  testWidgets('GajiinApp widget test - Displays Login Screen', (WidgetTester tester) async {
    // Build GajiinApp and trigger a frame.
    await tester.pumpWidget(const GajiinApp());

    // Verify that login screen branding and header are displayed cleanly.
    expect(find.text('GAJIIN'), findsWidgets);
    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(find.text('Bengkel Gudang Motor · Padang'), findsOneWidget);
  });
}
