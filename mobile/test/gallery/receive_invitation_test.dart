import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:immich_mobile/gallery/invitations/invitation_inbox_page.dart';
import 'package:immich_mobile/gallery/invitations/invitation_link.dart';
import 'package:immich_mobile/gallery/invitations/invitation_recipient.dart';
import 'package:immich_mobile/gallery/invitations/ios_push.dart';
import 'package:immich_mobile/gallery/invitations/receive_invitation_page.dart';
import 'package:immich_mobile/models/auth/auth_state.model.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

import '../presentation/pages/common/gallery_tab_shell_test.dart' show pumpShell;
import '../test_utils.dart';
import '../widget_tester_extensions.dart';

const origin = 'https://photos.example';
const endpoint = '$origin/api';
const code = '1234567890123456789012345678901234567890_Ab';
const space = '9bfc7c0e-fc2a-4f60-8af5-0b70af23b0f5';
final org = Uri.parse('$origin/companies/join/$code');
final named = Uri.parse('$origin/spaces/invitation/$space/$code');
final shared = Uri.parse('$origin/spaces/join/$space/$code');

class _Service extends Mock implements ApiService {}

class _Users extends Mock implements UsersApi {}

class _Auth extends StateNotifier<AuthState> with Mock implements AuthNotifier {
  _Auth({bool signedIn = true})
    : super(
        AuthState(
          deviceId: 'phone',
          userId: 'alice',
          userEmail: 'alice@example.com',
          name: 'Alice',
          profileImagePath: '',
          isAdmin: false,
          isAuthenticated: signedIn,
        ),
      );

  void signIn() => state = state.copyWith(isAuthenticated: true);
}

InvitationLink link(Uri uri) => InvitationLink.parse(uri.toString(), endpoint: endpoint)!;
ApiClient client(MockClientHandler handler) => ApiClient(basePath: endpoint)..client = MockClient(handler);
http.Response jsonResponse(Object data) =>
    http.Response(jsonEncode(data), 200, headers: {'content-type': 'application/json'});
http.Response status(String value) =>
    jsonResponse({'company': false, 'inviterName': 'Alex', 'companyName': null, 'spaceName': 'Autumn', 'state': value});

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestUtils.init();
  });

  testWidgets('retains the latest invitation while signing in, then opens it only once', (tester) async {
    final auth = _Auth(signedIn: false);
    final harness = await pumpShell(
      tester,
      showSpaces: true,
      extraOverrides: [authProvider.overrideWith((_) => auth)],
      extraRoutes: [
        NamedRouteDef(
          name: receiveInvitationRouteName,
          builder: (context, data) => Text(data.argsAs<Uri>().pathSegments.first),
        ),
      ],
    );
    final pending = harness.container.read(pendingInvitationProvider.notifier);
    pending.state = shared;
    await tester.pumpAndSettle();
    pending.state = org;
    await tester.pumpAndSettle();
    expect(harness.router.current.name, isNot(receiveInvitationRouteName));
    expect(pending.state, org);
    auth.signIn();
    await tester.pumpAndSettle();
    expect(harness.router.current.name, receiveInvitationRouteName);
    expect(find.text('companies'), findsOneWidget);
    expect(pending.state, isNull);
    await harness.router.maybePop();
    await tester.pumpAndSettle();
    expect(harness.router.current.name, isNot(receiveInvitationRouteName));
  });

  test('routes push taps only for the account they were sent to', () {
    expect(iosPushRoute({'kind': 'invitations', 'userId': 'alice'}, 'alice')?.routeName, receiveInvitationRouteName);
    expect(
      iosPushRoute({'kind': 'photos', 'userId': 'alice', 'spaceId': space}, 'alice')?.routeName,
      'SpaceDetailRoute',
    );
    expect(iosPushRoute({'kind': 'photos', 'userId': 'alice'}, 'alice')?.routeName, 'SpacesRoute');
    expect(iosPushRoute({'kind': 'invitations', 'userId': 'alice'}, 'bob'), isNull);
  });

  testWidgets('inbox shows invitations and joins an organization with one tap', (tester) async {
    var joined = false;
    var posts = 0;
    final api = _Service();
    final users = _Users();
    final item = InboxInvitationDto(
      kind: InboxInvitationDtoKindEnum.organization,
      name: 'Studio',
      invitationId: 'abc',
      targetId: space,
      inviterName: 'An',
      expiresAt: DateTime.utc(2026, 12, 16),
    );
    when(() => users.getMyInboxInvitations()).thenAnswer((_) async => joined ? [] : [item]);
    when(() => users.acceptInboxOrganizationInvitation('abc')).thenAnswer((_) async {
      posts++;
      joined = true;
    });
    when(() => api.usersApi).thenReturn(users);
    await tester.pumpConsumerWidget(
      const InvitationInboxPage(),
      overrides: [apiServiceProvider.overrideWithValue(api), authProvider.overrideWith((_) => _Auth())],
    );
    await tester.pumpAndSettle();
    expect(find.text('Studio'), findsOneWidget);
    expect(posts, 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();
    expect(posts, 1);
    expect(find.text('You have no pending invitations.'), findsOneWidget);
  });

  testWidgets('an older server still offers the invitation link entry', (tester) async {
    final api = _Service();
    final users = _Users();
    when(() => users.getMyInboxInvitations()).thenAnswer((_) async => throw ApiException(404, 'Not found'));
    when(() => api.usersApi).thenReturn(users);
    await tester.pumpConsumerWidget(
      const InvitationInboxPage(),
      overrides: [apiServiceProvider.overrideWithValue(api), authProvider.overrideWith((_) => _Auth())],
    );
    await tester.pumpAndSettle();
    expect(find.text('Open invitation link'), findsOneWidget);
    expect(find.text('Open an invitation link to join on this server.'), findsOneWidget);
  });

  testWidgets('the photo switch enables and disables alerts independently of invitations', (tester) async {
    const channel = MethodChannel('snphotos/ios_push');
    var requested = 0;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'token');
      expect(call.arguments, true);
      requested++;
      return 'ab' * 32;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final api = _Service();
    final users = _Users();
    var prefs = IosPushSettingsDto(available: true, photos: false, invitations: true);
    registerFallbackValue(UpdateIosPushDto());
    when(() => api.usersApi).thenReturn(users);
    when(() => users.getIosPushSettings()).thenAnswer((_) async => prefs);
    when(() => users.updateIosPushSettings(any())).thenAnswer((invocation) async {
      final dto = invocation.positionalArguments.single as UpdateIosPushDto;
      expect(dto.invitations.isPresent, false);
      prefs = IosPushSettingsDto(available: true, invitations: true, photos: dto.photos.orElse(false)!);
      return prefs;
    });
    await tester.pumpConsumerWidget(
      const Scaffold(body: IosPushPreferences()),
      overrides: [apiServiceProvider.overrideWithValue(api), authProvider.overrideWith((_) => _Auth())],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New photos in Spaces'));
    await tester.pumpAndSettle();
    expect(prefs.photos, true);
    await tester.tap(find.text('New photos in Spaces'));
    await tester.pumpAndSettle();
    expect(prefs.photos, false);
    expect(requested, 1);
  });

  test('recognizes each web route, bare organization codes, and mounted server paths', () {
    expect(link(org).kind, InvitationKind.organization);
    expect(link(named).kind, InvitationKind.namedSpace);
    expect(link(shared).kind, InvitationKind.sharedSpace);
    expect(InvitationLink.parse(code, endpoint: endpoint)?.matchesEndpoint(endpoint), isTrue);
    expect(InvitationLink.needsOrganizationCode(Uri.parse('$origin/companies/join')), isTrue);
    final mounted = link(Uri.parse('$origin/gallery/spaces/join/$space/$code'));
    expect(mounted.matchesEndpoint('$origin/gallery/api/'), isTrue);
    expect(mounted.matchesEndpoint('$origin/other/api'), isFalse);
    for (final other in ['http://photos.example/api', '$origin:444/api', 'https://other.example/api']) {
      expect(link(shared).matchesEndpoint(other), isFalse);
    }
    for (final malformed in [
      'immich://spaces/join/$space/$code',
      '$origin/spaces/join/x/$code',
      '$origin/companies/join/short',
      'https://someone@photos.example/companies/join/$code',
    ]) {
      expect(InvitationLink.parse(malformed, endpoint: endpoint), isNull);
    }
  });

  test('a different server receives no guest, join, preview, or confirmation request', () async {
    var calls = 0;
    final api = client((request) async {
      calls++;
      return http.Response('', 500);
    })..basePath = 'https://other.example/api';
    final recipient = InvitationRecipient(api);
    for (final uri in [org, named, shared]) {
      await expectLater(recipient.open(link(uri)), throwsA(isA<InvitationServerMismatch>()));
    }
    await expectLater(recipient.recordGuestVisit(link(shared)), throwsA(isA<InvitationServerMismatch>()));
    await expectLater(recipient.joinOrganization(link(org)), throwsA(isA<InvitationServerMismatch>()));
    expect(calls, 0);
  });

  test('guest preview, named acceptance, and legacy shared request use separate operations', () async {
    final paths = <String>[];
    final recipient = InvitationRecipient(
      client((request) async {
        final path = request.url.path;
        paths.add(path);
        final dto = jsonDecode(request.body) as Map;
        expect(dto['code'], code);
        if (path.endsWith('/accept')) {
          return http.Response('', 204);
        }
        if (path.endsWith('/preview') || path.endsWith('/status')) {
          expect(dto['opened'], isTrue);
        }
        return status(
          path.endsWith('/preview')
              ? 'sign_in'
              : path.endsWith('/status')
              ? 'ready'
              : 'pending',
        );
      }),
    );
    await recipient.recordGuestVisit(link(shared));
    expect((await recipient.open(link(named))).state, InvitationState.member);
    expect((await recipient.open(link(shared))).state, InvitationState.pending);
    expect(paths, [
      '/api/shared-spaces/$space/join-link/preview',
      '/api/shared-spaces/$space/email-invitations/accept',
      '/api/shared-spaces/$space/join-link/status',
      '/api/shared-spaces/$space/join-link/request',
    ]);
  });

  test('terminal shared statuses issue no second request and refreshing does not log a visit', () async {
    for (final state in [
      InvitationState.member,
      InvitationState.denied,
      InvitationState.pending,
      InvitationState.ineligible,
    ]) {
      final recipient = InvitationRecipient(
        client((request) async {
          expect(request.url.path, endsWith('/join-link/status'));
          expect(jsonDecode(request.body)['opened'], isFalse);
          return status(state.name);
        }),
      );
      expect((await recipient.open(link(shared), opened: false)).state, state);
    }
  });

  testWidgets('an organization invitation shows the account and waits for explicit acceptance', (tester) async {
    final calls = <String>[];
    final api = _Service();
    final apiClient = client((request) async {
      calls.add(request.url.path);
      if (request.url.path.endsWith('/preview')) {
        return jsonResponse({
          'companyName': 'Studio',
          'companyId': 'id',
          'state': 'ready',
          'expiresAt': '2026-12-12T08:00:00Z',
        });
      }
      return http.Response('', 204);
    });
    when(() => api.apiClient).thenReturn(apiClient);
    await tester.pumpConsumerWidgetRaw(
      ReceiveInvitationPage(uri: org),
      overrides: [apiServiceProvider.overrideWithValue(api), authProvider.overrideWith((_) => _Auth())],
    );
    // The production SDK decodes JSON in a worker isolate outside the widget test clock.
    for (var frame = 0; frame < 100 && find.text('Studio').evaluate().isEmpty; frame++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('Studio'), findsOneWidget);
    expect(find.text('alice@example.com'), findsOneWidget);
    expect(calls, ['/api/companies/invitations/preview']);
    await tester.tap(find.widgetWithText(FilledButton, 'Accept invitation'));
    await tester.pumpAndSettle();
    expect(find.text('You are a member of this organization.'), findsOneWidget);
    expect(calls.last, '/api/companies/join');
  });

  testWidgets('pasted named link shows a wrong-account error and does not retry automatically', (tester) async {
    final api = _Service();
    var calls = 0;
    final apiClient = client((_) async {
      calls++;
      return http.Response('', 403);
    });
    when(() => api.apiClient).thenReturn(apiClient);
    await tester.pumpConsumerWidget(
      const ReceiveInvitationPage(),
      overrides: [apiServiceProvider.overrideWithValue(api), authProvider.overrideWith((_) => _Auth())],
    );
    await tester.enterText(find.byType(TextField), named.toString());
    await tester.tap(find.widgetWithText(FilledButton, 'Open'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with the invited address and check your eligibility.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(calls, 1);
  });
}
