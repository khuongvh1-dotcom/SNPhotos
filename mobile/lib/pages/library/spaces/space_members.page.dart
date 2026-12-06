import 'dart:async';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/extensions/build_context_extensions.dart';
import 'package:immich_mobile/gallery/spaces/space_email_invitation_dialog.dart';
import 'package:immich_mobile/gallery/spaces/space_member_permissions.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/shared_space.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:immich_mobile/utils/url_helper.dart';
import 'package:immich_mobile/widgets/common/immich_toast.dart';
import 'package:openapi/api.dart';

@RoutePage()
class SpaceMembersPage extends HookConsumerWidget {
  final String spaceId;

  const SpaceMembersPage({super.key, required this.spaceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String roleLabel(SharedSpaceRole role) => switch (role) {
      SharedSpaceRole.owner => context.t.owner,
      SharedSpaceRole.spaceAdmin => context.t.snphotos_role_space_admin,
      SharedSpaceRole.editor => context.t.edit,
      SharedSpaceRole.contributor => context.t.add,
      SharedSpaceRole.viewer => context.t.view,
    };

    final membersAsync = ref.watch(sharedSpaceMembersProvider(spaceId));
    final currentUser = ref.watch(currentUserProvider);
    // Null while loading / on error: the helpers then fall back to owner-only, like an older server.
    final space = ref.watch(sharedSpaceProvider(spaceId)).valueOrNull;

    SharedSpaceMemberResponseDto? getCurrentMember(List<SharedSpaceMemberResponseDto> members) {
      return members.where((m) => m.userId == currentUser?.id).firstOrNull;
    }

    Future<void> removeMember(SharedSpaceMemberResponseDto member) async {
      final isLeaving = member.userId == currentUser?.id;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isLeaving ? ctx.t.spaces_leave : ctx.t.spaces_remove_member),
          content: Text(
            isLeaving
                ? ctx.t.spaces_leave_this_space_confirmation
                : ctx.t.spaces_remove_member_confirmation(name: member.name),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(ctx.t.cancel)),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
              child: Text(isLeaving ? ctx.t.leave : ctx.t.remove),
            ),
          ],
        ),
      );

      if (confirmed == true) {
        try {
          await ref.read(sharedSpaceApiRepositoryProvider).removeMember(spaceId, member.userId);
          // Only refetch the member list if we removed SOMEONE ELSE. When the
          // current user just left, hitting GET /shared-spaces/{id}/members
          // triggers a 403 "Not a member of this space" because the backend
          // permission check correctly rejects us. The spaces list is always
          // safe to refresh.
          if (!isLeaving) {
            ref.invalidate(sharedSpaceMembersProvider(spaceId));
          }
          ref.invalidate(sharedSpacesProvider);
          if (isLeaving && context.mounted) {
            // Signal to SpaceDetailPage that we just left, so it can pop
            // itself without trying to re-fetch this (now inaccessible) space.
            await context.maybePop<String>('left');
          } else if (context.mounted) {
            ImmichToast.show(
              context: context,
              msg: context.t.spaces_activity_was_removed(name: member.name),
              toastType: ToastType.success,
            );
          }
        } catch (e) {
          if (context.mounted) {
            ImmichToast.show(context: context, msg: context.t.errors.error_removing_member, toastType: ToastType.error);
          }
        }
      }
    }

    Future<void> updateRole(SharedSpaceMemberResponseDto member, SharedSpaceRole newRole) async {
      try {
        await ref.read(sharedSpaceApiRepositoryProvider).updateMember(spaceId, member.userId, newRole);
        ref.invalidate(sharedSpaceMembersProvider(spaceId));
        if (context.mounted) {
          ImmichToast.show(
            context: context,
            msg: context.t.spaces_changed_role(name: member.name, role: roleLabel(newRole)),
            toastType: ToastType.success,
          );
        }
      } catch (e) {
        if (context.mounted) {
          ImmichToast.show(
            context: context,
            msg: context.t.errors.error_updating_member_role,
            toastType: ToastType.error,
          );
        }
      }
    }

    void showMemberActions(
      SharedSpaceMemberResponseDto member, {
      required bool mayRemove,
      required bool mayLeave,
      required bool mayChangeRole,
      required bool isOwner,
    }) {
      unawaited(
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(member.name, style: context.textTheme.titleMedium),
                ),
                if (mayChangeRole)
                  for (final (role, icon) in [
                    (SharedSpaceRole.viewer, Icons.visibility_outlined),
                    (SharedSpaceRole.contributor, Icons.add_photo_alternate_outlined),
                    (SharedSpaceRole.editor, Icons.edit_outlined),
                    if (isOwner) (SharedSpaceRole.spaceAdmin, Icons.admin_panel_settings_outlined),
                  ])
                    ListTile(
                      leading: Icon(icon),
                      title: Text(roleLabel(role)),
                      trailing: member.role == role ? const Icon(Icons.check) : null,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        unawaited(updateRole(member, role));
                      },
                    ),
                if (mayRemove) ...[
                  const Divider(),
                  ListTile(
                    leading: Icon(Icons.person_remove_outlined, color: Theme.of(ctx).colorScheme.error),
                    title: Text(ctx.t.remove_from_space, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      unawaited(removeMember(member));
                    },
                  ),
                ],
                if (mayLeave)
                  ListTile(
                    leading: Icon(Icons.exit_to_app, color: Theme.of(ctx).colorScheme.error),
                    title: Text(ctx.t.spaces_leave, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      unawaited(removeMember(member));
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.members),
        centerTitle: false,
        actions: [
          membersAsync.when(
            data: (members) {
              final currentMember = getCurrentMember(members);
              if (canAddSpaceMembers(space, currentMember?.role)) {
                return IconButton(
                  icon: const Icon(Icons.person_add_outlined),
                  onPressed: () async {
                    final repository = ref.read(sharedSpaceApiRepositoryProvider);
                    final sent = await showDialog<bool>(
                      context: context,
                      builder: (_) => SpaceEmailInvitationDialog(
                        roles: (space?.memberInvitationRoles.orElse(null) ?? [])
                            .map((role) => SpaceEmailInvitationDtoRoleEnum.fromJson(role.toJson()))
                            .whereType<SpaceEmailInvitationDtoRoleEnum>()
                            .toList(),
                        onInvite: space?.emailInvitationsEnabled.orElse(false) == true
                            ? (email, role) => role == null
                                  ? repository.inviteMemberByEmail(spaceId, email)
                                  : repository.inviteMemberByEmail(spaceId, email, role: role)
                            : null,
                        onCreateLink: space?.manualMemberInvitationsEnabled.orElse(false) == true
                            ? (email, role) async {
                                final external = ref.read(serverInfoProvider).serverConfig.externalDomain;
                                final base = external.isNotEmpty ? external : getServerUrl();
                                final uri = Uri.tryParse(base ?? '');
                                if (uri == null || !uri.hasAuthority || !const {'http', 'https'}.contains(uri.scheme)) {
                                  throw StateError('Missing server URL');
                                }
                                final code = await repository.createNamedInvitation(spaceId, email, role: role);
                                return '${uri.toString().replaceFirst(RegExp(r'/+$'), '')}/spaces/invitation/${Uri.encodeComponent(spaceId)}/${Uri.encodeComponent(code)}';
                              }
                            : null,
                      ),
                    );
                    if (sent == true && context.mounted) {
                      ImmichToast.show(
                        context: context,
                        msg: context.t.snphotos_space_email_sent,
                        toastType: ToastType.success,
                      );
                    }
                  },
                  tooltip: context.t.spaces_add_member,
                );
              }
              return const SizedBox.shrink();
            },
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: membersAsync.when(
        data: (members) {
          final currentMember = getCurrentMember(members);
          final isOwner = currentMember?.role == SharedSpaceRole.owner;
          final isSpaceAdmin = currentMember?.role == SharedSpaceRole.spaceAdmin;
          final canChangeRoles = canChangeSpaceRoles(space, currentMember?.role);
          final canRemoveMembers = isOwner || (isSpaceAdmin && space?.isCompanySpace.orElse(false) == true);

          return ListView.builder(
            itemCount: members.length,
            itemBuilder: (context, index) {
              final member = members[index];
              final isSelf = member.userId == currentUser?.id;
              final isOtherMember = !isSelf && member.userId != space?.createdById;
              final isContentMember = member.role != SharedSpaceRole.owner && member.role != SharedSpaceRole.spaceAdmin;
              final mayChangeRole = canChangeRoles && isOtherMember && (isOwner || isContentMember);
              final mayRemove = canRemoveMembers && isOtherMember && (isOwner || isContentMember);
              final mayLeave = !isOwner && isSelf;
              return ListTile(
                leading: CircleAvatar(child: Text(member.name.isNotEmpty ? member.name[0].toUpperCase() : '?')),
                title: Text(member.name),
                subtitle: Text(member.email),
                trailing: Chip(
                  label: Text(roleLabel(member.role), style: context.textTheme.labelSmall),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
                onTap: mayChangeRole || mayRemove || mayLeave
                    ? () => showMemberActions(
                        member,
                        mayRemove: mayRemove,
                        mayLeave: mayLeave,
                        mayChangeRole: mayChangeRole,
                        isOwner: isOwner,
                      )
                    : null,
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(context.t.spaces_members_load_failed(error: '$error'))),
      ),
    );
  }
}
