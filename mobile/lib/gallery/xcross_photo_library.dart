import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:openapi/api.dart';

class XcrossPhotoLibrary extends StatefulWidget {
  const XcrossPhotoLibrary({
    super.key,
    required this.client,
    required this.user,
    required this.onSignOut,
    required this.signingOut,
    required this.error,
  });

  final ApiClient client;
  final UserAdminResponseDto user;
  final VoidCallback onSignOut;
  final bool signingOut;
  final String? error;

  @override
  State<XcrossPhotoLibrary> createState() => _XcrossPhotoLibraryState();
}

class _XcrossPhotoLibraryState extends State<XcrossPhotoLibrary> {
  int _page = 1;
  late Future<SearchAssetResponseDto> _result = _loadPage(1);

  Future<SearchAssetResponseDto> _loadPage(int page) async {
    final result = await SearchApi(widget.client).searchAssets(
      MetadataSearchDto(
        ownerId: Optional.present(widget.user.id),
        visibility: const Optional.present(AssetVisibility.timeline),
        type: const Optional.present(AssetTypeEnum.IMAGE),
        page: Optional.present(page),
        size: const Optional.present(36),
      ),
    );
    if (result == null) {
      throw StateError('Missing photo search response');
    }
    return result.assets;
  }

  void _showPage(int page) {
    setState(() {
      _page = page;
      _result = _loadPage(page);
    });
  }

  void _openPhoto(AssetResponseDto asset) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(asset.originalFileName)),
          body: Center(
            child: InteractiveViewer(
              child: _LibraryPhoto(
                client: widget.client,
                assetId: asset.id,
                size: AssetMediaSize.preview,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thư viện ảnh'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: widget.signingOut ? null : () => _showPage(1),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: widget.signingOut ? null : widget.onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(padding: const EdgeInsets.all(12), child: Text(widget.user.name)),
            if (widget.signingOut) const LinearProgressIndicator(),
            if (widget.error case final error?) Text(error),
            Expanded(
              child: FutureBuilder<SearchAssetResponseDto>(
                future: _result,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final assets = snapshot.data;
                  if (assets == null) {
                    return Center(
                      child: OutlinedButton(onPressed: () => _showPage(_page), child: const Text('Thử tải lại ảnh')),
                    );
                  }
                  if (assets.items.isEmpty && _page == 1) {
                    return const Center(child: Text('Chưa có ảnh trong thư viện staging.'));
                  }
                  final next = int.tryParse(assets.nextPage ?? '');
                  return Column(
                    children: [
                      Expanded(
                        child: GridView.builder(
                          key: ValueKey(_page),
                          padding: const EdgeInsets.all(4),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 155,
                            crossAxisSpacing: 3,
                            mainAxisSpacing: 3,
                          ),
                          itemCount: assets.items.length,
                          itemBuilder: (context, index) {
                            final asset = assets.items[index];
                            return InkWell(
                              onTap: widget.signingOut ? null : () => _openPhoto(asset),
                              child: _LibraryPhoto(
                                key: ValueKey(asset.id),
                                client: widget.client,
                                assetId: asset.id,
                                size: AssetMediaSize.thumbnail,
                                fit: BoxFit.cover,
                              ),
                            );
                          },
                        ),
                      ),
                      if (_page > 1 || next != null)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            TextButton(
                              onPressed: _page > 1 ? () => _showPage(_page - 1) : null,
                              child: const Text('Trước'),
                            ),
                            Text('Trang $_page'),
                            TextButton(
                              onPressed: next != null && next > _page ? () => _showPage(next) : null,
                              child: const Text('Sau'),
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryPhoto extends StatefulWidget {
  const _LibraryPhoto({super.key, required this.client, required this.assetId, required this.size, required this.fit});

  final ApiClient client;
  final String assetId;
  final AssetMediaSize size;
  final BoxFit fit;

  @override
  State<_LibraryPhoto> createState() => _LibraryPhotoState();
}

class _LibraryPhotoState extends State<_LibraryPhoto> {
  late final Future<Uint8List> _image = _loadImage();

  Future<Uint8List> _loadImage() async {
    final response = await AssetsApi(widget.client).viewAssetWithHttpInfo(widget.assetId, size: widget.size);
    if (response.statusCode != 200) {
      throw StateError('Could not load photo');
    }
    return response.bodyBytes;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _image,
      builder: (context, snapshot) {
        if (snapshot.data case final bytes?) {
          return Image.memory(
            bytes,
            fit: widget.fit,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
          );
        }
        return Center(
          child: snapshot.hasError ? const Icon(Icons.broken_image_outlined) : const CircularProgressIndicator(),
        );
      },
    );
  }
}
