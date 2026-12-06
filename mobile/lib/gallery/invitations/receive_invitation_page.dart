import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/gallery/invitations/invitation_link.dart';
import 'package:immich_mobile/gallery/invitations/invitation_recipient.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/shared_space.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:openapi/api.dart';

class ReceiveInvitationPage extends ConsumerStatefulWidget {
  final Uri? uri;
  const ReceiveInvitationPage({super.key, this.uri});

  @override
  ConsumerState<ReceiveInvitationPage> createState() => _ReceiveInvitationPageState();
}

class _ReceiveInvitationPageState extends ConsumerState<ReceiveInvitationPage> {
  final _input = TextEditingController();
  InvitationLink? _link;
  InvitationResult? _result;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.uri != null && !InvitationLink.needsOrganizationCode(widget.uri)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_open(widget.uri.toString()));
        }
      });
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _open(String value) async {
    if (_busy) {
      return;
    }
    final api = ref.read(apiServiceProvider);
    final target = InvitationLink.needsOrganizationCode(widget.uri)
        ? widget.uri!
              .replace(pathSegments: [...widget.uri!.pathSegments.where((part) => part.isNotEmpty), value.trim()])
              .toString()
        : value;
    final link = InvitationLink.parse(target, endpoint: api.apiClient.basePath);
    if (link == null) {
      setState(() {
        _error = const FormatException();
        _link = null;
      });
      return;
    }
    _link = link;
    await _run(link, confirm: false);
  }

  Future<void> _run(InvitationLink link, {required bool confirm}) async {
    if (_busy) {
      return;
    }
    final accountId = ref.read(authProvider).userId;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final recipient = InvitationRecipient(ref.read(apiServiceProvider).apiClient);
      late final InvitationResult result;
      if (confirm) {
        await recipient.joinOrganization(link);
        result = InvitationResult(InvitationState.member, name: _result?.name);
      } else {
        result = await recipient.open(link, opened: _result?.state != InvitationState.pending);
      }
      if (!mounted || ref.read(authProvider).userId != accountId) {
        return;
      }
      setState(() => _result = result);
      if (result.state == InvitationState.member) {
        ref.invalidate(sharedSpacesProvider);
        ref.invalidate(companyWorkspacesProvider);
        if (link.spaceId case final id?) {
          unawaited(context.router.replace(SpaceDetailRoute(spaceId: id)));
        }
      }
    } catch (error) {
      if (mounted && ref.read(authProvider).userId == accountId) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String _errorText(Translations t, Object error) {
    if (error is InvitationServerMismatch) {
      return t.snphotos_invitation_server_mismatch;
    }
    if (error is FormatException && _link == null) {
      return t.snphotos_invite_unavailable;
    }
    final status = error is ApiException ? error.code : null;
    final organization = _link?.kind == InvitationKind.organization;
    if (status == 403) {
      return organization ? t.snphotos_org_invite_wrong_account : t.snphotos_space_email_account_error;
    }
    if (organization && status == 410) {
      return t.snphotos_org_invite_expired_help;
    }
    if (status == 400 || status == 404 || status == 410) {
      return organization ? t.snphotos_org_invite_invalid : t.snphotos_invite_request_new;
    }
    return t.snphotos_invite_load_failed;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final email = ref.watch(authProvider.select((auth) => auth.userEmail));
    final localizations = MaterialLocalizations.of(context);
    final result = _result;
    final error = _error;
    final link = _link;
    final organization = link?.kind == InvitationKind.organization;
    final canRetry =
        error != null &&
        link != null &&
        error is! InvitationServerMismatch &&
        (error is! ApiException || error.code >= 500 || error.code <= 0);
    return Scaffold(
      appBar: AppBar(title: Text(t.snphotos_open_invitation)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if ((widget.uri == null || InvitationLink.needsOrganizationCode(widget.uri)) && result == null) ...[
              TextField(
                controller: _input,
                enabled: !_busy,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.go,
                decoration: InputDecoration(
                  labelText: widget.uri == null ? t.snphotos_invitation_input : t.snphotos_invite_code,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: _open,
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _busy ? null : () => _open(_input.text), child: Text(t.open)),
              const SizedBox(height: 20),
            ],
            if (link != null) ...[
              Text(
                organization ? t.snphotos_org_invite_title : t.snphotos_space_invitation,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              if (result?.name case final name?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(name, style: Theme.of(context).textTheme.headlineSmall),
                ),
              if (email.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.email_outlined),
                  title: Text(t.snphotos_org_invite_account),
                  subtitle: Text(email),
                ),
              if (result?.inviter case final inviter? when inviter.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(t.snphotos_invited_by),
                  subtitle: Text(inviter),
                ),
              if (result?.expires?.toLocal() case final date?)
                Text(
                  t.snphotos_org_invite_expiry(
                    date:
                        '${localizations.formatFullDate(date)}, ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
                  ),
                ),
            ],
            if (_busy) const Center(child: CircularProgressIndicator()),
            if (error != null) ...[
              Text(_errorText(t, error), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              if (canRetry)
                TextButton(
                  onPressed: _busy ? null : () => _run(link, confirm: result?.state == InvitationState.ready),
                  child: Text(t.retry),
                ),
            ] else if (result != null && !_busy) ...[
              const SizedBox(height: 16),
              Text(switch (result.state) {
                InvitationState.ready => t.snphotos_org_invite_intro,
                InvitationState.member => organization ? t.snphotos_org_invite_accepted : t.snphotos_join_open,
                InvitationState.expired => t.snphotos_org_invite_expired_help,
                InvitationState.pending => t.snphotos_join_pending,
                InvitationState.denied => t.snphotos_join_denied,
                InvitationState.ineligible => t.snphotos_join_staff_only,
              }),
              const SizedBox(height: 12),
              if (result.state == InvitationState.ready)
                FilledButton(onPressed: () => _run(link!, confirm: true), child: Text(t.snphotos_org_invite_accept)),
              if (organization && result.state == InvitationState.member)
                FilledButton(onPressed: () => context.router.replace(const SpacesRoute()), child: Text(t.spaces)),
              if (result.state == InvitationState.pending)
                TextButton(onPressed: () => _run(link!, confirm: false), child: Text(t.refresh)),
            ],
          ],
        ),
      ),
    );
  }
}
