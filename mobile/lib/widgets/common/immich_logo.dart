import 'package:flutter/material.dart';

class ImmichLogo extends StatelessWidget {
  final double size;
  final bool animated;

  const ImmichLogo({super.key, this.size = 100, this.animated = false});

  @override
  Widget build(BuildContext context) {
    return Image(
      image: animated && !MediaQuery.disableAnimationsOf(context)
          ? const AssetImage('assets/snphotos-loader.webp')
          : const AssetImage('assets/immich-logo.png'),
      width: size,
      filterQuality: FilterQuality.high,
      isAntiAlias: true,
    );
  }
}
