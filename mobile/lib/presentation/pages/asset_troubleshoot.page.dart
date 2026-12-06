import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/domain/models/exif.model.dart';
import 'package:immich_mobile/extensions/platform_extensions.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/infrastructure/asset.provider.dart';

@RoutePage()
class AssetTroubleshootPage extends StatelessWidget {
  final BaseAsset asset;

  const AssetTroubleshootPage({super.key, required this.asset});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t.asset_troubleshoot)),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: _AssetDetailsView(asset: asset),
        ),
      ),
    );
  }
}

class _AssetDetailsView extends StatelessWidget {
  final BaseAsset asset;

  const _AssetDetailsView({required this.asset});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AssetPropertiesSection(asset: asset),
        const SizedBox(height: 16),
        Text(
          context.t.matching_assets,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        if (asset.checksum != null) ...[
          _LocalAssetsSection(asset: asset),
          const SizedBox(height: 16),
          _RemoteAssetSection(asset: asset),
        ] else ...[
          _PropertySectionCard(
            title: 'local_assets',
            properties: [_PropertyItem(label: 'status', value: context.t.no_checksum_local)],
          ),
          const SizedBox(height: 16),
          _PropertySectionCard(
            title: 'remote_assets',
            properties: [_PropertyItem(label: 'status', value: context.t.no_checksum_remote)],
          ),
        ],
      ],
    );
  }
}

class _AssetPropertiesSection extends ConsumerStatefulWidget {
  final BaseAsset asset;

  const _AssetPropertiesSection({required this.asset});

  @override
  ConsumerState createState() => _AssetPropertiesSectionState();
}

class _AssetPropertiesSectionState extends ConsumerState<_AssetPropertiesSection> {
  List<_PropertyItem> properties = [];

  @override
  void initState() {
    super.initState();
    unawaited(
      _buildAssetProperties(widget.asset).whenComplete(() {
        if (mounted) {
          setState(() {});
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _getAssetTypeTitle(widget.asset);

    return _PropertySectionCard(title: title, properties: properties);
  }

  Future<void> _buildAssetProperties(BaseAsset asset) async {
    _addCommonProperties();

    if (asset is LocalAsset) {
      await _addLocalAssetProperties(asset);
    } else if (asset is RemoteAsset) {
      await _addRemoteAssetProperties(asset);
    }
  }

  void _addCommonProperties() {
    final asset = widget.asset;
    properties.addAll([
      _PropertyItem(label: 'name', value: asset.name),
      _PropertyItem(label: 'checksum', value: asset.checksum),
      _PropertyItem(label: 'type', value: asset.type.toString()),
      _PropertyItem(label: 'created_at', value: asset.createdAt.toString()),
      _PropertyItem(label: 'updated_at', value: asset.updatedAt.toString()),
      _PropertyItem(label: 'width', value: asset.width?.toString()),
      _PropertyItem(label: 'height', value: asset.height?.toString()),
      _PropertyItem(label: 'duration', value: asset.durationMs != null ? '${asset.durationMs} ms' : null),
      _PropertyItem(label: 'favorite', flag: asset.isFavorite),
      _PropertyItem(label: 'edited', flag: asset.isEdited),
    ]);
  }

  Future<void> _addLocalAssetProperties(LocalAsset asset) async {
    properties.insertAll(0, [
      _PropertyItem(label: 'local_id', value: asset.id),
      _PropertyItem(label: 'snphotos_mobile_remote_id', value: asset.remoteId),
    ]);

    properties.insert(4, _PropertyItem(label: 'orientation', value: asset.orientation.toString()));
    final albums = await ref.read(assetServiceProvider).getSourceAlbums(asset.id);
    properties.add(_PropertyItem(label: 'album', value: albums.map((a) => a.name).join(', ')));
    if (CurrentPlatform.isIOS) {
      properties.add(_PropertyItem(label: 'snphotos_mobile_cloud_id', value: asset.cloudId));
      properties.add(_PropertyItem(label: 'snphotos_mobile_adjustment_time', value: asset.adjustmentTime?.toString()));
    }
    properties.add(
      _PropertyItem(
        label: 'snphotos_mobile_coordinates',
        value: asset.hasCoordinates ? '${asset.latitude}, ${asset.longitude}' : null,
      ),
    );
  }

  Future<void> _addRemoteAssetProperties(RemoteAsset asset) async {
    properties.insertAll(0, [
      _PropertyItem(label: 'snphotos_mobile_remote_id', value: asset.id),
      _PropertyItem(label: 'local_id', value: asset.localId),
      _PropertyItem(label: 'snphotos_mobile_owner_id', value: asset.ownerId),
    ]);

    final additionalProps = <_PropertyItem>[
      _PropertyItem(label: 'snphotos_mobile_thumb_hash', value: asset.thumbHash),
      _PropertyItem(label: 'visibility', value: asset.visibility.toString()),
      _PropertyItem(label: 'snphotos_mobile_stack_id', value: asset.stackId),
      _PropertyItem(label: 'snphotos_mobile_live_photo_id', value: asset.livePhotoVideoId),
    ];

    properties.insertAll(4, additionalProps);

    final exif = await ref.read(assetServiceProvider).watchExif(asset).first;
    if (exif != null) {
      _addExifProperties(exif);
    } else {
      properties.add(const _PropertyItem(label: 'exif', value: null));
    }
  }

  void _addExifProperties(ExifInfo exif) {
    properties.addAll([
      _PropertyItem(
        label: 'file_size',
        value: exif.fileSize != null ? '${(exif.fileSize! / 1024 / 1024).toStringAsFixed(2)} MB' : null,
      ),
      _PropertyItem(label: 'description', value: exif.description),
      _PropertyItem(label: 'date_time_original', value: exif.dateTimeOriginal?.toString()),
      _PropertyItem(label: 'timezone', value: exif.timeZone),
      _PropertyItem(label: 'make', value: exif.make),
      _PropertyItem(label: 'camera_model', value: exif.model),
      _PropertyItem(label: 'lens_model', value: exif.lens),
      _PropertyItem(label: 'f_number', value: exif.f != null ? 'f/${exif.fNumber}' : null),
      _PropertyItem(label: 'focal_length', value: exif.mm != null ? '${exif.focalLength}mm' : null),
      _PropertyItem(label: 'iso', value: exif.iso?.toString()),
      _PropertyItem(label: 'exposure_time', value: exif.exposureTime.isNotEmpty ? exif.exposureTime : null),
      _PropertyItem(
        label: 'snphotos_mobile_coordinates',
        value: exif.hasCoordinates ? '${exif.latitude}, ${exif.longitude}' : null,
      ),
      _PropertyItem(
        label: 'location',
        value: [exif.city, exif.state, exif.country].where((e) => e != null && e.isNotEmpty).join(', '),
      ),
    ]);
  }

  String _getAssetTypeTitle(BaseAsset asset) {
    if (asset is LocalAsset) {
      return 'local';
    }
    if (asset is RemoteAsset) {
      return 'remote';
    }
    return 'details';
  }
}

class _LocalAssetsSection extends ConsumerWidget {
  final BaseAsset asset;

  const _LocalAssetsSection({required this.asset});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assetService = ref.watch(assetServiceProvider);

    return FutureBuilder<List<LocalAsset?>>(
      future: assetService.getLocalAssetsByChecksum(asset.checksum!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _PropertySectionCard(
            title: 'local_assets',
            properties: [_PropertyItem(label: 'status', value: context.t.loading)],
          );
        }

        if (snapshot.hasError) {
          return _PropertySectionCard(
            title: 'local_assets',
            properties: [_PropertyItem(label: 'error', value: snapshot.error.toString())],
          );
        }

        final localAssets = snapshot.data?.cast<LocalAsset>() ?? [];
        if (asset is LocalAsset) {
          localAssets.removeWhere((a) => a.id == (asset as LocalAsset).id);

          if (localAssets.isEmpty) {
            return const SizedBox.shrink();
          }
        }

        if (localAssets.isEmpty) {
          return _PropertySectionCard(
            title: 'local_assets',
            properties: [_PropertyItem(label: 'status', value: context.t.no_local_assets_found)],
          );
        }

        return Column(
          children: [
            if (localAssets.length > 1)
              _PropertySectionCard(
                title: 'local_assets',
                properties: [_PropertyItem(label: 'total', value: localAssets.length.toString())],
              ),
            ...localAssets.map((localAsset) {
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _AssetPropertiesSection(asset: localAsset),
              );
            }),
          ],
        );
      },
    );
  }
}

class _RemoteAssetSection extends ConsumerWidget {
  final BaseAsset asset;

  const _RemoteAssetSection({required this.asset});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assetService = ref.watch(assetServiceProvider);

    if (asset is RemoteAsset) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<List<RemoteAsset>>(
      future: assetService.getAllRemoteAssetDebugByChecksum(asset.checksum!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _PropertySectionCard(
            title: 'remote_assets',
            properties: [_PropertyItem(label: 'status', value: context.t.loading)],
          );
        }

        if (snapshot.hasError) {
          return _PropertySectionCard(
            title: 'remote_assets',
            properties: [_PropertyItem(label: 'error', value: snapshot.error.toString())],
          );
        }

        final remoteAsset = snapshot.data?.firstOrNull;

        if (remoteAsset == null) {
          return _PropertySectionCard(
            title: 'remote_assets',
            properties: [_PropertyItem(label: 'status', value: context.t.no_remote_assets_found)],
          );
        }

        return _AssetPropertiesSection(asset: remoteAsset);
      },
    );
  }
}

class _PropertySectionCard extends StatelessWidget {
  final String title;
  final List<_PropertyItem> properties;

  const _PropertySectionCard({required this.title, required this.properties});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.tr(context: context),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...properties,
          ],
        ),
      ),
    );
  }
}

class _PropertyItem extends StatelessWidget {
  final String label;
  final String? value;
  final bool? flag;

  const _PropertyItem({required this.label, this.value, this.flag});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '${label.tr(context: context)}:',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              flag == null ? (value ?? context.t.not_available) : (flag! ? context.t.yes : context.t.no),
              style: TextStyle(color: Theme.of(context).colorScheme.secondary),
            ),
          ),
        ],
      ),
    );
  }
}
