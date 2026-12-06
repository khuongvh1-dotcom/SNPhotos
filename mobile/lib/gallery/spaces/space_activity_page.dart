import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/spaces/space_activity_tile.dart';
import 'package:immich_mobile/gallery/spaces/space_sharing_page.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:openapi/api.dart';

class SpaceActivityPage extends ConsumerStatefulWidget {
  const SpaceActivityPage({super.key, required this.scope, required this.manager, required this.supportsFilters});
  final SpaceAdmissionScope scope;
  final bool manager;
  final bool supportsFilters;

  @override
  ConsumerState<SpaceActivityPage> createState() => _SpaceActivityPageState();
}

class _SpaceActivityPageState extends ConsumerState<SpaceActivityPage> {
  String _filter = 'all';
  int _historyVersion = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final provider = spaceAdmissionProvider(widget.scope);
    final admission = widget.manager ? ref.watch(provider) : null;
    final summary = admission?.hasError == true ? null : admission?.value;
    final options = <String, String>{
      'all': t.all,
      if (summary != null) 'pending': t.snphotos_join_requests,
      if (widget.supportsFilters) ...{
        if (summary != null) 'visits': t.snphotos_activity_link_visits,
        'sharing': t.snphotos_space_sharing,
        'members': t.members,
        'photos': t.photos,
        'albums': t.albums,
        'people': t.people,
        'settings': t.settings,
      },
    };
    final selected = options.containsKey(_filter) ? _filter : 'all';
    Future<void> refresh() async {
      setState(() => _historyVersion++);
      if (widget.manager) {
        try {
          ref.invalidate(provider);
          await ref.read(provider.future);
        } catch (_) {
          // The provider's error state exposes a retry.
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(t.spaces_recent_activity)),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (options.length > 1)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(selected),
                    initialValue: selected,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: t.filter),
                    items: [
                      for (final entry in options.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                    ],
                    onChanged: (next) {
                      if (next != null) {
                        setState(() => _filter = next);
                      }
                    },
                  ),
                ),
              ),
            if (selected == 'all' || selected == 'pending') ...[
              if (admission?.hasError == true)
                SliverToBoxAdapter(
                  child: TextButton(onPressed: () => ref.invalidate(provider), child: Text(t.retry)),
                ),
              if (summary != null && summary.requests.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text(
                      '${t.snphotos_join_requests} (${summary.requests.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: summary.requests.length,
                  itemBuilder: (ctx, i) {
                    final request = summary.requests[i];
                    return _RequestCard(
                      key: ValueKey(request.userId),
                      request: request,
                      company: summary.company,
                      onReview: (role) async {
                        try {
                          await ref
                              .read(sharedSpaceApiRepositoryProvider)
                              .reviewJoinRequest(widget.scope.spaceId, request.userId, role);
                        } finally {
                          if (mounted) {
                            await refresh();
                          }
                        }
                      },
                    );
                  },
                ),
              ] else if (selected == 'pending')
                SliverToBoxAdapter(child: ListTile(title: Text(t.snphotos_join_no_requests))),
            ],
            if (selected != 'pending')
              _History(
                key: ValueKey((selected, _historyVersion)),
                scope: widget.scope,
                manager: widget.manager,
                latestVisit: summary?.latestVisitId.orElse(null),
                category: selected == 'all' ? null : selected,
                showEmpty: selected != 'all' || (summary?.requests.isEmpty ?? true),
              ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatefulWidget {
  const _RequestCard({super.key, required this.request, required this.company, required this.onReview});
  final SpaceJoinLinkResponseDtoRequestsInner request;
  final bool company;
  final Future<void> Function(SpaceJoinReviewDtoRoleEnum?) onReview;
  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  var _role = SpaceJoinReviewDtoRoleEnum.contributor;
  bool _busy = false;

  Future<void> _review(SpaceJoinReviewDtoRoleEnum? role) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onReview(role);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t.snphotos_join_review_failed)));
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
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.request.name, style: Theme.of(context).textTheme.titleMedium),
            Text(widget.request.email),
            const SizedBox(height: 8),
            DropdownButtonFormField<SpaceJoinReviewDtoRoleEnum>(
              initialValue: _role,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: t.role,
                suffixIcon: IconButton(
                  tooltip: t.snphotos_join_role_guide,
                  icon: const Icon(Icons.info_outline),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _RoleGuide(selected: _role, company: widget.company),
                  ),
                ),
              ),
              items: [
                for (final role in SpaceJoinReviewDtoRoleEnum.values)
                  DropdownMenuItem(value: role, child: Text(spaceActivityRole(t, role.name))),
              ],
              onChanged: _busy
                  ? null
                  : (role) {
                      if (role != null) {
                        setState(() => _role = role);
                      }
                    },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(onPressed: _busy ? null : () => _review(_role), child: Text(t.snphotos_join_approve)),
                TextButton(onPressed: _busy ? null : () => _review(null), child: Text(t.snphotos_join_deny)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleGuide extends StatelessWidget {
  const _RoleGuide({required this.selected, required this.company});
  final SpaceJoinReviewDtoRoleEnum selected;
  final bool company;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final roles = <String, String>{
      'viewer': t.snphotos_join_viewer_info,
      'contributor': company
          ? '${t.snphotos_join_contributor_info}\n${t.snphotos_join_company_contributor_info}'
          : t.snphotos_join_contributor_info,
      'editor': t.snphotos_join_editor_info,
      'space_admin': '${t.snphotos_join_admin_info}\n${t.snphotos_company_space_admin_remove_info}',
      'owner': t.snphotos_join_owner_info,
    };
    return AlertDialog(
      title: Text(t.snphotos_join_role_guide),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final role in roles.entries)
            ListTile(
              selected: selected.name == role.key,
              title: Text(spaceActivityRole(t, role.key)),
              subtitle: Text(role.value),
            ),
          if (company) Text(t.snphotos_join_company_archive),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close))],
    );
  }
}

class _History extends ConsumerStatefulWidget {
  const _History({
    super.key,
    required this.scope,
    required this.manager,
    required this.latestVisit,
    required this.category,
    required this.showEmpty,
  });
  final SpaceAdmissionScope scope;
  final String? latestVisit;
  final bool manager;
  final String? category;
  final bool showEmpty;
  @override
  ConsumerState<_History> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<_History> {
  final _events = <SharedSpaceActivityResponseDto>[];
  int _offset = 0;
  bool _more = true;
  bool _loading = false;
  bool _failed = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    if (widget.manager) {
      _poll = Timer.periodic(const Duration(seconds: 30), (_) {
        if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
            ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_load(refresh: true));
        }
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(_History oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latestVisit != widget.latestVisit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _markSeen();
        }
      });
    }
  }

  void _markSeen() {
    final latest = widget.latestVisit;
    if (latest != null && _events.any((row) => row.id == latest)) {
      ref.read(seenSpaceVisitsProvider.notifier).mark(widget.scope, latest);
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final repo = ref.read(sharedSpaceApiRepositoryProvider);
      final fresh = <SharedSpaceActivityResponseDto>[];
      var offset = refresh ? 0 : _offset;
      late List<SharedSpaceActivityResponseDto> batch;
      do {
        batch = await repo.getActivity(widget.scope.spaceId, category: widget.category, offset: offset);
        if (!mounted) {
          return;
        }
        fresh.addAll(batch);
        offset += batch.length;
      } while (refresh && batch.length == 20 && offset < _offset);
      if (refresh) {
        _events.clear();
      }
      final ids = _events.map((row) => row.id).toSet();
      _events.addAll(fresh.where((row) => ids.add(row.id)));
      _offset = offset;
      _more = batch.length == 20;
      _markSeen();
    } on ApiException catch (error) {
      if (error.code == 403 || error.code == 404) {
        _events.clear();
        _offset = 0;
      }
      _failed = true;
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: _events.length + 1,
    itemBuilder: (context, i) {
      final t = context.t;
      if (i < _events.length) {
        return SpaceActivityTile(event: _events[i], previous: i == 0 ? null : _events[i - 1]);
      }
      if (_loading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_failed) {
        return Column(
          children: [
            Text(t.errors.error_loading_activities),
            TextButton(onPressed: _load, child: Text(t.retry)),
          ],
        );
      }
      if (_more) {
        return Center(
          child: TextButton(onPressed: _load, child: Text(t.spaces_load_more)),
        );
      }
      if (_events.isEmpty && widget.showEmpty) {
        return ListTile(title: Text(widget.category == null ? t.spaces_activity_none : t.no_results));
      }
      return const SizedBox.shrink();
    },
  );
}
