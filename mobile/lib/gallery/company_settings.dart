import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/company_allocation_dialog.dart';
import 'package:immich_mobile/gallery/company_billing_profile.dart';
import 'package:immich_mobile/gallery/company_invitation_dialog.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/utils/bytes_units.dart';
import 'package:openapi/api.dart';

extension on CompanyWorkspaceDto {
  bool get hasEmployeeInvitations => active && supportsEmployeeInvitations.orElse(false) == true;
}

class CompanySettings extends ConsumerStatefulWidget {
  const CompanySettings({super.key});

  @override
  ConsumerState<CompanySettings> createState() => _CompanySettingsState();
}

class _CompanySettingsState extends ConsumerState<CompanySettings> {
  final companyName = TextEditingController();
  bool busy = false;
  final management = <String, CompanyManagementDto>{};
  String? message;

  @override
  void dispose() {
    companyName.dispose();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() operation) async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await operation();
      if (mounted) {
        ref.invalidate(companyWorkspacesProvider);
      }
    } catch (_) {
      if (mounted) {
        setState(() => message = context.t.snphotos_company_action_failed);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> _members(CompanyWorkspaceDto company, {bool reload = false}) async {
    try {
      final provider = companyManagementProvider(company.id);
      final overview = reload || ref.read(provider).hasError
          ? await ref.refresh(provider.future)
          : await ref.read(provider.future);
      if (overview != null && mounted) {
        setState(() => management[company.id] = overview);
      }
    } on ApiException catch (error) {
      if (error.code != 404) {
        rethrow;
      }
      if (mounted) {
        setState(() {
          management.remove(company.id);
          message = context.t.snphotos_company_management_unavailable;
        });
      }
    }
  }

  Future<void> _allocate(CompanyWorkspaceDto company, CompanyManagementDtoMembersInner member) async {
    final t = context.t;
    final result = await showDialog<int>(
      context: context,
      builder: (_) =>
          CompanyAllocationDialog(name: member.name, limitBytes: member.limitBytes, usedBytes: member.usedBytes),
    );
    if (!mounted || result == null) {
      return;
    }
    await _perform(() async {
      try {
        await ref
            .read(apiServiceProvider)
            .usersApi
            .setCompanyMemberAllocation(company.id, member.userId, CompanyMemberLimitDto(limitBytes: result));
        if (mounted) {
          await _members(company, reload: true);
        }
      } on ApiException {
        if (mounted) {
          setState(() => message = t.snphotos_allocation_failed);
        }
      }
    });
  }

  Future<void> _remove(CompanyWorkspaceDto company, String id, String name) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t.remove),
        content: Text(ctx.t.snphotos_remove_employee_confirm(name: name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t.remove)),
        ],
      ),
    );
    if (yes != true || !mounted) {
      return;
    }
    await _perform(() async {
      await ref.read(apiServiceProvider).usersApi.removeCompanyMember(company.id, id);
      if (mounted) {
        await _members(company, reload: true);
      }
    });
  }

  Future<void> _invite(String companyId, [String? email]) async {
    final api = ref.read(apiServiceProvider).usersApi;
    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CompanyInvitationDialog(
        email: email,
        send: (value) async {
          await api.inviteCompanyEmployee(companyId, CompanyEmployeeInviteDto(email: value));
        },
      ),
    );
    if (!mounted || sent != true) {
      return;
    }
    ref.invalidate(companyInvitationsProvider(companyId));
    setState(() => message = context.t.snphotos_org_invite_queued);
  }

  Future<void> _rename(CompanyWorkspaceDto company) async {
    String name = company.name;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(ctx.t.snphotos_org_rename),
          scrollable: true,
          content: TextFormField(
            initialValue: company.name,
            autofocus: true,
            maxLength: 150,
            decoration: InputDecoration(labelText: ctx.t.snphotos_company_name),
            onChanged: (value) => update(() => name = value.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t.cancel)),
            FilledButton(
              onPressed: name.isEmpty || name == company.name ? null : () => Navigator.pop(ctx, name),
              child: Text(ctx.t.save),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      await _perform(
        () => ref.read(apiServiceProvider).usersApi.updateCompanyName(company.id, CompanyCreateDto(name: result)),
      );
    }
  }

  Widget _invitations(String companyId) {
    final t = context.t;
    final provider = companyInvitationsProvider(companyId);
    return ref
        .watch(provider)
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => ListTile(
            title: Text(t.snphotos_org_invite_list_failed),
            trailing: IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: t.refresh,
              onPressed: () => ref.invalidate(provider),
            ),
          ),
          data: (items) => Column(
            children: [
              for (final item in items)
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text(item.email),
                  subtitle: Text(
                    [
                      item.status == CompanyEmployeeInvitationDtoStatusEnum.expired
                          ? t.snphotos_org_invite_expired
                          : t.snphotos_org_invite_pending,
                      t.snphotos_org_invite_expiry(
                        date: MaterialLocalizations.of(context).formatMediumDate(item.expiresAt.toLocal()),
                      ),
                    ].join(' · '),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.forward_to_inbox),
                    tooltip: t.snphotos_org_invite_resend,
                    onPressed: () => _invite(companyId, item.email),
                  ),
                ),
            ],
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final plan = ref.watch(businessAccountProvider);
    if (plan.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (plan.valueOrNull != true) {
      return const SizedBox.shrink();
    }
    final api = ref.watch(apiServiceProvider).usersApi;
    final workspaces = ref.watch(companyWorkspacesProvider);
    final companies = workspaces.valueOrNull?.where((company) => company.isOwner).toList() ?? <CompanyWorkspaceDto>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (busy || workspaces.isLoading) const LinearProgressIndicator(),
        if (message != null || workspaces.hasError) Text(message ?? t.snphotos_company_action_failed),
        if (workspaces.valueOrNull != null && !workspaces.hasError && companies.isEmpty) ...[
          TextField(
            controller: companyName,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: t.snphotos_company_name),
          ),
          TextButton(
            onPressed: busy || companyName.text.trim().isEmpty
                ? null
                : () => _perform(() async {
                    await api.createCompany(CompanyCreateDto(name: companyName.text.trim()));
                    if (mounted) {
                      companyName.clear();
                    }
                  }),
            child: Text(t.snphotos_create_company),
          ),
        ],
        for (final company in companies) ...[
          ListTile(
            title: Text(company.name),
            leading: const Icon(Icons.business),
            subtitle: Text(t.snphotos_plan_company),
            trailing: company.hasEmployeeInvitations
                ? IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: t.snphotos_org_rename,
                    onPressed: busy ? null : () => _rename(company),
                  )
                : null,
          ),
          if (company.hasEmployeeInvitations)
            TextButton(onPressed: busy ? null : () => _invite(company.id), child: Text(t.snphotos_invite_staff)),
          if (company.active) CompanyBillingProfileTile(companyId: company.id),
          if (company.hasEmployeeInvitations)
            ListTile(
              title: Text(t.members),
              subtitle: ref.watch(companyManagementProvider(company.id)).hasError
                  ? Text(t.snphotos_company_action_failed)
                  : null,
              trailing: ref.watch(companyManagementProvider(company.id)).hasError
                  ? IconButton(
                      tooltip: t.refresh,
                      icon: const Icon(Icons.refresh),
                      onPressed: () => ref.invalidate(companyManagementProvider(company.id)),
                    )
                  : null,
            )
          else
            TextButton(onPressed: busy ? null : () => _perform(() => _members(company)), child: Text(t.members)),
          if (company.hasEmployeeInvitations
                  ? ref.watch(companyManagementProvider(company.id)).valueOrNull
                  : management[company.id]
              case final overview?) ...[
            ListTile(
              title: Text(t.snphotos_company_capacity),
              subtitle: Text(overview.quotaBytes == null ? t.unlimited : formatBytes(overview.quotaBytes!)),
            ),
            for (final line in [
              (t.snphotos_used_storage, overview.usedBytes),
              (t.snphotos_allocated, overview.allocatedBytes),
              (t.snphotos_available_allocation, overview.availableBytes),
            ])
              ListTile(
                dense: true,
                title: Text(line.$1),
                trailing: Text(line.$2 == null ? t.unlimited : formatBytes(line.$2!)),
              ),
            if (overview.members.isEmpty) Text(t.snphotos_no_staff),
            for (final member in overview.members)
              ListTile(
                title: Text(member.name),
                subtitle: Text(
                  '${member.email}\n${t.storage_usage(used: formatBytes(member.usedBytes), available: formatBytes(member.limitBytes))}',
                ),
                onTap: !company.active || busy ? null : () => _allocate(company, member),
                trailing: Wrap(
                  children: [
                    IconButton(
                      tooltip: t.snphotos_org_allowance,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: !company.active || busy ? null : () => _allocate(company, member),
                    ),
                    IconButton(
                      tooltip: t.remove,
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: busy ? null : () => _remove(company, member.userId, member.name),
                    ),
                  ],
                ),
              ),
          ],
          if (company.hasEmployeeInvitations) _invitations(company.id),
          const Divider(),
        ],
      ],
    );
  }
}
