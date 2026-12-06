import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/user.model.dart';
import 'package:immich_mobile/domain/services/user.service.dart';
import 'package:immich_mobile/gallery/spaces/space_member_permissions.dart';
import 'package:immich_mobile/pages/library/spaces/space_members.page.dart';
import 'package:immich_mobile/providers/shared_space.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

import '../../test_utils.dart';
import '../../widget_tester_extensions.dart';

class _MockUserService extends Mock implements UserService {}

class _MockSpaceRepository extends Mock implements SharedSpaceApiRepository {}

class _StubCurrentUser extends CurrentUserProvider {
  _StubCurrentUser(super.service, UserDto? initial) {
    state = initial;
  }
}

const _spaceId = 'space-1';

SharedSpaceMemberResponseDto _member(String id, SharedSpaceRole role) => SharedSpaceMemberResponseDto(
  email: '$id@example.com',
  joinedAt: '2026-01-01T00:00:00.000Z',
  name: id,
  role: role,
  sharePersonMetadata: false,
  showInTimeline: true,
  userId: id,
);

SharedSpaceResponseDto _space({bool? add, bool? roles, bool company = false, bool? emailInvitations}) =>
    SharedSpaceResponseDto(
      createdAt: '2026-01-01T00:00:00.000Z',
      createdById: 'owner',
      id: _spaceId,
      isCompanySpace: Optional.present(company),
      emailInvitationsEnabled: emailInvitations == null ? const Optional.absent() : Optional.present(emailInvitations),
      name: 'Space',
      updatedAt: '2026-01-01T00:00:00.000Z',
      memberManagement: add == null
          ? const Optional.absent()
          : Optional.present(
              SharedSpaceMemberManagementDto(
                canAddMembers: add,
                canChangeRoles: roles ?? false,
                editorsCanAddMembers: null,
                editorsCanChangeRoles: null,
                serverEditorsCanAddMembers: false,
                serverEditorsCanChangeRoles: false,
              ),
            ),
    );

List<Override> _overrides(String me, SharedSpaceResponseDto space) {
  final user = UserDto(id: me, email: '$me@example.com', name: me, profileChangedAt: DateTime(2024, 1, 1));
  final userService = _MockUserService();
  when(() => userService.tryGetMyUser()).thenReturn(user);
  when(() => userService.watchMyUser()).thenAnswer((_) => const Stream<UserDto?>.empty());
  return [
    currentUserProvider.overrideWith((ref) => _StubCurrentUser(userService, user)),
    sharedSpaceProvider(_spaceId).overrideWith((_) async => space),
    sharedSpaceMembersProvider(_spaceId).overrideWith(
      (_) async => [
        _member('owner', SharedSpaceRole.owner),
        _member('admin', SharedSpaceRole.spaceAdmin),
        _member('ed', SharedSpaceRole.editor),
        _member('ed2', SharedSpaceRole.editor),
        _member('vw', SharedSpaceRole.viewer),
      ],
    ),
  ];
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestUtils.init();
  });

  Future<void> pump(WidgetTester tester, String me, SharedSpaceResponseDto space) =>
      tester.pumpConsumerWidget(const SpaceMembersPage(spaceId: _spaceId), overrides: _overrides(me, space));

  testWidgets('legacy editor delegation does not display the add button', (tester) async {
    await pump(tester, 'ed', _space(add: true, roles: false));
    expect(find.byIcon(Icons.person_add_outlined), findsNothing);
  });

  testWidgets('plain editor sees neither add button nor role sheet', (tester) async {
    await pump(tester, 'ed', _space(add: false, roles: false));
    expect(find.byIcon(Icons.person_add_outlined), findsNothing);
    await tester.tap(find.text('vw'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.visibility_outlined), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
  });

  testWidgets('personal Space admin can change content roles', (tester) async {
    await pump(tester, 'admin', _space(add: true, roles: true));
    await tester.tap(find.text('vw'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
  });

  testWidgets('company Space admin can remove members with content roles', (tester) async {
    await pump(tester, 'admin', _space(add: true, roles: true, company: true));
    await tester.tap(find.text('vw'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_remove_outlined), findsOneWidget);
    expect(find.byIcon(Icons.admin_panel_settings_outlined), findsNothing);
  });

  testWidgets('the Vietnamese role choices use the short content permissions', (tester) async {
    await tester.pumpConsumerWidget(
      const SpaceMembersPage(spaceId: _spaceId),
      overrides: _overrides('owner', _space(roles: true)),
      locale: const Locale('vi'),
    );
    await tester.tap(find.text('vw'));
    await tester.pumpAndSettle();
    for (final label in ['Xem', 'Thêm', 'Chỉnh sửa']) {
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(label)), findsOneWidget);
    }
  });

  testWidgets('editor with canChangeRoles gets no sheet for an owner target', (tester) async {
    await pump(tester, 'ed', _space(add: false, roles: true));
    await tester.tap(find.text('owner@example.com'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
  });

  testWidgets('owner sees add and remove with the old settings hidden', (tester) async {
    await pump(tester, 'owner', _space(add: true, roles: true, emailInvitations: true));
    expect(find.byType(SpaceMemberPermissionSettings), findsNothing);
    expect(find.byIcon(Icons.person_add_outlined), findsOneWidget);
    await tester.tap(find.text('vw'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_remove_outlined), findsOneWidget);
  });

  testWidgets('older server: direct member selection is hidden from owners', (tester) async {
    await pump(tester, 'owner', _space());
    expect(find.byIcon(Icons.person_add_outlined), findsNothing);
    expect(find.text('Server default (off)'), findsNothing);
  });

  testWidgets('a Space admin enters an email and sends the invitation without adding a member row', (tester) async {
    final repository = _MockSpaceRepository();
    when(() => repository.inviteMemberByEmail(_spaceId, 'invitee@example.com')).thenAnswer((_) async {});
    await tester.pumpConsumerWidget(
      const SpaceMembersPage(spaceId: _spaceId),
      overrides: [
        ..._overrides('admin', _space(emailInvitations: true)),
        sharedSpaceApiRepositoryProvider.overrideWithValue(repository),
      ],
    );
    await tester.tap(find.byIcon(Icons.person_add_outlined));
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Send invitation');
    final email = find.byType(TextField);
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.enterText(email, 'invalid');
    await tester.tap(send);
    await tester.pump();
    verifyZeroInteractions(repository);
    await tester.enterText(email, '  invitee@example.com ');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('invitee@example.com'), findsNothing);
    verify(() => repository.inviteMemberByEmail(_spaceId, 'invitee@example.com')).called(1);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('older server: editor sees no add button and no role sheet', (tester) async {
    await pump(tester, 'ed', _space());
    expect(find.byIcon(Icons.person_add_outlined), findsNothing);
    await tester.tap(find.text('vw'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.visibility_outlined), findsNothing);
  });
}
