import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/gallery/spaces/space_storage_settings.dart';
import 'package:immich_mobile/presentation/widgets/spaces/space_detail_kebab.widget.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

import '../widget_tester_extensions.dart';

class _Repository extends Mock implements SharedSpaceApiRepository {}

class _Api extends Mock implements ApiService {}

class _Spaces extends Mock implements SharedSpacesApi {}

void main() {
  const owner = SpaceStorageSettingsDtoModeEnum.owner;
  const contributor = SpaceStorageSettingsDtoModeEnum.contributor;
  const spaceId = 'shared-space';
  late _Repository repo;
  late SpaceStorageSettingsDto data;

  setUp(() {
    repo = _Repository();
    data = SpaceStorageSettingsDto.fromJson({
      'mode': 'owner',
      'usedBytes': 1048576,
      'unattributedBytes': 0,
      'members': [
        {'userId': 'user', 'name': 'Linh', 'email': 'linh@example.test', 'usedBytes': 0, 'limitBytes': 1048576},
      ],
    })!;
    when(() => repo.getStorageSettings(spaceId)).thenAnswer((_) async => data);
  });

  Future<void> open(WidgetTester tester) => tester.pumpConsumerWidget(
    const SpaceStorageSettingsPage(spaceId: spaceId, company: true),
    overrides: [sharedSpaceApiRepositoryProvider.overrideWithValue(repo)],
  );

  test('the API repository forwards storage reads and payer changes', () async {
    final service = _Api();
    final spaces = _Spaces();
    final repository = SharedSpaceApiRepository(service);
    when(() => service.sharedSpacesApi).thenReturn(spaces);
    when(() => spaces.getSpaceStorageSettings(spaceId)).thenAnswer((_) async => data);
    final mode = SpaceStorageModeDto(mode: SpaceStorageModeDtoModeEnum.contributor);
    when(() => spaces.setSpaceStorageMode(spaceId, mode)).thenAnswer((_) async {});
    expect(await repository.getStorageSettings(spaceId), same(data));
    await repository.setStorageMode(spaceId, contributor);
    verify(() => spaces.setSpaceStorageMode(spaceId, mode)).called(1);
  });

  test('only owners and space admins can see storage on supporting servers', () {
    final space = SharedSpaceResponseDto(
      id: spaceId,
      createdAt: 'now',
      updatedAt: 'now',
      createdById: 'creator',
      name: 'Team',
    );
    expect(canManageSpaceStorage(space, SharedSpaceRole.owner), false);
    space.supportsStorageSettings = const Optional.present(true);
    for (final role in SharedSpaceRole.values) {
      expect(canManageSpaceStorage(space, role), role == SharedSpaceRole.owner || role == SharedSpaceRole.spaceAdmin);
    }
  });

  testWidgets('the detail menu opens storage settings and saves contributor billing', (tester) async {
    when(() => repo.setStorageMode(spaceId, contributor)).thenAnswer((_) async => data.mode = contributor);
    await tester.pumpConsumerWidget(
      Builder(
        builder: (context) => SpaceDetailKebab(
          canEdit: true,
          canDelete: false,
          showInTimeline: false,
          timelineBusy: false,
          showPeople: false,
          onToggleTimeline: () {},
          onPeople: () {},
          onMembers: () {},
          onEdit: () {},
          onDelete: () {},
          onStorage: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const SpaceStorageSettingsPage(spaceId: spaceId, company: true)),
          ),
        ),
      ),
      overrides: [sharedSpaceApiRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.tap(find.byKey(const Key('space-detail-kebab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('space-detail-kebab-storage')));
    await tester.pumpAndSettle();
    expect(find.text('1.0 MiB used'), findsOneWidget);
    expect(find.text('Space owner'), findsOneWidget);
    await tester.tap(find.text('Space owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Person adding the photo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    verify(() => repo.setStorageMode(spaceId, contributor)).called(1);
    expect(data.mode, contributor);
  });

  testWidgets('Space storage only shows totals and payer controls, even with a legacy roster response', (tester) async {
    await open(tester);
    expect(find.text('1.0 MiB used'), findsOneWidget);
    expect(find.text('Space owner'), findsOneWidget);
    expect(find.text('Linh'), findsNothing);
    expect(find.textContaining('linh@example.test'), findsNothing);
    expect(find.text('Members'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a failed read offers retry and a failed server write leaves the saved setting unchanged', (
    tester,
  ) async {
    when(() => repo.getStorageSettings(spaceId)).thenThrow(ApiException(503, 'unavailable'));
    await open(tester);
    expect(find.text('Linh'), findsNothing);
    when(() => repo.getStorageSettings(spaceId)).thenAnswer((_) async => data);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    when(() => repo.setStorageMode(spaceId, contributor)).thenThrow(ApiException(409, 'capacity'));
    await tester.tap(find.text('Space owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Person adding the photo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('exceeds a storage limit'), findsOneWidget);
    expect(data.mode, owner);
  });
}
