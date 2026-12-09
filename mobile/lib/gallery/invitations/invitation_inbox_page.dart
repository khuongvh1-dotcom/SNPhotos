import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/gallery/invitations/invitation_link.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/shared_space.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:openapi/api.dart';

final inboxInvitationsProvider = FutureProvider.autoDispose<List<InboxInvitationDto>>((ref) async {
  ref.watch(authProvider.select((auth) => (auth.userId, auth.userEmail, auth.isAuthenticated)));
  final items = await ref.watch(apiServiceProvider).usersApi.getMyInboxInvitations();
  if (items == null) {
    throw const FormatException();
  }
  return items;
});

class InvitationInboxPage extends ConsumerStatefulWidget {
  const InvitationInboxPage({super.key});

  @override
  ConsumerState<InvitationInboxPage> createState() => _InvitationInboxPageState();
}

class _InvitationInboxPageState extends ConsumerState<InvitationInboxPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(inboxInvitationsProvider);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final _joining = <String>{};

  Future<void> _refresh() async {
    try {
      ref.invalidate(inboxInvitationsProvider);
      await ref.read(inboxInvitationsProvider.future);
    } catch (_) {
      // The provider renders the error and keeps the link entry available.
    }
  }

  Future<void> _join(InboxInvitationDto item) async {
    if (!_joining.add(item.invitationId)) {
      return;
    }
    setState(() {});
    final auth = ref.read(authProvider);
    final api = ref.read(apiServiceProvider).usersApi;
    final isSpace = item.kind == InboxInvitationDtoKindEnum.space;
    try {
      if (isSpace) {
        await api.acceptInboxSpaceInvitation(item.targetId, InboxSpaceAcceptDto(invitationId: item.invitationId));
      } else {
        await api.acceptInboxOrganizationInvitation(item.invitationId);
      }
      if (!mounted || ref.read(authProvider).userId != auth.userId) {
        return;
      }
      ref.invalidate(sharedSpacesProvider);
      ref.invalidate(companyWorkspacesProvider);
      ref.invalidate(inboxInvitationsProvider);
      if (isSpace) {
        unawaited(context.router.replace(SpaceDetailRoute(spaceId: item.targetId)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t.snphotos_org_invite_accepted)));
      }
    } catch (error) {
      if (!mounted || ref.read(authProvider).userId != auth.userId) {
        return;
      }
      final stale = error is ApiException && [403, 404, 410].contains(error.code);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(stale ? context.t.snphotos_invite_unavailable : context.t.snphotos_invite_load_failed)),
      );
      if (stale) {
        ref.invalidate(inboxInvitationsProvider);
      }
    } finally {
      if (mounted) {
        setState(() => _joining.remove(item.invitationId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final items = ref.watch(inboxInvitationsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.snphotos_invitation_inbox)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              ...items.when(
                skipLoadingOnRefresh: false,
                data: (rows) => [
                  if (rows.isEmpty) _InboxStatus(Icons.drafts_outlined, t.snphotos_inbox_empty),
                  for (final row in rows)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                child: Icon(
                                  row.kind == InboxInvitationDtoKindEnum.space
                                      ? Icons.workspaces_outline
                                      : Icons.business_outlined,
                                ),
                              ),
                              title: Text(row.name),
                              subtitle: Text(
                                row.kind == InboxInvitationDtoKindEnum.space
                                    ? t.snphotos_space_invitation
                                    : t.snphotos_org_invite_title,
                              ),
                            ),
                            Text('${t.snphotos_invited_by} · ${row.inviterName}'),
                            const SizedBox(height: 4),
                            Text(
                              t.snphotos_org_invite_expiry(
                                date: MaterialLocalizations.of(context).formatMediumDate(row.expiresAt.toLocal()),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: FilledButton(
                                onPressed: _joining.contains(row.invitationId) ? null : () => _join(row),
                                child: Text(t.snphotos_inbox_join),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                loading: () => [
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
                error: (error, _) => [
                  _InboxStatus(Icons.mail_outline, switch (error) {
                    ApiException(code: 403) => t.snphotos_inbox_verify,
                    ApiException(code: 404) => t.snphotos_inbox_use_link,
                    _ => t.snphotos_invite_load_failed,
                  }),
                  if (error is! ApiException || error.code != 404)
                    TextButton(onPressed: _refresh, child: Text(t.retry)),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  await context.router.push(const NamedRoute(manualInvitationRouteName));
                  if (mounted) {
                    ref.invalidate(inboxInvitationsProvider);
                  }
                },
                icon: const Icon(Icons.link),
                label: Text(t.snphotos_inbox_open_link),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InboxStatus extends StatelessWidget {
  const _InboxStatus(this.icon, this.message);
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
    child: Column(
      children: [
        Icon(icon, size: 36, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}
