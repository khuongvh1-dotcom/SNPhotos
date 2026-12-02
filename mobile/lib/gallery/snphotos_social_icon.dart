import 'package:flutter/widgets.dart';
import 'package:immich_mobile/gallery/snphotos_login_config.dart';

class SnphotosSocialIcon extends StatelessWidget {
  const SnphotosSocialIcon(this.provider, {super.key});

  final SnphotosSocialProvider provider;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset('assets/snphotos-social-${provider.name}.png', excludeFromSemantics: true);
    // Apple's badge includes a black margin. Crop it to match the visible height of Google's mark.
    return SizedBox.square(
      dimension: 18,
      child: provider == SnphotosSocialProvider.apple
          ? ClipRect(
              child: OverflowBox(
                alignment: const Alignment(0, -0.2),
                minWidth: 40,
                maxWidth: 40,
                minHeight: 40,
                maxHeight: 40,
                child: image,
              ),
            )
          : image,
    );
  }
}
