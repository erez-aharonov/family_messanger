import 'package:family_messenger/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('starts in local chat mode without demo profiles', (tester) async {
    await tester.pumpWidget(const FamilyMessengerApp());
    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('Chats are in local test mode'), findsOneWidget);
    expect(find.text('Mom'), findsNothing);
    expect(find.text('Alex Morgan'), findsNothing);
  });

  testWidgets('shows calls, emulator-only people, and settings states', (
    tester,
  ) async {
    await tester.pumpWidget(const FamilyMessengerApp());

    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    expect(find.text('Calls are in local test mode'), findsOneWidget);

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Contact matching is in local test mode'), findsOneWidget);
    expect(find.text('Find family members'), findsNothing);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Cloud account is not configured'), findsOneWidget);
  });
}
