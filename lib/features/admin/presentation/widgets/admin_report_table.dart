import 'package:flutter/material.dart';

/// Read-only reports keep the original cell widgets and their actions.
/// Switch to labelled records when a full row would squeeze the values.
class AdminReportTable extends StatelessWidget {
  const AdminReportTable({
    super.key,
    required this.columns,
    required this.rows,
  });
  final List<DataColumn> columns;
  final List<DataRow> rows;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >=
            columns.length * MediaQuery.textScalerOf(context).scale(148);
        final header = Theme.of(context).textTheme.labelLarge!.copyWith(
          color: colors.onSurface,
          fontWeight: FontWeight.bold,
        );
        Widget label(int index) =>
            DefaultTextStyle(style: header, child: columns[index].label);
        Widget value(DataRow row, int index) => Align(
          alignment: columns[index].numeric
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: row.cells[index].child,
        );
        if (wide || rows.isEmpty) {
          return Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(color: colors.outlineVariant),
            ),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                ),
                children: [
                  for (var i = 0; i < columns.length; i++)
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Align(
                        alignment: columns[i].numeric
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: label(i),
                      ),
                    ),
                ],
              ),
              for (final row in rows)
                TableRow(
                  children: [
                    for (var i = 0; i < columns.length; i++)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: value(row, i),
                      ),
                  ],
                ),
            ],
          );
        }
        return Column(
          children: [
            for (final row in rows)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      for (var i = 0; i < columns.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 2, child: label(i)),
                              const SizedBox(width: 12),
                              Expanded(flex: 3, child: value(row, i)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
