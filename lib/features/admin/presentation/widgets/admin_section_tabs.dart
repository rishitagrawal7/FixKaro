import 'package:flutter/material.dart';

/// The desktop shell has a sidebar and a fixed-height toolbar. Keep the
/// current section reachable when a tab strip would extend past its edge.
class AdminWorkspace extends InheritedWidget {
  const AdminWorkspace({super.key, required super.child});

  @override
  bool updateShouldNotify(AdminWorkspace oldWidget) => false;
}

class AdminSectionTabs extends StatelessWidget implements PreferredSizeWidget {
  const AdminSectionTabs(this.bar, {super.key});
  final TabBar bar;

  @override
  Size get preferredSize => bar.preferredSize;

  @override
  Widget build(BuildContext context) {
    if (context.dependOnInheritedWidgetOfExactType<AdminWorkspace>() == null ||
        bar.tabs.isEmpty) {
      return bar;
    }
    final controller = bar.controller ?? DefaultTabController.of(context);
    final labels = bar.tabs.map((tab) {
      if (tab is! Tab) return tab;
      if (tab.text != null) return Text(tab.text!);
      final content = tab.child;
      if (content is Row) {
        return Wrap(
          spacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: content.children,
        );
      }
      return content ?? tab;
    }).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final budget =
            MediaQuery.textScalerOf(context).scale(185) * labels.length;
        if (box.maxWidth >= budget) return bar;
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            return Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: PopupMenuButton<int>(
                tooltip: 'Switch section',
                initialValue: controller.index,
                onSelected: (index) {
                  controller.animateTo(index);
                  bar.onTap?.call(index);
                },
                itemBuilder: (_) => [
                  for (var i = 0; i < labels.length; i++)
                    PopupMenuItem(value: i, child: labels[i]),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: DefaultTextStyle(
                          style: TextStyle(
                            color:
                                bar.labelColor ??
                                Theme.of(context).colorScheme.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                          child: labels[controller.index],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.expand_more),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
