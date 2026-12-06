import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/gallery/spaces/space_member_permissions.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

class _MockSharedSpacesApi extends Mock implements SharedSpacesApi {}

class _MockApiService extends Mock implements ApiService {}

class _FakeUpdateDto extends Fake implements SharedSpaceUpdateDto {}

SharedSpaceResponseDto _space({
  SharedSpaceMemberManagementDto? block,
  Optional<bool?> emailInvitations = const Optional.absent(),
}) => SharedSpaceResponseDto(
  createdAt: '2026-01-01T00:00:00.000Z',
  createdById: 'owner',
  id: 's1',
  name: 'Space',
  updatedAt: '2026-01-01T00:00:00.000Z',
  memberManagement: block == null ? const Optional.absent() : Optional.present(block),
  emailInvitationsEnabled: emailInvitations,
);

SharedSpaceMemberManagementDto _block({bool add = false, bool roles = false}) => SharedSpaceMemberManagementDto(
  canAddMembers: add,
  canChangeRoles: roles,
  editorsCanAddMembers: null,
  editorsCanChangeRoles: null,
  serverEditorsCanAddMembers: false,
  serverEditorsCanChangeRoles: false,
);

void main() {
  group('canAddSpaceMembers / canChangeSpaceRoles', () {
    test('legacy editor permissions are ignored', () {
      expect(canAddSpaceMembers(_space(block: _block(add: true)), SharedSpaceRole.editor), isFalse);
      expect(canAddSpaceMembers(_space(block: _block()), SharedSpaceRole.editor), isFalse);
      expect(canChangeSpaceRoles(_space(block: _block(roles: true)), SharedSpaceRole.editor), isFalse);
      expect(canChangeSpaceRoles(_space(block: _block(add: true)), SharedSpaceRole.editor), isFalse);
    });

    test('server permissions are honored for Space admin role changes', () {
      expect(canChangeSpaceRoles(_space(block: _block(roles: true)), SharedSpaceRole.spaceAdmin), isTrue);
    });

    test('only owners and Space admins may invite and only with explicit server support', () {
      for (final flag in [
        const Optional<bool?>.absent(),
        const Optional<bool?>.present(null),
        const Optional<bool?>.present(false),
        const Optional<bool?>.present(true),
      ]) {
        for (final role in [...SharedSpaceRole.values, null]) {
          expect(
            canAddSpaceMembers(_space(emailInvitations: flag), role),
            flag.orElse(false) == true && (role == SharedSpaceRole.owner || role == SharedSpaceRole.spaceAdmin),
            reason: 'flag=$flag role=$role',
          );
        }
      }
    });

    test('older server: role changes are owner only', () {
      final space = _space();
      expect(canChangeSpaceRoles(space, SharedSpaceRole.owner), isTrue);
      expect(canChangeSpaceRoles(space, SharedSpaceRole.editor), isFalse);
      expect(canChangeSpaceRoles(space, SharedSpaceRole.viewer), isFalse);
    });

    test('space not loaded: hide email invitations', () {
      expect(canAddSpaceMembers(null, SharedSpaceRole.owner), isFalse);
      expect(canAddSpaceMembers(null, SharedSpaceRole.editor), isFalse);
      expect(canChangeSpaceRoles(null, SharedSpaceRole.owner), isTrue);
      expect(canChangeSpaceRoles(null, null), isFalse);
    });
  });

  group('SharedSpaceApiRepository.updateMemberPermission', () {
    late _MockSharedSpacesApi api;
    late _MockApiService apiService;
    late SharedSpaceApiRepository repository;

    setUpAll(() => registerFallbackValue(_FakeUpdateDto()));

    setUp(() {
      api = _MockSharedSpacesApi();
      apiService = _MockApiService();
      when(() => apiService.sharedSpacesApi).thenReturn(api);
      when(() => api.updateSpace(any(), any())).thenAnswer((_) async => _space());
      repository = SharedSpaceApiRepository(apiService);
    });

    Map<String, dynamic> sentBody() {
      final dto = verify(() => api.updateSpace('s1', captureAny())).captured.single as SharedSpaceUpdateDto;
      // ApiClient serialises request bodies with json.encode(dto.toJson()).
      return jsonDecode(jsonEncode(dto.toJson())) as Map<String, dynamic>;
    }

    test('null is sent as an explicit JSON null (reset to server default)', () async {
      await repository.updateMemberPermission('s1', field: 'editorsCanAddMembers', value: null);
      final body = sentBody();
      expect(body.containsKey('editorsCanAddMembers'), isTrue);
      expect(body['editorsCanAddMembers'], isNull);
      expect(body.containsKey('editorsCanChangeRoles'), isFalse);
    });

    test('true / false are sent for the named field only', () async {
      await repository.updateMemberPermission('s1', field: 'editorsCanChangeRoles', value: true);
      expect(sentBody(), {'editorsCanChangeRoles': true});
    });
  });
}
