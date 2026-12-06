import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart' hide Store;
import 'package:fluttertoast/fluttertoast.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/data/store/passkey.dart';
import 'package:immich_mobile/domain/models/store.model.dart';
import 'package:immich_mobile/entities/store.entity.dart';
import 'package:immich_mobile/extensions/build_context_extensions.dart';
import 'package:immich_mobile/gallery/invitations/invitation_link.dart';
import 'package:immich_mobile/gallery/invitations/invitation_recipient.dart';
import 'package:immich_mobile/gallery/snphotos_login_config.dart';
import 'package:immich_mobile/gallery/snphotos_social_login_button.dart';
import 'package:immich_mobile/gallery/widgets/demo_login_button.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/infrastructure/repositories/settings.repository.dart';
import 'package:immich_mobile/models/auth/login_response.model.dart';
import 'package:immich_mobile/models/server_info/server_features.model.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/background_sync.provider.dart';
import 'package:immich_mobile/providers/feature_message.provider.dart';
import 'package:immich_mobile/providers/gallery_permission.provider.dart';
import 'package:immich_mobile/providers/oauth.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/view_intent/view_intent_handler.provider.dart';
import 'package:immich_mobile/providers/websocket.provider.dart';
import 'package:immich_mobile/repositories/permission.repository.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:immich_mobile/utils/error_handler.dart';
import 'package:immich_mobile/utils/provider_utils.dart';
import 'package:immich_mobile/utils/semver.dart';
import 'package:immich_mobile/utils/url_helper.dart';
import 'package:immich_mobile/utils/version_compatibility.dart';
import 'package:immich_mobile/widgets/common/immich_logo.dart';
import 'package:immich_mobile/widgets/common/immich_title_text.dart';
import 'package:immich_mobile/widgets/common/immich_toast.dart';
import 'package:immich_mobile/widgets/forms/login/password_login_form.dart';
import 'package:immich_ui/immich_ui.dart';
import 'package:logging/logging.dart';
import 'package:openapi/api.dart';
import 'package:package_info_plus/package_info_plus.dart';

class LoginForm extends HookConsumerWidget {
  LoginForm({super.key});

  final log = Logger('LoginForm');

  String? _validateUrl(String? url) =>
      normalizeAndValidateServerUrl(url) ? null : StaticTranslations.instance.login_form_err_invalid_url;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const managedServer = snphotosServerUrl != '';
    final emailController = useTextEditingController.fromValue(TextEditingValue.empty);
    final passwordController = useTextEditingController.fromValue(TextEditingValue.empty);
    final serverEndpointController = useTextEditingController.fromValue(TextEditingValue.empty);
    final loginFeatures = useState<ServerFeatures?>(null);
    final requestSerial = useRef(0);
    final isPasskeyEnable = useState<bool>(false);
    final activeSocialProvider = useState<SnphotosSocialProvider?>(null);
    final serverConnectionFailed = useState(false);
    final oAuthButtonLabel = useState<String>('OAuth');
    final warningMessage = useState<String?>(null);
    final loginFormKey = useMemoized(GlobalKey<FormState>.new);
    final ValueNotifier<String?> serverEndpoint = useState<String?>(null);
    final invitation = ref.watch(pendingInvitationProvider);
    useEffect(() {
      final endpoint = serverEndpoint.value;
      if (invitation != null && endpoint != null) {
        final link = InvitationLink.parse(invitation.toString(), endpoint: endpoint);
        if (link != null && link.matchesEndpoint(endpoint)) {
          // An unavailable guest preview must not block sign-in or discard the invitation.
          unawaited(
            InvitationRecipient(
              ref.read(apiServiceProvider).apiClient,
            ).recordGuestVisit(link).catchError((Object _) {}),
          );
        }
      }
      return null;
    }, [invitation, serverEndpoint.value]);

    Future<void> getServerAuthSettings() async {
      final request = ++requestSerial.value;

      loginFeatures.value = null;
      serverConnectionFailed.value = false;
      isPasskeyEnable.value = false;
      warningMessage.value = null;
      oAuthButtonLabel.value = 'OAuth';
      final serverUrl = punycodeEncodeUrl(normalizeServerUrl(serverEndpointController.text));
      final info = ref.read(serverInfoProvider.notifier);
      try {
        if (serverUrl.isEmpty) {
          throw const FormatException('Missing server URL');
        }
        final endpoint = await ref.read(authProvider.notifier).validateServerUrl(serverUrl);
        if (!context.mounted || requestSerial.value != request) {
          return;
        }
        final features = await info.getServerFeatures();
        if (!context.mounted || requestSerial.value != request) {
          return;
        }
        if (features == null) {
          throw const FormatException('Missing server sign-in settings');
        }
        if (!features.passwordLogin) {
          passwordController.clear();
        }
        serverEndpoint.value = endpoint;
        loginFeatures.value = features;
      } catch (error, stack) {
        if (!context.mounted || requestSerial.value != request) {
          return;
        }
        log.warning('Could not load server sign-in settings', error.runtimeType, stack);
        serverConnectionFailed.value = true;
        if (!managedServer) {
          final message = switch (error) {
            HandshakeException() => context.t.login_form_handshake_exception,
            ApiException() => error.message ?? context.t.login_form_api_exception,
            _ => context.t.login_form_server_error,
          };
          ImmichToast.show(context: context, msg: message, toastType: ToastType.error, gravity: ToastGravity.TOP);
        }
        return;
      }

      // These details are optional. A metadata or device failure must not change the login policy.
      try {
        final (version, config) = await (info.getServerVersion(), info.getServerConfig()).wait;
        if (!context.mounted || requestSerial.value != request) {
          return;
        }
        if (config != null && config.oauthButtonText.isNotEmpty) {
          oAuthButtonLabel.value = config.oauthButtonText;
        }
        if (version == null) {
          return;
        }
        final package = await PackageInfo.fromPlatform();
        if (!context.mounted || requestSerial.value != request) {
          return;
        }
        warningMessage.value = getVersionCompatibilityMessage(
          serverVersion: version,
          appVersion: SemVer.fromString(package.version),
        );
        final passkey = await ref.refresh(PasskeyStore.instance.enabled().future);
        if (context.mounted && requestSerial.value == request) {
          isPasskeyEnable.value = passkey;
        }
      } catch (error, stack) {
        log.warning('Could not load optional login details', error.runtimeType, stack);
      }
    }

    useEffect(() {
      if (managedServer) {
        serverEndpointController.text = snphotosServerUrl;
        unawaited(
          Future.microtask(() async {
            if (context.mounted) {
              await getServerAuthSettings();
            }
          }),
        );
        return null;
      }
      final serverUrl = getServerUrl();
      if (serverUrl != null) {
        serverEndpointController.text = serverUrl;
      }
      return null;
    }, []);

    final wasPaused = useRef(false);
    final refreshAfterSocialLogin = useRef(false);
    useOnAppLifecycleStateChange((previous, current) {
      if (current == AppLifecycleState.paused) {
        wasPaused.value = true;
      }
      if (current == AppLifecycleState.resumed && wasPaused.value) {
        wasPaused.value = false;
        if (activeSocialProvider.value != null) {
          refreshAfterSocialLogin.value = true;
        } else if (managedServer || serverEndpoint.value != null) {
          unawaited(getServerAuthSettings());
        }
      }
    });

    void populateTestLoginInfo() {
      emailController.text = 'demo@immich.app';
      passwordController.text = 'demo';
      serverEndpointController.text = 'https://demo.immich.app';
    }

    void populateTestLoginInfo1() {
      emailController.text = 'testuser@email.com';
      passwordController.text = 'password';
      serverEndpointController.text = 'http://10.1.15.216:2283/api';
    }

    Future<void> handleSyncFlow() async {
      final backgroundManager = ref.read(backgroundSyncProvider);
      final viewIntentHandler = ref.read(viewIntentHandlerProvider);

      await backgroundManager.syncLocal(full: true);
      await backgroundManager.syncRemote();
      await viewIntentHandler.flushDeferredViewIntent();
      await backgroundManager.hashAssets();

      if (SettingsRepository.instance.appConfig.backup.syncAlbums) {
        await backgroundManager.syncLinkedAlbum();
      }
    }

    Future<void> getManageMediaPermission() async {
      final hasPermission = await ref.read(permissionRepositoryProvider).hasManageMediaPermission();
      if (!context.mounted) {
        return;
      }

      if (!hasPermission) {
        await showDialog(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
              elevation: 5,
              title: Text(
                context.t.manage_media_access_title,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.primaryColor),
              ),
              content: SingleChildScrollView(
                child: ListBody(
                  children: [
                    Text(context.t.manage_media_access_subtitle, style: const TextStyle(fontSize: 14)),
                    const SizedBox(height: 4),
                    Text(context.t.manage_media_access_rationale, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    context.t.cancel,
                    style: TextStyle(fontWeight: FontWeight.w600, color: context.primaryColor),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    unawaited(ref.read(permissionRepositoryProvider).requestManageMediaPermission());
                    Navigator.of(context).pop();
                  },
                  child: Text(
                    context.t.manage_media_access_settings,
                    style: TextStyle(fontWeight: FontWeight.w600, color: context.primaryColor),
                  ),
                ),
              ],
            );
          },
        );
      }
    }

    bool isSyncRemoteDeletionsMode() => Platform.isAndroid && Store.get(StoreKey.manageLocalMediaAndroid, false);

    Future<void> finishLogin() async {
      await ref.read(galleryPermissionNotifier.notifier).requestGalleryPermission();
      if (isSyncRemoteDeletionsMode()) {
        await getManageMediaPermission();
      }
      unawaited(handleSyncFlow());
      ref.read(websocketProvider.notifier).connect();
      unawaited(ref.read(featureMessageServiceProvider).markSeen());
      if (!context.mounted) {
        return;
      }

      unawaited(context.replaceRoute(const GalleryTabShellRoute()));
    }

    Future<void> onLogin(LoginResponse result) async {
      if (result.shouldChangePassword && !result.isAdmin && (loginFeatures.value?.passwordLogin ?? false)) {
        unawaited(context.pushRoute(const ChangePasswordRoute()));
        passwordController.clear();
        return;
      }

      await finishLogin();
    }

    Future<void> login() async {
      TextInput.finishAutofillContext();

      // Invalidate all api repository provider instance to take into account new access token
      invalidateAllApiRepositoryProviders(ref);

      try {
        final result = await ref.read(authProvider.notifier).login(emailController.text, passwordController.text);

        if (!context.mounted) {
          return;
        }

        await onLogin(result);
      } catch (error) {
        if (!context.mounted) {
          return;
        }

        ImmichToast.show(
          context: context,
          msg: context.t.login_form_failed_login,
          toastType: ToastType.error,
          gravity: ToastGravity.TOP,
        );
      }
    }

    String generateRandomString(int length) {
      const chars = 'AaBbCcDdEeFfGgHhIiJjKkLlMmNnOoPpQqRrSsTtUuVvWwXxYyZz1234567890';
      final random = Random.secure();
      return String.fromCharCodes(Iterable.generate(length, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
    }

    List<int> randomBytes(int length) {
      final random = Random.secure();
      return List<int>.generate(length, (i) => random.nextInt(256));
    }

    /// Per specification, the code verifier must be 43-128 characters long
    /// and consist of characters [A-Z, a-z, 0-9, "-", ".", "_", "~"]
    /// https://datatracker.ietf.org/doc/html/rfc7636#section-4.1
    String randomCodeVerifier() {
      return base64Url.encode(randomBytes(42));
    }

    Future<String> generatePKCECodeChallenge(String codeVerifier) async {
      final bytes = utf8.encode(codeVerifier);
      final digest = sha256.convert(bytes);
      return base64Url.encode(digest.bytes).replaceAll('=', '');
    }

    Future<void> oAuthLogin([SnphotosSocialProvider? socialProvider]) async {
      final oAuthService = ref.read(oAuthServiceProvider);
      String? oAuthServerUrl;

      final state = generateRandomString(32);

      final codeVerifier = randomCodeVerifier();
      final codeChallenge = await generatePKCECodeChallenge(codeVerifier);

      try {
        oAuthServerUrl = await oAuthService.getOAuthServerUrl(
          normalizeServerUrl(serverEndpointController.text),
          state,
          codeChallenge,
          socialProvider: socialProvider,
        );

        // Invalidate all api repository provider instance to take into account new access token
        invalidateAllApiRepositoryProviders(ref);
      } catch (error, stack) {
        log.severe('Error getting OAuth server URL', error.runtimeType, stack);

        if (!context.mounted) {
          return;
        }

        ImmichToast.show(
          context: context,
          msg: context.t.login_form_failed_get_oauth_server_config,
          toastType: ToastType.error,
          gravity: ToastGravity.TOP,
        );
        return;
      }

      if (oAuthServerUrl != null) {
        try {
          final loginResponseDto = await oAuthService.oAuthLogin(oAuthServerUrl, state, codeVerifier);

          if (loginResponseDto == null || !context.mounted) {
            return;
          }

          final isSuccess = await ref
              .read(authProvider.notifier)
              .saveAuthInfo(accessToken: loginResponseDto.accessToken);

          if (isSuccess && context.mounted) {
            await finishLogin();
            return;
          }
        } catch (error, stack) {
          log.severe('Error logging in with OAuth', error.runtimeType, stack);

          if (!context.mounted) {
            return;
          }

          ImmichToast.show(
            context: context,
            msg: context.t.login_form_failed_login,
            toastType: ToastType.error,
            gravity: ToastGravity.TOP,
          );
        }
      } else {
        if (!context.mounted) {
          return;
        }

        ImmichToast.show(
          context: context,
          msg: context.t.login_form_failed_get_oauth_server_disable,
          toastType: ToastType.info,
          gravity: ToastGravity.TOP,
        );
        return;
      }
    }

    Future<void> socialLogin(SnphotosSocialProvider provider) async {
      if (activeSocialProvider.value != null) {
        return;
      }
      activeSocialProvider.value = provider;
      try {
        await oAuthLogin(provider);
      } finally {
        if (context.mounted) {
          activeSocialProvider.value = null;
          if (refreshAfterSocialLogin.value && !ref.read(authProvider).isAuthenticated) {
            refreshAfterSocialLogin.value = false;
            unawaited(getServerAuthSettings());
          }
        }
      }
    }

    Future<void> passkeyLogin() async {
      invalidateAllApiRepositoryProviders(ref);

      try {
        final result = await ref.read(authProvider.notifier).passkeyLogin();
        if (result != null && context.mounted) {
          await onLogin(result);
        }
      } catch (error, stack) {
        log.severe('Error logging in with passkey', error, stack);

        if (!context.mounted) {
          return;
        }

        ImmichToast.show(
          context: context,
          msg: serverErrorMessage(error) ?? context.t.errors.something_went_wrong,
          toastType: ToastType.error,
          gravity: ToastGravity.TOP,
        );
      }
    }

    SingleChildRenderObjectWidget buildVersionCompatWarning() {
      if (warningMessage.value == null) {
        return const SizedBox.shrink();
      }

      return Padding(
        padding: const EdgeInsets.only(bottom: 8.0),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.isDarkTheme ? Colors.amber.shade700 : Colors.amber.shade100,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            border: Border.all(color: context.isDarkTheme ? Colors.amber.shade800 : Colors.amber[200]!, width: 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.amber.shade800),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(warningMessage.value!)),
              ),
            ],
          ),
        ),
      );
    }

    final passwordEnabled = loginFeatures.value?.passwordLogin ?? false;
    final oauthEnabled = loginFeatures.value?.oauthEnabled ?? false;
    final serverSelectionOrLogin = loginFeatures.value == null
        ? managedServer
              ? serverConnectionFailed.value
                    ? Column(
                        spacing: ImmichSpacing.md,
                        children: [
                          Text(context.t.login_form_server_error, textAlign: TextAlign.center),
                          OutlinedButton(
                            onPressed: getServerAuthSettings,
                            child: Text(Localizations.localeOf(context).languageCode == 'vi' ? 'Thử lại' : 'Try again'),
                          ),
                        ],
                      )
                    : const Center(child: CircularProgressIndicator())
              : Padding(
                  padding: const EdgeInsets.only(top: ImmichSpacing.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      ImmichForm(
                        onSubmit: getServerAuthSettings,
                        submitText: context.t.next,
                        submitIcon: Icons.arrow_forward_rounded,
                        builder: (_, form) => ImmichURLInput(
                          controller: serverEndpointController,
                          label: context.t.login_form_endpoint_url,
                          hintText: context.t.login_form_endpoint_hint,
                          validator: _validateUrl,
                          keyboardAction: .next,
                          onSubmit: (_) => form.submit(),
                        ),
                      ),
                      GalleryDemoLoginButton(serverEndpointController: serverEndpointController, onLoggedIn: onLogin),
                      ImmichTextButton(
                        labelText: context.t.settings,
                        icon: Icons.settings,
                        variant: ImmichVariant.ghost,
                        onPressed: () => context.pushRoute(const SettingsRoute()),
                      ),
                    ],
                  ),
                )
        : AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.max,
              children: [
                buildVersionCompatWarning(),
                if (!managedServer)
                  Padding(
                    padding: const EdgeInsets.only(bottom: ImmichSpacing.md),
                    child: Text(
                      normalizeServerUrl(serverEndpointController.text),
                      style: context.textTheme.displaySmall,
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (passwordEnabled)
                  PasswordLoginForm(
                    emailController: emailController,
                    passwordController: passwordController,
                    onSubmit: login,
                  ),
                if (oauthEnabled && managedServer)
                  for (final provider in SnphotosSocialProvider.values)
                    SnphotosSocialLoginButton(
                      provider: provider,
                      busy: activeSocialProvider.value == provider,
                      onPressed: activeSocialProvider.value == null ? () => socialLogin(provider) : null,
                    ),
                if (oauthEnabled && !managedServer)
                  ImmichForm(
                    onSubmit: oAuthLogin,
                    submitText: oAuthButtonLabel.value,
                    submitIcon: Icons.pin_outlined,
                    builder: (context, _) => passwordEnabled
                        ? Padding(
                            padding: const EdgeInsets.only(left: 18.0, right: 18.0, top: 12.0),
                            child: Divider(color: context.isDarkTheme ? Colors.white : Colors.black, height: 5),
                          )
                        : const SizedBox.shrink(),
                  ),
                if (isPasskeyEnable.value)
                  ImmichForm(
                    onSubmit: passkeyLogin,
                    submitText: context.t.login_with_passkey,
                    submitIcon: Icons.key_outlined,
                    builder: (context, _) => passwordEnabled || oauthEnabled
                        ? Padding(
                            padding: const EdgeInsets.only(left: 18.0, right: 18.0, top: 12.0),
                            child: Divider(color: context.colorScheme.onSurface, height: 5),
                          )
                        : const SizedBox.shrink(),
                  ),
                if (!oauthEnabled && !passwordEnabled && !isPasskeyEnable.value)
                  Center(child: Text(context.t.login_disabled)),
                if (!managedServer)
                  ImmichTextButton(
                    labelText: context.t.back,
                    icon: Icons.arrow_back,
                    variant: ImmichVariant.ghost,
                    onPressed: () {
                      requestSerial.value++;
                      serverEndpoint.value = null;
                      loginFeatures.value = null;
                    },
                  ),
              ],
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(height: constraints.maxHeight / 5),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onDoubleTap: managedServer ? null : populateTestLoginInfo,
                        onLongPress: managedServer ? null : populateTestLoginInfo1,
                        child: const ImmichLogo(animated: true),
                      ),
                      const Padding(padding: EdgeInsets.only(top: 8.0, bottom: 16), child: ImmichTitleText()),
                    ],
                  ),

                  // Note: This used to have an AnimatedSwitcher, but was removed
                  // because of https://github.com/flutter/flutter/issues/120874
                  if (invitation != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(context.t.snphotos_invitation_login_hint),
                    ),
                  Form(key: loginFormKey, child: serverSelectionOrLogin),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
