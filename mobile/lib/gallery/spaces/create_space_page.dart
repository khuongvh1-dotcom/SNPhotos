import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/extensions/string_extensions.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/widgets/common/search_field.dart';
import 'package:openapi/api.dart';

typedef CreateSpaceInput = ({String name, String? description, String? companyId});

class CreateSpacePage extends HookConsumerWidget {
  const CreateSpacePage({super.key});

  static Future<CreateSpaceInput?> open(BuildContext context) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(CupertinoPageRoute<CreateSpaceInput>(builder: (_) => const CreateSpacePage()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final theme = Theme.of(context);
    final directory = ref.watch(companyWorkspacesProvider);
    final companies = directory.valueOrNull?.where((workspace) => workspace.active) ?? const <CompanyWorkspaceDto>[];
    final selection = useState<CompanyWorkspaceDto?>(null);
    final company = selection.value;
    final name = useTextEditingController();
    final description = useTextEditingController();
    final search = useTextEditingController();
    final trimmedName = useValueListenable(name).text.trim();
    final query = useValueListenable(search).text.trim().toLowerCase().removeDiacritics();
    final canSelectCompany = !directory.isLoading && !directory.hasError;
    final validOwner = company == null || (canSelectCompany && companies.any((item) => item.id == company.id));
    final matches = companies
        .where(
          (workspace) => workspace.id != company?.id && workspace.name.toLowerCase().removeDiacritics().contains(query),
        )
        .toList();

    void select(CompanyWorkspaceDto? workspace) {
      selection.value = workspace;
      search.clear();
      FocusManager.instance.primaryFocus?.unfocus();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.spaces_create),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: TextButton(
              onPressed: trimmedName.isEmpty || !validOwner
                  ? null
                  : () {
                      Navigator.pop<CreateSpaceInput>(context, (
                        name: trimmedName,
                        description: description.text.trim().nullIfEmpty,
                        companyId: company?.id,
                      ));
                    },
              child: Text(t.create),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: name,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(labelText: t.name, hintText: t.spaces_create_name_hint),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: description,
                          minLines: 2,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            alignLabelWithHint: true,
                            labelText: t.spaces_create_description_label,
                            hintText: t.spaces_create_description_hint,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(t.snphotos_space_scope, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        _OwnerTile(
                          name: t.snphotos_personal_space,
                          personal: true,
                          selected: company == null,
                          onTap: () => select(null),
                        ),
                        if (company != null)
                          _OwnerTile(name: company.name, selected: true, subtitle: t.snphotos_company_space_visibility),
                        if (directory.isLoading) const LinearProgressIndicator(),
                        if (directory.hasError) ...[
                          Text(t.snphotos_company_action_failed),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(
                              onPressed: () => ref.invalidate(companyWorkspacesProvider),
                              child: Text(t.retry),
                            ),
                          ),
                        ],
                        if (companies.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          SearchField(
                            controller: search,
                            hintText: t.search,
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: t.clear,
                                    icon: const Icon(Icons.clear_rounded),
                                    onPressed: search.clear,
                                  ),
                          ),
                          const SizedBox(height: 8),
                          if (query.isNotEmpty &&
                              matches.isEmpty &&
                              !(company?.name.toLowerCase().removeDiacritics().contains(query) ?? false))
                            Padding(padding: const EdgeInsets.all(12), child: Text(t.no_results)),
                        ],
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverList.builder(
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final workspace = matches[index];
                      return _OwnerTile(
                        name: workspace.name,
                        selected: false,
                        onTap: canSelectCompany ? () => select(workspace) : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OwnerTile extends StatelessWidget {
  const _OwnerTile({required this.name, required this.selected, this.personal = false, this.subtitle, this.onTap});

  final String name;
  final bool selected;
  final bool personal;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      selected: selected,
      selectedTileColor: colors.secondaryContainer,
      selectedColor: colors.onSecondaryContainer,
      leading: Icon(personal ? Icons.person_outline_rounded : Icons.business_outlined),
      title: Text(name),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: selected ? const Icon(Icons.check_circle_rounded) : null,
      onTap: onTap,
    );
  }
}
