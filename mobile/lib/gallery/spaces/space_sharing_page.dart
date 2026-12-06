import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/store.model.dart';
import 'package:immich_mobile/entities/store.entity.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:openapi/api.dart';
import 'package:url_launcher/url_launcher.dart';

typedef SpaceAdmissionScope = ({String spaceId, String userId});
typedef _Action = SpaceJoinLinkActionDtoActionEnum;
typedef _Mode = SpaceJoinLinkActionDtoModeEnum;

/// One latest seen visit per signed-in account and Space, matching the web badge.
final seenSpaceVisitsProvider = NotifierProvider<SeenSpaceVisits, Map<String, String>>(SeenSpaceVisits.new);

class SeenSpaceVisits extends Notifier<Map<String, String>> {
  static String keyFor(SpaceAdmissionScope scope) => '${scope.userId}/${scope.spaceId}';

  @override
  Map<String, String> build() {
    final raw = Store.tryGet(StoreKey.spaceActivitySeenVisits);
    if (raw == null) {
      return {};
    }
    try {
      final values = jsonDecode(raw);
      if (values is Map<String, dynamic>) {
        return {
          for (final entry in values.entries)
            if (entry.value is String) entry.key: entry.value as String,
        };
      }
    } on FormatException {
      // The server is authoritative. Invalid local metadata simply restores the unread badge.
    }
    return {};
  }

  void mark(SpaceAdmissionScope scope, String id) {
    final key = keyFor(scope);
    if (state[key] != id) {
      state = {...state, key: id};
      unawaited(Store.put(StoreKey.spaceActivitySeenVisits, jsonEncode(state)));
    }
  }
}

/// Web also lets owners/admins read admission when named email invitations are disabled.
/// The protected summary endpoint decides whether to expose controls.
bool canReadSpaceAdmission(SharedSpaceResponseDto space, SharedSpaceRole role) =>
    space.canManageSharing.orElse(false) == true || role == SharedSpaceRole.owner || role == SharedSpaceRole.spaceAdmin;

final spaceAdmissionProvider = FutureProvider.autoDispose.family<SpaceJoinLinkResponseDto?, SpaceAdmissionScope>((
  ref,
  scope,
) async {
  Timer? timer;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    timer?.cancel();
  });
  final result = await ref.watch(sharedSpaceApiRepositoryProvider).getJoinLink(scope.spaceId);
  if (!disposed && result != null) {
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        ref.invalidateSelf();
      }
    });
  }
  return result;
});

class SpaceSharingPage extends ConsumerStatefulWidget {
  const SpaceSharingPage({super.key, required this.scope, required this.webBase});
  final SpaceAdmissionScope scope;
  final String? webBase;

  @override
  ConsumerState<SpaceSharingPage> createState() => _SpaceSharingPageState();
}

class _SpaceSharingPageState extends ConsumerState<SpaceSharingPage> {
  bool _busy = false;
  _Mode _newMode = _Mode.restricted;

  Uri? _url(String code) {
    final base = Uri.tryParse(widget.webBase ?? '');
    if (base == null || base.host.isEmpty || !{'http', 'https'}.contains(base.scheme)) {
      return null;
    }
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      pathSegments: [
        ...base.pathSegments.where((part) => part.isNotEmpty),
        'spaces',
        'join',
        widget.scope.spaceId,
        code,
      ],
    );
  }

  Future<void> _change(_Action action, {_Mode? mode}) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    final t = context.t;
    final provider = spaceAdmissionProvider(widget.scope);
    try {
      if (action == _Action.pause || action == _Action.replace) {
        final pause = action == _Action.pause;
        final accepted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(pause ? t.snphotos_join_pause : t.snphotos_join_replace),
            content: Text(pause ? t.snphotos_join_pause_confirm : t.snphotos_join_replace_confirm),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t.confirm)),
            ],
          ),
        );
        if (accepted != true || !mounted) {
          return;
        }
      }
      await ref
          .read(sharedSpaceApiRepositoryProvider)
          .updateJoinLink(
            widget.scope.spaceId,
            SpaceJoinLinkActionDto(
              action: action,
              mode: mode == null ? const Optional.absent() : Optional.present(mode),
            ),
          );
      if (mounted) {
        ref.invalidate(provider);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              action == _Action.create ? t.snphotos_space_link_create_error : t.snphotos_space_link_update_error,
            ),
          ),
        );
        ref.invalidate(provider);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final provider = spaceAdmissionProvider(widget.scope);
    return Scaffold(
      appBar: AppBar(title: Text(t.snphotos_space_sharing)),
      body: ref
          .watch(provider)
          .when(
            skipLoadingOnRefresh: false,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(onPressed: () => ref.invalidate(provider), child: Text(t.retry)),
            ),
            data: (summary) {
              if (summary == null) {
                return Center(child: Text(t.not_available));
              }
              final link = summary.link;
              final linkMode = link?.mode.orElse(null);
              final supportsModes = summary.supportsLinkModes.orElse(false) == true || linkMode != null;
              final mode = link == null
                  ? _newMode
                  : linkMode == SpaceJoinLinkResponseDtoLinkModeEnum.public
                  ? _Mode.public
                  : _Mode.restricted;
              final url = link == null ? null : _url(link.code);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(t.snphotos_join_single, style: Theme.of(context).textTheme.titleLarge),
                  if (link != null) Text(link.enabled ? t.snphotos_join_enabled : t.snphotos_join_paused),
                  const SizedBox(height: 16),
                  if (supportsModes)
                    DropdownButtonFormField<_Mode>(
                      key: ValueKey((mode, _busy)),
                      initialValue: mode,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: t.snphotos_join_mode),
                      items: [
                        DropdownMenuItem(value: _Mode.restricted, child: Text(t.snphotos_join_restricted)),
                        DropdownMenuItem(value: _Mode.public, child: Text(t.snphotos_join_public)),
                      ],
                      onChanged: _busy
                          ? null
                          : (next) {
                              if (next == null || next == mode) {
                                return;
                              }
                              if (link == null) {
                                setState(() => _newMode = next);
                              } else {
                                unawaited(_change(_Action.setMode, mode: next));
                              }
                            },
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      mode == _Mode.public
                          ? (summary.company
                                ? t.snphotos_join_public_company_rule
                                : t.snphotos_join_public_personal_rule)
                          : (summary.company ? t.snphotos_join_company_rule : t.snphotos_join_personal_rule),
                    ),
                  ),
                  if (link == null)
                    FilledButton(
                      onPressed: _busy ? null : () => _change(_Action.create, mode: supportsModes ? mode : null),
                      child: Text(t.snphotos_space_invite_create),
                    )
                  else ...[
                    if (url != null) SelectableText(url.toString()),
                    Text('${t.snphotos_invited_by} · ${link.issuerName}'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          icon: const Icon(Icons.copy),
                          onPressed: !link.enabled || url == null || _busy
                              ? null
                              : () async {
                                  await Clipboard.setData(ClipboardData(text: url.toString()));
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(
                                      context,
                                    ).showSnackBar(SnackBar(content: Text(t.copied_to_clipboard)));
                                  }
                                },
                          label: Text(t.copy_link),
                        ),
                        if (url != null && link.enabled)
                          TextButton(
                            onPressed: () async {
                              try {
                                if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
                                  return;
                                }
                              } catch (_) {}
                              if (context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(SnackBar(content: Text(t.errors.something_went_wrong)));
                              }
                            },
                            child: Text(t.snphotos_join_preview),
                          ),
                        OutlinedButton(
                          onPressed: _busy ? null : () => _change(link.enabled ? _Action.pause : _Action.resume),
                          child: Text(link.enabled ? t.snphotos_join_pause : t.snphotos_join_resume),
                        ),
                        OutlinedButton(
                          onPressed: _busy ? null : () => _change(_Action.replace),
                          child: Text(t.snphotos_join_replace),
                        ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
    );
  }
}
