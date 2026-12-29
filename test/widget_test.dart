import 'package:family_messenger/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('starts without demo conversations or profiles', (tester) async {
    await tester.pumpWidget(const FamilyMessengerApp());
    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('No conversations yet'), findsOneWidget);
    expect(find.text('Mom'), findsNothing);
    expect(find.text('Alex Morgan'), findsNothing);
  });

  testWidgets('shows empty states for calls, people, and settings', (
    tester,
  ) async {
    await tester.pumpWidget(const FamilyMessengerApp());

    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    expect(find.text('No recent calls'), findsOneWidget);

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('No family accounts yet'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Cloud account is not configured'), findsOneWidget);
  });
}
