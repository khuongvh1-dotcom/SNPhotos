import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:immich_mobile/gallery/snphotos_login_config.dart';
import 'package:immich_mobile/models/server_info/server_features.model.dart';
import 'package:immich_mobile/models/server_info/server_version.model.dart';
import 'package:immich_mobile/pages/login/login.page.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:immich_mobile/services/server_info.service.dart';
import 'package:immich_mobile/widgets/forms/login/password_login_form.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../service.mocks.dart';
import '../widget_tester_extensions.dart';

void main() {
  const origin = 'https://photos.example';
  test('failed discovery uses the same /api base for the ping and version', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.path);
      final body = switch (request.url.path) {
        '/api/server/ping' => {'res': 'pong'},
        '/api/server/version' => {'major': 5, 'minor': 11, 'patch': 1, 'featureLevel': 1},
        _ => null,
      };
      return body == null ? http.Response('<html/>', 200) : http.Response(jsonEncode(body), 200);
    });
    final endpoint = await ApiService.discoverEndpoint(origin, client);
    expect(endpoint, '$origin/api');
    final server = ServerApi(ApiClient(basePath: endpoint)..client = client);
    expect((await server.getServerVersion())?.major, 5);
    expect(requests, ['/.well-known/immich', '/api/server/ping', '/api/server/version']);
  });

  test('discovery pings an explicitly advertised API path exactly as advertised', () async {
    final client = MockClient(
      (request) async => switch (request.url.path) {
        '/.well-known/immich' => http.Response('{"api":{"endpoint":"/gallery/v1"}}', 200),
        '/gallery/v1/server/ping' => http.Response('{"res":"pong"}', 200),
        _ => http.Response('missing', 404),
      },
    );
    expect(await ApiService.discoverEndpoint(origin, client), '$origin/gallery/v1');
  });

  test('a relative API stays under the selected instance when the host serves multiple sites', () async {
    final client = MockClient(
      (request) async => request.url.path.endsWith('/.well-known/immich')
          ? http.Response('{"api":{"endpoint":"/api"}}', 200)
          : http.Response('{"res":"pong"}', 200),
    );
    expect(await ApiService.discoverEndpoint('$origin/tenant', client), '$origin/tenant/api');
  });

  const socialOnly = ServerFeatures(map: true, trash: true, oauthEnabled: true, passwordLogin: false);
  const version = ServerVersion(major: 5, minor: 11, patch: 1);
  late MockServerInfoService server;
  late MockAuthService auth;
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'SNPhotos',
      packageName: 'staging',
      version: '5.11.1',
      buildNumber: '42',
      buildSignature: '',
    );
    server = MockServerInfoService();
    auth = MockAuthService();
    when(() => auth.validateServerUrl(any())).thenAnswer((_) async => '$snphotosServerUrl/api');
    when(() => server.getServerVersion()).thenAnswer((_) async => version);
    when(() => server.getServerConfig()).thenAnswer((_) async => null);
  });

  Future<void> pumpLogin(WidgetTester tester) async {
    await tester.pumpConsumerWidget(
      const LoginPage(),
      overrides: [
        serverInfoServiceProvider.overrideWithValue(server),
        authProvider.overrideWith(
          (ref) => AuthNotifier(
            auth,
            MockApiService(),
            MockUserService(),
            MockSecureStorageService(),
            MockWidgetService(),
            ref,
          ),
        ),
      ],
    );
  }

  testWidgets('failed policy shows retry, then OAuth only even if version is unavailable', (tester) async {
    when(() => server.getServerFeatures()).thenAnswer((_) async => null);
    await pumpLogin(tester);
    expect(find.byType(PasswordLoginForm), findsNothing);
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    when(() => server.getServerFeatures()).thenAnswer((_) async => socialOnly);
    when(() => server.getServerVersion()).thenAnswer((_) async => null);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.byType(PasswordLoginForm), findsNothing);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    expect(find.text('v5.11.1 (42)'), findsOneWidget);
  }, variant: TargetPlatformVariant.mobile());

  testWidgets('on resume a failed refresh discards an earlier password policy and version warning', (tester) async {
    when(() => server.getServerFeatures()).thenAnswer((_) async => socialOnly.copyWith(passwordLogin: true));
    when(() => server.getServerVersion()).thenAnswer((_) async => const ServerVersion(major: 7, minor: 0, patch: 0));
    await pumpLogin(tester);
    expect(find.byType(PasswordLoginForm), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    when(() => server.getServerFeatures()).thenAnswer((_) async => null);
    for (final state in [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byType(PasswordLoginForm), findsNothing);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    when(() => server.getServerFeatures()).thenAnswer((_) async => socialOnly);
    when(() => server.getServerVersion()).thenAnswer((_) async => version);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.byType(PasswordLoginForm), findsNothing);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
  }, variant: TargetPlatformVariant.mobile());
}
