import 'package:fixkaro_app/features/admin/presentation/widgets/admin_report_table.dart';
import 'package:fixkaro_app/features/admin/presentation/widgets/admin_section_tabs.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('compact menu selects the last tab with a mouse', (tester) async {
    final controller = TabController(length: 8, vsync: tester);
    addTearDown(controller.dispose);
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminWorkspace(
            child: SizedBox(
              width: 610,
              child: AdminSectionTabs(
                TabBar(
                  controller: controller,
                  onTap: (index) => selected = index,
                  isScrollable: true,
                  tabs: [for (var i = 0; i < 8; i++) Tab(text: 'Report $i')],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    Future<void> click(String text) async {
      final position = tester.getCenter(find.text(text));
      await mouse.moveTo(position);
      await mouse.down(position);
      await mouse.up();
      await tester.pumpAndSettle();
    }

    await click('Report 0');
    await click('Report 7');
    expect(selected, 7);
    expect(controller.index, 7);
    expect(find.text('Report 7'), findsOneWidget);
  });

  testWidgets('wide and narrow reports keep all labels and values visible', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final width in [1366.0, 768.0]) {
      tester.view.physicalSize = Size(width, 768);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminReportTable(
              columns: [
                for (var i = 0; i < 7; i++)
                  DataColumn(label: Text('Column $i'), numeric: i > 0),
              ],
              rows: [
                DataRow(
                  cells: [
                    for (var i = 0; i < 7; i++) DataCell(Text('Value $i')),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      for (var i = 0; i < 7; i++) {
        for (final label in ['Column $i', 'Value $i']) {
          final rect = tester.getRect(find.text(label));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
        }
      }
      expect(find.byType(Card), width == 768 ? findsOneWidget : findsNothing);
    }
  });
}
