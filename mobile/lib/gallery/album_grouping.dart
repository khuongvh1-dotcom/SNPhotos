import 'package:collection/collection.dart';
import 'package:diacritic/diacritic.dart';
import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/providers/album/album_sort_by_options.provider.dart';

DateTime? _photoDate(RemoteAlbum album, AlbumSortMode sort) =>
    sort == AlbumSortMode.mostOldest ? album.startDate : album.endDate;

/// The Web album list keeps undated albums last for both sort directions.
List<RemoteAlbum> sortByAlbumPhotoDate(List<RemoteAlbum> albums, AlbumSortMode mode, {required bool descending}) {
  final result = albums.toList();
  mergeSort(
    result,
    compare: (a, b) {
      final first = _photoDate(a, mode);
      final second = _photoDate(b, mode);
      if (first == null) {
        return second == null ? 0 : 1;
      }
      if (second == null) {
        return -1;
      }
      return descending ? second.compareTo(first) : first.compareTo(second);
    },
  );
  return result;
}

typedef LibraryAlbumGroup = ({String? id, String title, List<RemoteAlbum> albums});

List<LibraryAlbumGroup> groupLibraryAlbums(
  List<RemoteAlbum> albums, {
  required AlbumGroupMode groupBy,
  required AlbumSortMode sortBy,
  required bool descending,
  required String? userId,
  required String myAlbums,
  required String unknownYear,
}) {
  if (groupBy == AlbumGroupMode.none || !groupBy.availableFor(sortBy) || albums.isEmpty) {
    return [(id: null, title: '', albums: albums)];
  }
  final groups = <String?, List<RemoteAlbum>>{};
  for (final album in albums) {
    final id = groupBy == AlbumGroupMode.owner ? album.ownerId : _photoDate(album, sortBy)?.toUtc().year.toString();
    (groups[id] ??= []).add(album);
  }
  final result = groups.entries.map((entry) {
    final title = groupBy == AlbumGroupMode.year
        ? entry.key ?? unknownYear
        : entry.key == userId
        ? myAlbums
        : entry.value.first.ownerName;
    return (id: entry.key, title: title, albums: entry.value);
  }).toList();
  result.sort((a, b) {
    final direction = descending ? -1 : 1;
    if (groupBy == AlbumGroupMode.year) {
      if (a.id == null) {
        return b.id == null ? 0 : 1;
      }
      if (b.id == null) {
        return -1;
      }
      return int.parse(a.id!).compareTo(int.parse(b.id!)) * direction;
    }
    if (a.id == b.id) {
      return 0;
    }
    if (a.id == userId) {
      return -direction;
    }
    if (b.id == userId) {
      return direction;
    }
    final byName = removeDiacritics(a.title.toLowerCase()).compareTo(removeDiacritics(b.title.toLowerCase()));
    return (byName == 0 ? a.id!.compareTo(b.id!) : byName) * direction;
  });
  return result;
}
