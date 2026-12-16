import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/price_approval_date_range_picker.dart';

void main() {
  Future<void> openPicker(
    WidgetTester tester,
    ValueChanged<DateTimeRange?> onPicked,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => onPicked(
                await showDialog<DateTimeRange>(
                  context: context,
                  builder: (_) => Dialog(
                    child: PriceApprovalDateRangePicker(
                      initialRange: DateTimeRange(
                        start: DateTime(2026, 12, 10),
                        end: DateTime(2026, 12, 10),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('single date returns the selected day as both bounds', (
    tester,
  ) async {
    DateTimeRange? picked;
    await openPicker(tester, (value) => picked = value);
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    expect(picked?.start, DateTime(2026, 12, 15));
    expect(picked?.end, DateTime(2026, 12, 15));
  });

  testWidgets('range waits for two dates and orders reversed selection', (
    tester,
  ) async {
    DateTimeRange? picked;
    await openPicker(tester, (value) => picked = value);
    await tester.tap(find.text('Date Range'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(picked?.start, DateTime(2026, 12, 10));
    expect(picked?.end, DateTime(2026, 12, 20));
  });
}
