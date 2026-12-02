import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:immich_mobile/constants/constants.dart';
import 'package:immich_mobile/constants/locales.dart';
import 'package:immich_mobile/domain/models/config/app_config.dart';
import 'package:immich_mobile/gallery/snphotos_login_config.dart';
import 'package:immich_mobile/gallery/snphotos_social_login_button.dart';
import 'package:immich_mobile/gallery/xcross_photo_library.dart';
import 'package:immich_mobile/generated/codegen_loader.g.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/services/oauth.service.dart';
import 'package:immich_mobile/theme/color_scheme.dart';
import 'package:immich_mobile/theme/theme_data.dart';
import 'package:immich_mobile/utils/fallback_localizations.dart';
import 'package:immich_mobile/widgets/common/immich_logo.dart';
import 'package:immich_mobile/widgets/common/immich_title_text.dart';
import 'package:immich_mobile/widgets/forms/login/password_login_form.dart';
import 'package:immich_ui/immich_ui.dart';
import 'package:openapi/api.dart';

Future<void> main() async {
  const allowStandalone = bool.fromEnvironment('SNPHOTOS_XCROSS_STANDALONE');
  if ((!kDebugMode && !allowStandalone) || snphotosServerUrl != 'https://staging.snphotos.songngocict.com') {
    throw StateError('This entrypoint is limited to explicitly enabled SNPhotos staging builds.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  final theme = defaultConfig.theme.primaryColor.themeOfPreset;
  runApp(
    EasyLocalization(
      supportedLocales: locales.values.toList(),
      path: translationsPath,
      useFallbackTranslations: true,
      fallbackLocale: locales.values.first,
      assetLoader: const CodegenLoader(),
      child: Builder(
        builder: (context) => MaterialApp(
          title: kAppTitle,
          debugShowCheckedModeBanner: false,
          localizationsDelegates: [...context.localizationDelegates, ...fallbackLocalizationDelegates],
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          theme: getThemeData(colorScheme: theme.light, locale: context.locale),
          darkTheme: getThemeData(colorScheme: theme.dark, locale: context.locale),
          builder: (context, child) => ImmichTranslationProvider(
            translations: ImmichTranslations(
              submit: context.t.submit,
              password: context.t.password,
              undo: context.t.undo,
            ),
            child: ImmichThemeProvider(colorScheme: Theme.of(context).colorScheme, child: child!),
          ),
          home: const _SignInCheck(),
        ),
      ),
    ),
  );
}

class _SignInCheck extends StatefulWidget {
  const _SignInCheck();

  @override
  State<_SignInCheck> createState() => _SignInCheckState();
}

class _SignInCheckState extends State<_SignInCheck> with WidgetsBindingObserver {
  final _bearer = HttpBearerAuth();
  late final _client = ApiClient(basePath: '$snphotosServerUrl/api', authentication: _bearer);
  late final _auth = AuthenticationApi(_client);
  late final _oauth = OAuthService.withAuthenticationApi(_auth);
  final _email = TextEditingController();
  final _password = TextEditingController();
  SnphotosSocialProvider? _activeProvider;
  ServerFeaturesDto? _features;
  UserAdminResponseDto? _user;
  bool _busy = false;
  bool _loadingFeatures = false;
  bool _featuresFailed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadFeatures());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _user == null) {
      unawaited(_loadFeatures());
    }
  }

  Future<void> _loadFeatures() async {
    if (_loadingFeatures) {
      return;
    }
    setState(() {
      _loadingFeatures = true;
      _featuresFailed = false;
    });
    try {
      final features = await ServerApi(_client).getServerFeatures().timeout(const Duration(seconds: 10));
      if (features == null) {
        throw StateError('Missing staging sign-in settings');
      }
      if (!mounted) {
        return;
      }
      if (!features.passwordLogin) {
        _password.clear();
      }
      setState(() => _features = features);
    } catch (_) {
      if (mounted) {
        setState(() {
          _features = null;
          _featuresFailed = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loadingFeatures = false);
      }
    }
  }

  String _randomValue(int length) {
    final random = Random.secure();
    return base64UrlEncode(List.generate(length, (_) => random.nextInt(256))).replaceAll('=', '');
  }

  Future<void> _signIn(SnphotosSocialProvider provider) async {
    if (_busy) {
      return;
    }
    setState(() => _activeProvider = provider);
    try {
      await _authenticate(() async {
        final state = _randomValue(24);
        final verifier = _randomValue(42);
        final challenge = base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
        final url = await _oauth.getOAuthServerUrl(snphotosServerUrl, state, challenge, socialProvider: provider);
        if (url == null) {
          throw StateError('Missing authorization URL');
        }
        return _oauth.oAuthLogin(url, state, verifier);
      });
    } finally {
      if (mounted) {
        setState(() => _activeProvider = null);
      }
    }
  }

  Future<void> _signInWithPassword() async {
    if (_busy || _loadingFeatures || _features?.passwordLogin != true) {
      return;
    }
    await _authenticate(
      () => _auth.login(LoginCredentialDto(email: _email.text.trim(), password: _password.text)),
      usingPassword: true,
    );
    if (mounted && _user != null) {
      TextInput.finishAutofillContext();
      _password.clear();
    } else if (mounted) {
      await _loadFeatures();
    }
  }

  Future<void> _authenticate(Future<LoginResponseDto?> Function() login, {bool usingPassword = false}) async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await login();
      if (session != null) {
        _bearer.accessToken = session.accessToken;
        if (usingPassword && session.shouldChangePassword && !session.isAdmin) {
          try {
            await _auth.logout();
          } finally {
            _bearer.accessToken = '';
          }
          if (mounted) {
            setState(() => _error = 'Hãy đổi mật khẩu trên web SNPhotos rồi đăng nhập lại.');
          }
          return;
        }
        final user = await UsersApi(_client).getMyUser();
        if (user == null) {
          throw StateError('Missing user profile');
        }
        if (mounted) {
          setState(() => _user = user);
        }
      }
    } catch (_) {
      if (_bearer.accessToken is String && (_bearer.accessToken as String).isNotEmpty) {
        try {
          await _auth.logout();
        } catch (_) {
          // The app only keeps a token in memory during this debug session.
        }
      }
      _bearer.accessToken = '';
      if (mounted) {
        setState(() => _error = 'Không thể hoàn tất đăng nhập trên staging.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _signOut() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.logout();
      _bearer.accessToken = '';
      if (mounted) {
        setState(() => _user = null);
      }
    } on ApiException catch (error) {
      if (error.code == 401) {
        _bearer.accessToken = '';
      }
      if (mounted) {
        setState(() {
          if (error.code == 401) {
            _user = null;
          } else {
            _error = 'Đăng xuất thất bại. Hãy thử lại.';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Đăng xuất thất bại. Hãy thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    if (mounted && _user == null) {
      await _loadFeatures();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _email.dispose();
    _password.dispose();
    _client.client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user != null) {
      return XcrossPhotoLibrary(client: _client, user: user, onSignOut: _signOut, signingOut: _busy, error: _error);
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: ImmichLogo(animated: true)),
                  const Padding(padding: EdgeInsets.only(top: 8, bottom: 16), child: ImmichTitleText()),
                  if (_features?.passwordLogin == true)
                    AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: PasswordLoginForm(
                        emailController: _email,
                        passwordController: _password,
                        onSubmit: _busy || _loadingFeatures ? null : _signInWithPassword,
                      ),
                    ),
                  if (_featuresFailed)
                    OutlinedButton(onPressed: _loadFeatures, child: const Text('Thử tải lại phương thức đăng nhập')),
                  if (_features?.oauth == true)
                    for (final provider in SnphotosSocialProvider.values)
                      SnphotosSocialLoginButton(
                        provider: provider,
                        busy: _activeProvider == provider,
                        onPressed: _busy ? null : () => _signIn(provider),
                      ),
                  if (_busy || _loadingFeatures) const LinearProgressIndicator(),
                  if (_features case final features? when !features.passwordLogin && !features.oauth)
                    const Text('Máy chủ đã tắt các phương thức đăng nhập.', textAlign: TextAlign.center),
                  if (_error case final error?) Text(error, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
