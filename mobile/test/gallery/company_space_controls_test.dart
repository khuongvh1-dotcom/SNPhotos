import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/gallery/company_allocation_dialog.dart';
import 'package:immich_mobile/gallery/company_invitation_dialog.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/gallery/company_settings.dart';
import 'package:immich_mobile/gallery/spaces/create_space_page.dart';
import 'package:immich_mobile/gallery/spaces/space_email_invitation_dialog.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:immich_mobile/theme/theme_data.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

import '../test_utils.dart';
import '../widget_tester_extensions.dart';

class _Api extends Mock implements ApiService {}

class _Users extends Mock implements UsersApi {}

final company = CompanyWorkspaceDto.fromJson({
  'id': 'corp',
  'albumId': 'album',
  'name': 'Studio',
  'isOwner': true,
  'active': true,
})!;

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestUtils.init();
  });

  testWidgets('a staff member can search active organizations and submit the selected ID', (tester) async {
    CreateSpaceInput? result;
    CompanyWorkspaceDto workspace(String id, String name, {bool active = true}) =>
        CompanyWorkspaceDto.fromJson({...company.toJson(), 'id': id, 'name': name, 'active': active})!;
    await tester.pumpConsumerWidget(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await CreateSpacePage.open(context);
          },
          child: const Text('Open'),
        ),
      ),
      overrides: [
        companyWorkspacesProvider.overrideWith(
          (_) async => [
            company,
            for (var i = 0; i < 40; i++) workspace('branch-$i', 'Branch $i'),
            workspace('target', 'Sông Ngọc'),
            workspace('closed', 'Sông Ngọc cũ', active: false),
          ],
        ),
      ],
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Team');
    await tester.enterText(find.byType(TextField).at(1), 'Team photos');
    final search = find.byType(TextField).at(2);
    await tester.ensureVisible(search);
    await tester.enterText(search, 'missing');
    await tester.pump();
    expect(find.text('No results'), findsOneWidget);
    await tester.enterText(search, ' SONG NGOC ');
    await tester.pumpAndSettle();
    expect(find.text('Studio'), findsNothing);
    expect(find.text('Sông Ngọc cũ'), findsNothing);
    await tester.ensureVisible(find.text('Sông Ngọc'));
    await tester.tap(find.text('Sông Ngọc'));
    await tester.pumpAndSettle();
    expect(find.text('The organization owner can view and share photos in this space.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Create'));
    await tester.pumpAndSettle();
    expect(result?.name, 'Team');
    expect(result?.companyId, 'target');
    expect(result?.description, 'Team photos');
  });

  testWidgets('Vietnamese create fields stay separated and actions clear the keyboard on a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpConsumerWidget(
      Theme(
        data: getThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          locale: const Locale('vi'),
        ),
        child: const CreateSpacePage(),
      ),
      locale: const Locale('vi'),
      overrides: [
        companyWorkspacesProvider.overrideWith((_) async => [company]),
      ],
    );
    final name = find.byType(TextField).first;
    final scope = find.text('Không gian thuộc về');
    final description = find.byType(TextField).at(1);
    expect(tester.getRect(description).top - tester.getRect(name).bottom, greaterThanOrEqualTo(16));
    expect(tester.getRect(scope).top - tester.getRect(description).bottom, greaterThanOrEqualTo(16));
    await tester.enterText(name, 'Dự án');
    await tester.ensureVisible(description);
    await tester.enterText(description, 'Ảnh khảo sát');
    await tester.pumpAndSettle();
    final create = find.widgetWithText(TextButton, 'Tạo');
    expect(create.hitTestable(), findsOneWidget);
    expect(tester.getRect(create).bottom, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual invitations use the selected role without sending mail', (tester) async {
    SpaceEmailInvitationDtoRoleEnum? invitedRole;
    await tester.pumpConsumerWidget(
      SpaceEmailInvitationDialog(
        roles: const [SpaceEmailInvitationDtoRoleEnum.contributor, SpaceEmailInvitationDtoRoleEnum.editor],
        onCreateLink: (email, role) async {
          expect(email, 'guest@example.test');
          invitedRole = role;
          return 'https://example.test/spaces/invitation/space/code';
        },
      ),
    );
    await tester.enterText(find.byType(TextField), 'guest@example.test');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(invitedRole, SpaceEmailInvitationDtoRoleEnum.editor);
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('personal accounts do not fetch or see the business management body', (tester) async {
    await tester.pumpConsumerWidget(
      const CompanySettings(),
      overrides: [
        businessAccountProvider.overrideWith((_) async => false),
        companyWorkspacesProvider.overrideWith(
          (_) async => throw StateError('Personal settings must not request the company roster'),
        ),
      ],
    );
    expect(find.text('Members'), findsNothing);
    expect(find.text('Invite an employee'), findsNothing);
    expect(find.text('Join company'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('email invitations retain the entered address after SMTP failure and allow retry', (tester) async {
    var attempts = 0;
    await tester.pumpConsumerWidget(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<bool>(
            context: context,
            builder: (_) => CompanyInvitationDialog(
              send: (email) async {
                expect(email, 'linh@example.test');
                if (attempts++ == 0) {
                  throw ApiException(503, 'mail unavailable');
                }
              },
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Send invitation');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'linh@example.test');
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('Email delivery is unavailable'), findsOneWidget);
    expect(find.text('linh@example.test'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('creating a business calls only the company API and its header has no album action', (tester) async {
    final api = _Api();
    final users = _Users();
    final workspaces = <CompanyWorkspaceDto>[];
    when(() => api.usersApi).thenReturn(users);
    when(() => users.createCompany(CompanyCreateDto(name: 'Studio'))).thenAnswer((_) async {
      workspaces.add(company);
      return company;
    });
    await tester.pumpConsumerWidget(
      const CompanySettings(),
      overrides: [
        apiServiceProvider.overrideWithValue(api),
        businessAccountProvider.overrideWith((_) async => true),
        companyWorkspacesProvider.overrideWith((_) async => List.of(workspaces)),
      ],
    );
    final create = find.widgetWithText(TextButton, 'Create organization');
    expect(tester.widget<TextButton>(create).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Studio');
    await tester.pump();
    await tester.tap(create);
    await tester.pumpAndSettle();
    verify(() => users.createCompany(CompanyCreateDto(name: 'Studio'))).called(1);
    final header = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Studio'));
    expect(header.onTap, isNull);
    verifyNever(() => api.albumsApi);
  });

  testWidgets('an older server without employee management does not open or read an album', (tester) async {
    final api = _Api();
    final users = _Users();
    when(() => api.usersApi).thenReturn(users);
    when(() => users.getCompanyManagement(company.id)).thenThrow(ApiException(404, 'missing'));
    await tester.pumpConsumerWidget(
      const CompanySettings(),
      overrides: [
        apiServiceProvider.overrideWithValue(api),
        businessAccountProvider.overrideWith((_) async => true),
        companyWorkspacesProvider.overrideWith((_) async => [company]),
      ],
    );
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(find.text('Employee management for this organization is unavailable on this server.'), findsOneWidget);
    verifyNever(() => api.albumsApi);
  });

  testWidgets('the business owner inspects usage and sets an employee allowance in GiB', (tester) async {
    final api = _Api();
    final users = _Users();
    final management = CompanyManagementDto(
      allocatedBytes: 8,
      availableBytes: 100,
      quotaBytes: 120,
      usedBytes: 3,
      members: [
        CompanyManagementDtoMembersInner(
          email: 'linh@example.test',
          name: 'Linh',
          userId: 'staff',
          limitBytes: 8,
          usedBytes: 3,
        ),
      ],
    );
    when(() => api.usersApi).thenReturn(users);
    when(() => users.getCompanyManagement('corp')).thenAnswer((_) async => management);
    when(
      () => users.setCompanyMemberAllocation('corp', 'staff', CompanyMemberLimitDto(limitBytes: 1610612736)),
    ).thenAnswer((_) async {});
    await tester.pumpConsumerWidget(
      const CompanySettings(),
      overrides: [
        apiServiceProvider.overrideWithValue(api),
        businessAccountProvider.overrideWith((_) async => true),
        companyWorkspacesProvider.overrideWith((_) async => [company]),
      ],
    );
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(find.text('Organization storage'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Linh'), 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Linh'));
    await tester.pumpAndSettle();
    final input = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
    await tester.enterText(input, '0');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull);
    await tester.tap(find.text('MB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GB').last);
    await tester.pumpAndSettle();
    await tester.enterText(input, '1,5');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    verify(
      () => users.setCompanyMemberAllocation('corp', 'staff', CompanyMemberLimitDto(limitBytes: 1610612736)),
    ).called(1);
  });
  testWidgets('switching MB and GB preserves an odd exact byte value and accepts fractional MB', (tester) async {
    int? result;
    const bytes = 134217729;
    await tester.pumpConsumerWidget(
      Builder(
        builder: (ctx) => TextButton(
          onPressed: () async {
            result = await showDialog<int>(
              context: ctx,
              builder: (_) => const CompanyAllocationDialog(name: 'Linh', limitBytes: bytes, usedBytes: 1),
            );
          },
          child: const Text('Open'),
        ),
      ),
    );
    for (final expected in [bytes, 1572864]) {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      if (expected == bytes) {
        await tester.tap(find.text('MB'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('GB').last);
        await tester.pumpAndSettle();
      } else {
        await tester.enterText(find.byType(TextFormField), '1,5');
        await tester.pump();
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(result, expected);
    }
  });

  testWidgets('the active owner sees pending and expired invitations, renames, and resends by email', (tester) async {
    final api = _Api();
    final users = _Users();
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final supported = CompanyWorkspaceDto.fromJson({...company.toJson(), 'supportsEmployeeInvitations': true})!;
    when(() => api.usersApi).thenReturn(users);
    when(() => users.getCompanyManagement(company.id)).thenAnswer(
      (_) async => CompanyManagementDto(
        allocatedBytes: 0,
        quotaBytes: 1000,
        usedBytes: 0,
        availableBytes: 1000,
        members: [
          CompanyManagementDtoMembersInner(
            email: 'joined@example.test',
            name: 'Joined employee',
            userId: 'staff',
            limitBytes: 0,
            usedBytes: 0,
          ),
        ],
      ),
    );
    when(() => users.getCompanyEmployeeInvitations(company.id)).thenAnswer(
      (_) async => [
        for (final state in ['pending', 'expired'])
          CompanyEmployeeInvitationDto.fromJson({
            'id': state,
            'email': '$state@example.test',
            'status': state,
            'delivery': 'queued',
            'expiresAt': '2026-12-12T12:00:00Z',
          })!,
      ],
    );
    when(() => users.updateCompanyName(company.id, CompanyCreateDto(name: 'Studio 2'))).thenAnswer((_) async {});
    when(
      () => users.inviteCompanyEmployee(company.id, CompanyEmployeeInviteDto(email: 'expired@example.test')),
    ).thenAnswer((_) async => null);
    await tester.pumpConsumerWidget(
      const CompanySettings(),
      overrides: [
        apiServiceProvider.overrideWithValue(api),
        businessAccountProvider.overrideWith((_) async => true),
        companyWorkspacesProvider.overrideWith((_) async => [supported]),
      ],
    );
    expect(
      tester.getTopLeft(find.text('pending@example.test')).dy,
      greaterThan(tester.getTopLeft(find.text('Joined employee')).dy),
    );
    expect(find.textContaining('Awaiting acceptance'), findsOneWidget);
    expect(find.textContaining('Expired ·'), findsOneWidget);
    await tester.tap(find.byTooltip('Rename organization'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Studio 2');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    verify(() => users.updateCompanyName(company.id, CompanyCreateDto(name: 'Studio 2'))).called(1);
    await tester.tap(find.byTooltip('Resend invitation').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Send invitation'));
    await tester.pumpAndSettle();
    verify(
      () => users.inviteCompanyEmployee(company.id, CompanyEmployeeInviteDto(email: 'expired@example.test')),
    ).called(1);
    verifyNever(() => users.createCompanyInvitation(company.id));
  });
}
