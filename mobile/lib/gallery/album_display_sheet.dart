import 'package:flutter/material.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/album/album_sort_by_options.provider.dart';

enum AlbumGroupAction { expandAll, collapseAll }

class AlbumDisplaySheet extends StatelessWidget {
  const AlbumDisplaySheet({
    super.key,
    required this.sortBy,
    required this.sortDescending,
    required this.groupBy,
    required this.groupDescending,
    this.hasGroups = false,
  });

  final AlbumSortMode sortBy;
  final bool sortDescending;
  final AlbumGroupMode groupBy;
  final bool groupDescending;
  final bool hasGroups;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Semantics(header: true, child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
    );
    Widget choice(Enum value, String label, {required bool selected, required bool enabled, bool? descending}) {
      return ListTile(
        title: Text(label),
        selected: selected,
        enabled: enabled,
        leading: SizedBox(width: 24, child: selected ? const Icon(Icons.check) : null),
        trailing: selected && descending != null
            ? Icon(
                descending ? Icons.arrow_downward : Icons.arrow_upward,
                semanticLabel: descending ? t.snphotos_order_descending : t.snphotos_order_ascending,
              )
            : null,
        onTap: enabled ? () => Navigator.pop(context, value) : null,
      );
    }

    final effectiveGroup = groupBy.availableFor(sortBy) ? groupBy : AlbumGroupMode.none;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          heading(t.sort_albums_by),
          for (final option in AlbumSortMode.values)
            choice(option, option.label(t), selected: option == sortBy, enabled: true, descending: sortDescending),
          const Divider(),
          heading(t.group_albums_by),
          for (final option in AlbumGroupMode.values)
            choice(
              option,
              option.label(t),
              selected: option == effectiveGroup,
              enabled: option.availableFor(sortBy),
              descending: option == AlbumGroupMode.none ? null : groupDescending,
            ),
          if (hasGroups) ...[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.unfold_more),
              title: Text(t.expand_all),
              onTap: () => Navigator.pop(context, AlbumGroupAction.expandAll),
            ),
            ListTile(
              leading: const Icon(Icons.unfold_less),
              title: Text(t.collapse_all),
              onTap: () => Navigator.pop(context, AlbumGroupAction.collapseAll),
            ),
          ],
        ],
      ),
    );
  }
}
