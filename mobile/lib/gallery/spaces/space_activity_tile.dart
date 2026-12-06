import 'package:flutter/material.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/presentation/widgets/images/thumbnail.widget.dart';
import 'package:openapi/api.dart';

String spaceActivityRole(Translations t, Object? role) => switch (role) {
  'owner' => t.owner,
  'space_admin' => t.snphotos_role_space_admin,
  'editor' => t.edit,
  'contributor' => t.add,
  'viewer' => t.view,
  _ => t.spaces_role_member,
};

String _description(Translations t, SharedSpaceActivityResponseDto row) {
  final data = row.data;
  final actor = row.userName.orElse(null) ?? t.spaces_activity_someone;
  final count = int.tryParse('${data['count']}') ?? 0;
  final person = data['personName'] ?? '';
  final album = data['albumName'] ?? '';
  final role = spaceActivityRole(t, data['role']);
  final inviter = data['invitedByName'];
  return switch (row.type) {
    'asset_add' => t.spaces_activity_added_photos(name: actor, count: count),
    'asset_remove' => t.spaces_activity_removed_photos(name: actor, count: count),
    'asset_edit' => t.spaces_activity_edited_photos(name: actor, count: count),
    'member_join' when inviter is String && inviter.isNotEmpty => t.spaces_activity_added_member_as(
      inviter: inviter,
      name: actor,
      role: role,
    ),
    'member_join' => t.spaces_activity_joined_as(name: actor, role: role),
    'member_leave' => t.spaces_activity_left_space(name: actor),
    'member_remove' => t.snphotos_activity_removed_member(
      name: actor,
      target: data['removedUserName'] ?? data['removedUserEmail'] ?? data['removedUserId'] ?? t.spaces_activity_someone,
    ),
    'member_role_change' => t.spaces_activity_changed_role(name: actor, role: spaceActivityRole(t, data['newRole'])),
    'join_link_create' => t.snphotos_activity_link_create(name: actor),
    'join_link_open' =>
      row.userId.orElse(null) == null
          ? t.snphotos_activity_guest_link_open
          : t.snphotos_activity_link_open(name: actor),
    'join_link_mode' => t.snphotos_activity_link_mode(name: actor),
    'join_link_replace' => t.snphotos_activity_link_replace(name: actor),
    'join_link_pause' => t.snphotos_activity_link_pause(name: actor),
    'join_link_resume' => t.snphotos_activity_link_resume(name: actor),
    'join_request_denied' => t.snphotos_activity_request_denied(name: actor),
    'cover_change' => t.spaces_activity_set_cover(name: actor),
    'space_rename' => t.spaces_renamed(oldName: data['oldName'] ?? '', newName: data['newName'] ?? ''),
    'space_color_change' => t.spaces_changed_color,
    'album_link' => t.spaces_activity_linked_album(name: actor, albumName: album),
    'album_unlink' => t.spaces_activity_unlinked_album(name: actor, albumName: album),
    'person_update' => t.spaces_activity_updated_person(name: actor, personName: person),
    'person_delete' => t.spaces_activity_deleted_person(name: actor, personName: person),
    'person_merge' => t.spaces_activity_merged_people(name: actor, count: count, personName: person),
    'person_face_assign' => t.spaces_activity_assigned_faces(name: actor, count: count),
    'person_face_detach' => t.spaces_activity_unassigned_faces(name: actor, count: count),
    _ => t.spaces_activity_default(name: actor),
  };
}

class SpaceActivityTile extends StatelessWidget {
  const SpaceActivityTile({super.key, required this.event, this.previous});
  final SharedSpaceActivityResponseDto event;
  final SharedSpaceActivityResponseDto? previous;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final localizations = MaterialLocalizations.of(context);
    final date = DateTime.tryParse(event.createdAt)?.toLocal();
    final prior = DateTime.tryParse(previous?.createdAt ?? '')?.toLocal();
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final time = date == null ? '' : localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date));
    final summary = _description(t, event);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (date != null && !DateUtils.isSameDay(date, prior))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              DateUtils.isSameDay(date, now)
                  ? t.spaces_activity_today
                  : DateUtils.isSameDay(date, yesterday)
                  ? t.spaces_activity_yesterday
                  : localizations.formatFullDate(date),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ListTile(
          title: Text(summary),
          subtitle: Text(time),
          trailing: const Icon(Icons.info_outline),
          onTap: () => showDialog<void>(
            context: context,
            builder: (ctx) => _ActivityDetails(
              event: event,
              summary: summary,
              timestamp: date == null ? event.createdAt : '${localizations.formatFullDate(date)} $time',
            ),
          ),
        ),
      ],
    );
  }
}

class _ActivityDetails extends StatelessWidget {
  const _ActivityDetails({required this.event, required this.summary, required this.timestamp});
  final SharedSpaceActivityResponseDto event;
  final String summary;
  final String timestamp;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final data = event.data;
    String? details(List<Object?> parts) {
      final values = parts.whereType<String>().where((part) => part.isNotEmpty);
      return values.isEmpty ? null : values.join('\n');
    }

    String? role(Object? value) => value == null ? null : spaceActivityRole(t, value);
    String? color(Object? value) => value is String ? t.snphotos_space_color_name(color: value) : null;
    final guest = event.type == 'join_link_open' && event.userId.orElse(null) == null;
    final ids = data['assetIds'];
    final fields = <String, Object?>{
      t.date_and_time: timestamp,
      t.snphotos_activity_actor: details([
        event.userName.orElse(null) ?? (guest ? t.snphotos_activity_guest : t.spaces_activity_someone),
        event.userEmail.orElse(null),
        event.userId.orElse(null),
      ]),
      t.snphotos_activity_target: details([
        data['removedUserName'],
        data['removedUserEmail'],
        data['removedUserId'] ?? data['targetUserId'],
      ]),
      t.snphotos_activity_inviter: details([data['invitedByName'], data['invitedById']]),
      t.role: role(data['removedRole'] ?? data['role']),
      t.snphotos_activity_before: role(data['oldRole']) ?? data['oldName'] ?? color(data['oldColor']),
      t.snphotos_activity_after: role(data['newRole']) ?? data['newName'] ?? color(data['newColor']),
      if (data['mode'] == 'public' || data['mode'] == 'restricted')
        t.snphotos_join_mode: data['mode'] == 'public' ? t.snphotos_join_public : t.snphotos_join_restricted,
      t.snphotos_activity_count: data['count'],
      t.album: details([data['albumName'], data['albumId']]),
      t.person: details([data['personName'], data['personId']]),
      t.media: ids is List ? ids.whereType<String>().join(', ') : data['assetId'],
      if (data['bulk'] == true) t.snphotos_activity_bulk: t.yes,
      if (data['truncated'] == true) t.snphotos_activity_truncated: t.yes,
      if (data.containsKey('activityRole'))
        t.snphotos_activity_origin: data['activityRole'] == 'propagated'
            ? t.snphotos_activity_propagated
            : t.snphotos_activity_local,
    };
    return AlertDialog(
      title: Text(t.snphotos_activity_details),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(summary),
          for (final entry in fields.entries)
            if (entry.value != null && entry.value.toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.key, style: Theme.of(context).textTheme.labelMedium),
                    SelectableText(entry.value.toString()),
                  ],
                ),
              ),
          if (data['currentProfile'] == true) Text(t.snphotos_activity_current_profile),
          if (ids is List && (event.type == 'asset_add' || event.type == 'asset_edit'))
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final id in ids.whereType<String>().take(4))
                  SizedBox.square(
                    dimension: 48,
                    child: Thumbnail.remote(remoteId: id, thumbhash: ''),
                  ),
              ],
            ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close))],
    );
  }
}
