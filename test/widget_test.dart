import 'package:flutter_test/flutter_test.dart';
import 'package:gajiin/main.dart';

void main() {
  testWidgets('GajiinApp widget test - Displays Login Screen', (WidgetTester tester) async {
    // Build GajiinApp and trigger a frame.
    await tester.pumpWidget(const GajiinApp());

    // Verify that login screen branding and header are displayed.
    expect(find.text('GAJIIN'), findsWidgets);
    expect(find.text('MASUK AKUN GAJIIN'), findsOneWidget);
    expect(find.text('Bagi Hasil Mekanik'), findsOneWidget);
  });
}
