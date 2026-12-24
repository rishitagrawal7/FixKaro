import 'package:flutter/material.dart';

/// Previous / Next for admin lists the server sends one page at a time.
/// Hidden while everything fits on the first page.
class AdminPager extends StatelessWidget {
  const AdminPager({super.key, required this.page, required this.hasNext, required this.onPage});

  final int page;
  final bool hasNext;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (page <= 1 && !hasNext) return const SizedBox.shrink();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(
          key: const Key('admin_pager_prev'),
          onPressed: page > 1 ? () => onPage(page - 1) : null,
          child: const Text('Previous'),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('Page $page')),
        TextButton(
          key: const Key('admin_pager_next'),
          onPressed: hasNext ? () => onPage(page + 1) : null,
          child: const Text('Next'),
        ),
      ],
    );
  }
}
