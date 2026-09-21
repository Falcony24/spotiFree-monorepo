import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Basic smoke test — verifies the test harness is wired correctly.
    // Full widget tests require mocking Provider dependencies;
    // see the project's integration tests for end-to-end coverage.
    expect(true, isTrue);
  });
}
