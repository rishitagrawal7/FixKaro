import 'package:flutter/material.dart';

import 'admin_pager.dart';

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

  /// A table lays out every row it is given, so long reports are cut into pages.
  static const int pageSize = 50;

  @override
  Widget build(BuildContext context) =>
      rows.length <= pageSize ? _table(rows) : _PagedRows(rows: rows, table: _table);

  Widget _table(List<DataRow> rows) => Builder(builder: (context) {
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
  });
}

class _PagedRows extends StatefulWidget {
  const _PagedRows({required this.rows, required this.table});
  final List<DataRow> rows;
  final Widget Function(List<DataRow>) table;

  @override
  State<_PagedRows> createState() => _PagedRowsState();
}

class _PagedRowsState extends State<_PagedRows> {
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    const size = AdminReportTable.pageSize;
    final pages = (widget.rows.length / size).ceil();
    final page = _page.clamp(1, pages); // the report may have shrunk since
    return Column(
      children: [
        widget.table(widget.rows.skip((page - 1) * size).take(size).toList()),
        AdminPager(page: page, hasNext: page < pages, onPage: (p) => setState(() => _page = p)),
      ],
    );
  }
}
