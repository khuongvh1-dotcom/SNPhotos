import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/invitations/invitation_inbox_page.dart';
import 'package:immich_mobile/gallery/invitations/invitation_link.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:openapi/api.dart';
import 'package:permission_handler/permission_handler.dart';

const _channel = MethodChannel('snphotos/ios_push');

final _settings = FutureProvider.autoDispose<IosPushSettingsDto?>((ref) async {
  ref.watch(authProvider.select((auth) => (auth.userId, auth.isAuthenticated)));
  try {
    return await ref.watch(apiServiceProvider).usersApi.getIosPushSettings();
  } on ApiException catch (error) {
    if (error.code == 404) {
      return null;
    }
    rethrow;
  }
});

PageRouteInfo? iosPushRoute(Map<Object?, Object?>? tap, String userId) {
  if (tap == null || userId.isEmpty || tap['userId'] != userId) {
    return null;
  }
  if (tap['kind'] == 'invitations') {
    return invitationRoute();
  }
  if (tap['kind'] != 'photos') {
    return null;
  }
  final id = tap['spaceId'];
  return id is String && RegExp(r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$').hasMatch(id)
      ? SpaceDetailRoute(spaceId: id)
      : const SpacesRoute();
}

class IosPushHost extends ConsumerWidget {
  const IosPushHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Platform.isIOS) {
      return child;
    }
    final userId = ref.watch(authProvider.select((auth) => auth.isAuthenticated ? auth.userId : ''));
    if (userId.isEmpty) {
      return child;
    }
    return _SignedInPushHost(key: ValueKey(userId), userId: userId, child: child);
  }
}

class _SignedInPushHost extends ConsumerStatefulWidget {
  const _SignedInPushHost({super.key, required this.userId, required this.child});
  final String userId;
  final Widget child;

  @override
  ConsumerState<_SignedInPushHost> createState() => _SignedInPushHostState();
}

class _SignedInPushHostState extends ConsumerState<_SignedInPushHost> with WidgetsBindingObserver {
  static _SignedInPushHostState? _channelOwner;
  bool _syncing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channelOwner = this;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'tap') {
        await _openTap();
      }
      if (call.method == 'tokenChanged') {
        await _sync();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_openTap());
        unawaited(_sync());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_sync());
      ref.invalidate(_settings);
    }
  }

  bool get _current => mounted && ref.read(authProvider).userId == widget.userId;

  Future<void> _openTap() async {
    final tap = await _channel.invokeMapMethod<Object?, Object?>('takeTap');
    if (!mounted || !_current) {
      return;
    }
    final route = iosPushRoute(tap, widget.userId);
    if (route == null) {
      return;
    }
    if (route.routeName == receiveInvitationRouteName) {
      ref.invalidate(inboxInvitationsProvider);
    }
    final router = context.router.root;
    if (router.current.name == route.routeName) {
      unawaited(router.replace(route));
    } else {
      unawaited(router.push(route));
    }
  }

  Future<void> _sync() async {
    if (_syncing || !_current) {
      return;
    }
    _syncing = true;
    try {
      final token = await _channel.invokeMethod<String>('token', false);
      if (!mounted || !_current || token == null) {
        return;
      }
      final language = Localizations.localeOf(context).toLanguageTag();
      await ref
          .read(apiServiceProvider)
          .usersApi
          .updateIosPushSettings(
            UpdateIosPushDto(token: Optional.present(token), language: Optional.present(language)),
          );
    } on Exception {
      // A later foreground session retries token rotation, including after a server upgrade.
    } finally {
      _syncing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_channelOwner == this) {
      _channelOwner = null;
      _channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class IosPushPreferences extends ConsumerStatefulWidget {
  const IosPushPreferences({super.key});
  @override
  ConsumerState<IosPushPreferences> createState() => _IosPushPreferencesState();
}

class _IosPushPreferencesState extends ConsumerState<IosPushPreferences> {
  bool _saving = false;

  Future<void> _set({bool? photos, bool? invitations}) async {
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    final account = ref.read(authProvider).userId;
    try {
      final enable = photos == true || invitations == true;
      final token = enable ? await _channel.invokeMethod<String>('token', true) : null;
      if (!mounted || ref.read(authProvider).userId != account) {
        return;
      }
      if (enable && token == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.t.snphotos_push_permission),
            action: SnackBarAction(label: context.t.settings, onPressed: () => openAppSettings()),
          ),
        );
        return;
      }
      await ref
          .read(apiServiceProvider)
          .usersApi
          .updateIosPushSettings(
            UpdateIosPushDto(
              token: token == null ? const Optional.absent() : Optional.present(token),
              language: Optional.present(Localizations.localeOf(context).toLanguageTag()),
              photos: photos == null ? const Optional.absent() : Optional.present(photos),
              invitations: invitations == null ? const Optional.absent() : Optional.present(invitations),
            ),
          );
      if (mounted) {
        ref.invalidate(_settings);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t.snphotos_push_failed)));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(_settings);
    final t = context.t;
    return settings.when(
      data: (value) => value?.available != true
          ? ListTile(leading: const Icon(Icons.notifications_none), title: Text(t.snphotos_push_unavailable))
          : Column(
              children: [
                SwitchListTile(
                  title: Text(t.snphotos_invitation_inbox),
                  value: value!.invitations,
                  onChanged: _saving ? null : (v) => _set(invitations: v),
                ),
                SwitchListTile(
                  title: Text(t.snphotos_push_photos),
                  subtitle: Text(t.snphotos_push_grouping),
                  value: value.photos,
                  onChanged: _saving ? null : (v) => _set(photos: v),
                ),
              ],
            ),
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => ListTile(
        title: Text(t.snphotos_push_failed),
        trailing: TextButton(onPressed: () => ref.invalidate(_settings), child: Text(t.retry)),
      ),
    );
  }
}
