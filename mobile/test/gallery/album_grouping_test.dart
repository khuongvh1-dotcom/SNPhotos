import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/domain/models/config/app_config.dart';
import 'package:immich_mobile/domain/models/settings_key.dart';
import 'package:immich_mobile/domain/services/asset.service.dart';
import 'package:immich_mobile/domain/services/user.service.dart';
import 'package:immich_mobile/gallery/album_display_sheet.dart';
import 'package:immich_mobile/gallery/album_grouping.dart';
import 'package:immich_mobile/infrastructure/repositories/remote_album.repository.dart';
import 'package:immich_mobile/infrastructure/repositories/settings.repository.dart';
import 'package:immich_mobile/models/albums/album_search.model.dart';
import 'package:immich_mobile/presentation/widgets/album/album_selector.widget.dart';
import 'package:immich_mobile/providers/album/album_sort_by_options.provider.dart';
import 'package:immich_mobile/providers/infrastructure/album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/asset.provider.dart';
import 'package:immich_mobile/providers/infrastructure/remote_album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/infrastructure/user.provider.dart';
import 'package:mocktail/mocktail.dart';

import '../medium/repository_context.dart';
import '../unit/factories/remote_album_factory.dart';
import '../widget_tester_extensions.dart';

class _Users extends Mock implements UserService {}

class _Assets extends Mock implements AssetService {}

class _SeededAlbums extends RemoteAlbumNotifier {
  _SeededAlbums(this.albums);
  final List<RemoteAlbum> albums;

  @override
  RemoteAlbumState build() => RemoteAlbumState(albums: albums);

  @override
  Future<void> refresh() async {}

  @override
  List<RemoteAlbum> searchAlbums(
    List<RemoteAlbum> albums,
    String query,
    String? userId, [
    QuickFilterMode filterMode = QuickFilterMode.all,
  ]) => albums;
}

class _Settings extends Fake implements SettingsRepository {
  @override
  AppConfig appConfig = const AppConfig();
  final changes = StreamController<AppConfig>.broadcast(sync: true);

  @override
  Stream<AppConfig> watchConfig() => changes.stream;

  @override
  Future<void> write<T, U extends T>(SettingsKey<T> key, U value) async {
    appConfig = appConfig.write(key, value);
    changes.add(appConfig);
  }
}

void main() {
  final span = RemoteAlbumFactory.create(
    id: 'span',
    ownerId: 'me',
    ownerName: 'Zed',
  ).copyWith(startDate: DateTime.utc(2000), endDate: DateTime.utc(2024));
  final sameName = RemoteAlbumFactory.create(
    id: 'other',
    ownerId: 'other',
    ownerName: 'Zed',
  ).copyWith(startDate: DateTime.utc(2010), endDate: DateTime.utc(2024));
  final empty = RemoteAlbumFactory.create(id: 'empty', ownerId: 'a', ownerName: 'Anna');
  final albums = [span, sameName, empty];

  List<LibraryAlbumGroup> group(AlbumGroupMode mode, AlbumSortMode sort, bool descending) => groupLibraryAlbums(
    albums,
    groupBy: mode,
    sortBy: sort,
    descending: descending,
    userId: span.ownerId,
    myAlbums: 'Mine',
    unknownYear: 'Undated',
  );

  test('group by photo year follows the selected date and leaves unknown years last in either direction', () {
    final recent = group(AlbumGroupMode.year, AlbumSortMode.title, true);
    expect(recent.map((g) => g.title), ['2024', 'Undated']);
    expect(recent.first.albums, [span, sameName]);
    expect(group(AlbumGroupMode.year, AlbumSortMode.mostOldest, false).map((g) => g.title), [
      '2000',
      '2010',
      'Undated',
    ]);
    expect(group(AlbumGroupMode.year, AlbumSortMode.mostOldest, true).map((g) => g.title), ['2010', '2000', 'Undated']);
    for (final sort in [AlbumSortMode.created, AlbumSortMode.lastModified]) {
      expect(group(AlbumGroupMode.year, sort, false).single.albums, albums);
    }
    for (final descending in [true, false]) {
      expect(sortByAlbumPhotoDate(albums, AlbumSortMode.mostOldest, descending: descending).last, empty);
    }
  });

  test('owner groups use IDs and move owned albums first or last when reversing', () {
    expect(group(AlbumGroupMode.owner, AlbumSortMode.title, false).map((g) => g.title), ['Mine', 'Anna', 'Zed']);
    expect(group(AlbumGroupMode.owner, AlbumSortMode.title, true).map((g) => g.title), ['Zed', 'Anna', 'Mine']);
  });

  test('list and detail derive capture dates from surviving assets and preserve empty albums', () async {
    final ctx = MediumRepositoryContext();
    addTearDown(ctx.dispose);
    final owner = await ctx.newUser();
    final album = await ctx.newRemoteAlbum(ownerId: owner.id);
    final emptyAlbum = await ctx.newRemoteAlbum(ownerId: owner.id);
    for (final year in [2008, 2019, 2025]) {
      final asset = await ctx.newRemoteAsset(
        ownerId: owner.id,
        localDateTime: DateTime.utc(year, 6),
        deletedAt: year == 2025 ? DateTime.utc(2025, 12) : null,
      );
      await ctx.newRemoteAlbumAsset(albumId: album.id, assetId: asset.id);
    }
    final repository = RemoteAlbumRepository(ctx.db);
    final list = await repository.getAll();
    final hydrated = list.singleWhere((item) => item.id == album.id);
    expect(hydrated.startDate!.toUtc().year, 2008);
    expect(hydrated.endDate!.toUtc().year, 2019);
    expect((await repository.get(album.id))!.endDate, hydrated.endDate);
    expect(list.singleWhere((item) => item.id == emptyAlbum.id).endDate, isNull);
  });

  test('grouping, direction and collapsed groups persist separately from existing sort settings', () async {
    final ctx = MediumRepositoryContext();
    final settings = await SettingsRepository.ensureInitialized(ctx.db);
    addTearDown(() async {
      await SettingsRepository.reset();
      await ctx.dispose();
    });
    expect(defaultConfig.album.groupBy, AlbumGroupMode.year);
    await settings.write(SettingsKey.albumSortMode, AlbumSortMode.title);
    await settings.write(SettingsKey.albumGroupBy, AlbumGroupMode.owner);
    await settings.write(SettingsKey.albumGroupDescending, false);
    await settings.write(SettingsKey.albumCollapsedGroups, ['owner/me']);
    await settings.refresh();
    final stored = settings.appConfig.album;
    expect(stored.groupBy, AlbumGroupMode.owner);
    expect(stored.groupDescending, isFalse);
    expect(stored.sortMode, AlbumSortMode.title);
    expect(stored.collapsedGroups, ['owner/me']);
  });

  testWidgets('library menu groups actual tiles, reverses the group order, and remembers a collapsed section', (
    tester,
  ) async {
    final users = _Users();
    when(users.tryGetMyUser).thenReturn(null);
    when(users.watchMyUser).thenAnswer((_) => const Stream.empty());
    final assets = _Assets();
    when(() => assets.getRemoteAsset(any())).thenAnswer((_) async => null);
    final settings = _Settings();
    addTearDown(settings.changes.close);
    final chosen = <String>[];
    await tester.pumpConsumerWidget(
      CustomScrollView(
        slivers: [AlbumSelector(libraryDisplayOptions: true, onAlbumSelected: (album) => chosen.add(album.id))],
      ),
      overrides: [
        userServiceProvider.overrideWithValue(users),
        assetServiceProvider.overrideWithValue(assets),
        remoteAlbumProvider.overrideWith(() => _SeededAlbums([span, empty])),
        settingsProvider.overrideWithValue(settings),
      ],
    );
    expect(find.text('2024'), findsOneWidget);
    Future<void> chooseDisplayOption(String label) async {
      await tester.tap(find.text('Sort and group'));
      await tester.pumpAndSettle();
      final option = find.widgetWithText(ListTile, label);
      await tester.drag(find.byType(AlbumDisplaySheet), const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await chooseDisplayOption('Group by owner');
    expect(settings.appConfig.album.groupBy, AlbumGroupMode.owner);
    expect(tester.getTopLeft(find.text('Anna')).dy, lessThan(tester.getTopLeft(find.text('Zed')).dy));
    await chooseDisplayOption('Group by owner');
    expect(tester.getTopLeft(find.text('Anna')).dy, greaterThan(tester.getTopLeft(find.text('Zed')).dy));
    await tester.tap(find.text(span.name));
    expect(chosen, [span.id]);
    await tester.tap(find.text('Zed'));
    await tester.pumpAndSettle();
    expect(find.text(span.name), findsNothing);
    expect(settings.appConfig.album.collapsedGroups, ['owner/${span.ownerId}']);
    await chooseDisplayOption('Expand all');
    expect(find.text(span.name), findsOneWidget);
    await chooseDisplayOption('Collapse all');
    expect(find.text(empty.name), findsNothing);
    expect(find.text(span.name), findsNothing);
  });

  testWidgets('the display sheet shows both choices and disables year for creation and modification dates', (
    tester,
  ) async {
    for (final sort in [AlbumSortMode.created, AlbumSortMode.lastModified]) {
      await tester.pumpConsumerWidget(
        AlbumDisplaySheet(sortBy: sort, sortDescending: true, groupBy: AlbumGroupMode.year, groupDescending: false),
      );
      final rows = tester.widgetList<ListTile>(find.byType(ListTile, skipOffstage: false));
      expect(rows.where((row) => row.selected), hasLength(2));
      final year = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Group by year', skipOffstage: false));
      expect(year.enabled, isFalse);
      expect(
        tester.widget<ListTile>(find.widgetWithText(ListTile, 'No grouping', skipOffstage: false)).selected,
        isTrue,
      );
    }
  });
}
