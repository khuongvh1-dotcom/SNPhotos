import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:openapi/api.dart';

class CreateSpaceDialog extends HookConsumerWidget {
  const CreateSpaceDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaces = ref.watch(companyWorkspacesProvider);
    final companies = workspaces.valueOrNull?.where((c) => c.active).toList() ?? <CompanyWorkspaceDto>[];
    final selection = useState<CompanyWorkspaceDto?>(null);
    final company = selection.value;
    final canCreateInCompany =
        company != null && companies.any((c) => c.id == company.id) && !workspaces.hasError && !workspaces.isLoading;
    final name = useState('');
    final description = useState('');
    final trimmedName = name.value.trim();

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      constraints: const BoxConstraints.tightFor(width: 440),
      title: Text(context.t.spaces_create),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          TextField(
            onChanged: (value) => name.value = value,
            decoration: InputDecoration(labelText: context.t.name, hintText: context.t.spaces_create_name_hint),
            autofocus: true,
          ),
          if (workspaces.isLoading) const LinearProgressIndicator(),
          if (workspaces.hasError) ...[
            Text(context.t.snphotos_company_action_failed),
            TextButton(onPressed: () => ref.invalidate(companyWorkspacesProvider), child: Text(context.t.retry)),
          ],
          if (companies.isNotEmpty || company != null || workspaces.isLoading || workspaces.hasError) ...[
            DropdownButtonFormField<String>(
              initialValue: company?.id ?? '',
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.t.snphotos_space_scope,
                helper: company == null ? null : Text(context.t.snphotos_company_space_visibility),
              ),
              items: [
                DropdownMenuItem(value: '', child: Text(context.t.snphotos_personal_space)),
                if (company != null && !companies.any((c) => c.id == company.id))
                  DropdownMenuItem(
                    value: company.id,
                    enabled: false,
                    child: Text(company.name, overflow: TextOverflow.ellipsis),
                  ),
                for (final workspace in companies)
                  DropdownMenuItem(
                    value: workspace.id,
                    child: Text(
                      '${context.t.snphotos_plan_company} · ${workspace.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (id) => selection.value = companies.where((c) => c.id == id).firstOrNull,
            ),
          ],
          TextField(
            onChanged: (value) => description.value = value,
            decoration: InputDecoration(
              labelText: context.t.spaces_create_description_label,
              hintText: context.t.spaces_create_description_hint,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t.cancel)),
        TextButton(
          onPressed: trimmedName.isEmpty || (company != null && !canCreateInCompany)
              ? null
              : () => Navigator.of(context).pop((
                  name: trimmedName,
                  companyId: company?.id,
                  description: description.value.isEmpty ? null : description.value,
                )),
          child: Text(context.t.create),
        ),
      ],
    );
  }
}
