import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/spaces/space_activity_page.dart';
import 'package:immich_mobile/gallery/spaces/space_sharing_page.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

import '../widget_tester_extensions.dart';

class _Repo extends Mock implements SharedSpaceApiRepository {}

class _Api extends Mock implements ApiService {}

class _Spaces extends Mock implements SharedSpacesApi {}

class _MemoryVisits extends SeenSpaceVisits {
  @override
  Map<String, String> build() => {};

  @override
  void mark(SpaceAdmissionScope scope, String id) {
    state = {...state, SeenSpaceVisits.keyFor(scope): id};
  }
}

typedef _Action = SpaceJoinLinkActionDtoActionEnum;
typedef _Mode = SpaceJoinLinkActionDtoModeEnum;

const scope = (spaceId: 'space', userId: 'viewer');

void main() {
  late _Repo repo;
  late SpaceJoinLinkResponseDto summary;
  final applicant = SpaceJoinLinkResponseDtoRequestsInner(userId: 'member', name: 'An', email: 'an@example.test');
  final event = SharedSpaceActivityResponseDto(id: 'row', type: 'join_link_open', createdAt: '2026-11-10T14:00:00Z');
  setUpAll(() => registerFallbackValue(SpaceJoinLinkActionDto(action: _Action.create)));
  setUp(() {
    repo = _Repo();
    summary = SpaceJoinLinkResponseDto(
      company: false,
      link: null,
      requests: [applicant],
      supportsLinkModes: const Optional.present(true),
    );
    when(() => repo.getJoinLink('space')).thenAnswer((_) async => summary);
    when(() => repo.getActivity('space', offset: 0)).thenAnswer((_) async => [event]);
  });
  Future<void> openShare(WidgetTester tester) => tester.pumpConsumerWidget(
    const SpaceSharingPage(scope: scope, webBase: 'https://example.test/photos/'),
    overrides: [sharedSpaceApiRepositoryProvider.overrideWithValue(repo)],
  );
  Future<void> openFeed(WidgetTester tester, {bool manager = true, bool filters = true}) => tester.pumpConsumerWidget(
    SpaceActivityPage(scope: scope, manager: manager, supportsFilters: filters),
    overrides: [sharedSpaceApiRepositoryProvider.overrideWithValue(repo)],
  );
  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label).last;
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  test('capability, owner or admin permits the protected admission probe like web', () {
    final space = SharedSpaceResponseDto(id: 's', name: 'S', createdAt: '', updatedAt: '', createdById: '');
    for (final role in SharedSpaceRole.values) {
      space.canManageSharing = const Optional.absent();
      expect(canReadSpaceAdmission(space, role), role == SharedSpaceRole.owner || role == SharedSpaceRole.spaceAdmin);
      for (final capability in [false, true]) {
        space.canManageSharing = Optional.present(capability);
        expect(
          canReadSpaceAdmission(space, role),
          capability || role == SharedSpaceRole.owner || role == SharedSpaceRole.spaceAdmin,
        );
      }
    }
  });

  test('legacy and revoked endpoints hide management, a transient failure remains retryable', () async {
    final api = _Api();
    final spaces = _Spaces();
    when(() => api.sharedSpacesApi).thenReturn(spaces);
    final repository = SharedSpaceApiRepository(api);
    for (final code in [403, 404, 503]) {
      when(() => spaces.getSpaceJoinLink('space')).thenThrow(ApiException(code, 'failure'));
      if (code == 503) {
        await expectLater(repository.getJoinLink('space'), throwsA(isA<ApiException>()));
      } else {
        expect(await repository.getJoinLink('space'), isNull);
      }
    }
    final denial = SpaceJoinReviewDto(userId: 'member');
    when(() => spaces.reviewSpaceJoin('space', denial)).thenAnswer((_) async {});
    await repository.reviewJoinRequest('space', 'member', null);
    verify(() => spaces.reviewSpaceJoin('space', denial)).called(1);
    expect(denial.toJson(), {'userId': 'member'});
  });

  testWidgets('manage link lifecycle, mode, confirmations and rollback', (tester) async {
    final writes = <SpaceJoinLinkActionDto>[];
    var failMode = false;
    when(() => repo.updateJoinLink('space', any())).thenAnswer((invocation) async {
      final change = invocation.positionalArguments.last as SpaceJoinLinkActionDto;
      writes.add(change);
      if (failMode && change.action == _Action.setMode) {
        throw ApiException(503, 'retry');
      }
      final mode = change.mode.orElse(null);
      summary.link = SpaceJoinLinkResponseDtoLink(
        code: change.action == _Action.replace ? 'new' : 'token',
        enabled: change.action != _Action.pause,
        issuerName: 'An',
        mode: mode == null
            ? summary.link?.mode ?? const Optional.absent()
            : Optional.present(SpaceJoinLinkResponseDtoLinkModeEnum.values.byName(mode.name)),
      );
      return summary;
    });
    await openShare(tester);
    await tap(tester, 'Restricted');
    await tap(tester, 'Public');
    await tap(tester, 'Create invitation link');
    expect(writes.single.mode.value, _Mode.public);
    expect(find.text('https://example.test/photos/spaces/join/space/token'), findsOneWidget);
    await tap(tester, 'Pause');
    await tap(tester, 'Cancel');
    expect(writes.length, 1);
    await tap(tester, 'Pause');
    await tap(tester, 'Confirm');
    expect(find.text('Paused'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Copy link')).onPressed, isNull);
    await tap(tester, 'Resume');
    await tap(tester, 'Replace link');
    await tap(tester, 'Confirm');
    expect(find.text('https://example.test/photos/spaces/join/space/new'), findsOneWidget);
    failMode = true;
    await tap(tester, 'Public');
    await tap(tester, 'Restricted');
    expect(writes.map((w) => w.action), [
      _Action.create,
      _Action.pause,
      _Action.resume,
      _Action.replace,
      _Action.setMode,
    ]);
    expect(find.text('Public').hitTestable(), findsOneWidget);
  });

  testWidgets('a manager reviews requests using the chosen role or declines', (tester) async {
    when(() => repo.reviewJoinRequest('space', 'member', SpaceJoinReviewDtoRoleEnum.viewer)).thenAnswer((_) async {
      summary.requests = [];
    });
    when(() => repo.reviewJoinRequest('space', 'member', null)).thenAnswer((_) async {
      summary.requests = [];
    });
    await openFeed(tester);
    await tester.tap(find.byTooltip('Permissions by role'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(tester, 'Close');
    await tap(tester, 'Add');
    await tap(tester, 'View');
    await tap(tester, 'Approve');
    verify(() => repo.reviewJoinRequest('space', 'member', SpaceJoinReviewDtoRoleEnum.viewer)).called(1);
    expect(find.text(applicant.email), findsNothing);
    await tester.pumpWidget(const SizedBox());
    summary.requests = [applicant];
    await openFeed(tester);
    await tap(tester, 'All');
    await tap(tester, 'Join requests');
    await tap(tester, 'Decline');
    verify(() => repo.reviewJoinRequest('space', 'member', null)).called(1);
    expect(find.text('No requests to review.'), findsOneWidget);
  });

  testWidgets('legacy link creation omits access mode', (tester) async {
    summary.supportsLinkModes = const Optional.absent();
    when(() => repo.updateJoinLink('space', any())).thenAnswer((_) async => summary);
    await openShare(tester);
    expect(find.text('Link access'), findsNothing);
    await tap(tester, 'Create invitation link');
    final write = verify(() => repo.updateJoinLink('space', captureAny())).captured.single as SpaceJoinLinkActionDto;
    expect(write.toJson().containsKey('mode'), isFalse);
  });

  testWidgets('Vietnamese sharing controls fit 320dp with 130 percent text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    summary.link = SpaceJoinLinkResponseDtoLink(
      code: 'long-invitation-code',
      enabled: true,
      issuerName: 'Nguyễn Thị Minh',
    );
    await tester.pumpConsumerWidget(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: const SpaceSharingPage(scope: scope, webBase: 'https://staging.example.test'),
        ),
      ),
      locale: const Locale('vi'),
      overrides: [sharedSpaceApiRepositoryProvider.overrideWithValue(repo)],
    );
    expect(tester.takeException(), isNull);
    for (final item in find.byType(OutlinedButton).evaluate()) {
      final bounds = tester.getRect(find.byWidget(item.widget));
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(320));
    }
    expect(find.byType(OutlinedButton), findsNWidgets(2));
    await tester.ensureVisible(find.byType(OutlinedButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(OutlinedButton).last);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only seeing the latest visit in the loaded feed clears its badge for this user and space', (
    tester,
  ) async {
    summary.latestVisitId = const Optional.present('row');
    summary.requests = [];
    when(() => repo.getActivity('space', offset: 0)).thenAnswer((_) async => []);
    when(() => repo.getActivity('space', category: 'visits', offset: 0)).thenAnswer((_) async => [event]);
    final seen = _MemoryVisits();
    await tester.pumpConsumerWidget(
      const SpaceActivityPage(scope: scope, manager: true, supportsFilters: true),
      overrides: [
        sharedSpaceApiRepositoryProvider.overrideWithValue(repo),
        seenSpaceVisitsProvider.overrideWith(() => seen),
      ],
    );
    final context = tester.element(find.byType(SpaceActivityPage));
    final container = ProviderScope.containerOf(context, listen: false);
    expect(container.read(seenSpaceVisitsProvider), isEmpty);
    await tap(tester, 'All');
    await tap(tester, 'Invitation link visits');
    expect(container.read(seenSpaceVisitsProvider), {'viewer/space': 'row'});
  });

  testWidgets('history filters, pages, deduplicates events and opens event details', (tester) async {
    summary.requests = [];
    final events = List.generate(
      20,
      (i) => SharedSpaceActivityResponseDto(
        id: 'row-$i',
        type: 'member_leave',
        userName: Optional.present('Member$i'),
        createdAt: event.createdAt,
      ),
    );
    when(() => repo.getActivity('space', category: 'members', offset: 0)).thenAnswer((_) async => events);
    when(() => repo.getActivity('space', category: 'members', offset: 20)).thenAnswer(
      (_) async => [
        events.last,
        SharedSpaceActivityResponseDto(
          id: 'extra',
          type: 'member_leave',
          userName: const Optional.present('Last person'),
          createdAt: event.createdAt,
        ),
      ],
    );
    await openFeed(tester);
    await tap(tester, 'All');
    await tap(tester, 'Members');
    await tester.scrollUntilVisible(find.text('Load more'), 400, scrollable: find.byType(Scrollable).first);
    await tap(tester, 'Load more');
    await tester.scrollUntilVisible(find.textContaining('Last person'), 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.textContaining('Last person'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Last person'), findsOneWidget);
    verify(() => repo.getActivity('space', category: 'members', offset: 20)).called(1);
  });

  testWidgets('ordinary members and legacy servers can read history without privileged calls', (tester) async {
    await openFeed(tester, manager: false, filters: false);
    verifyNever(() => repo.getJoinLink(any()));
    expect(find.text(applicant.email), findsNothing);
    expect(find.text('Filter'), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
  });
}
