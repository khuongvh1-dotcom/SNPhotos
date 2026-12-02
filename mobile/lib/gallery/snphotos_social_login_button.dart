import 'package:flutter/material.dart';
import 'package:immich_mobile/gallery/snphotos_login_config.dart';
import 'package:immich_mobile/gallery/snphotos_social_icon.dart';
import 'package:immich_ui/immich_ui.dart';

class SnphotosSocialLoginButton extends StatelessWidget {
  const SnphotosSocialLoginButton({super.key, required this.provider, required this.busy, required this.onPressed});

  final SnphotosSocialProvider provider;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final apple = provider == SnphotosSocialProvider.apple;
    final foreground = apple ? Colors.white : Colors.black;
    final name = apple ? 'Apple' : 'Google';
    final label = Localizations.localeOf(context).languageCode == 'vi' ? 'Tiếp tục với $name' : 'Continue with $name';

    return Padding(
      padding: const EdgeInsets.only(top: ImmichSpacing.sm),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: apple ? Colors.black : Colors.white,
          foregroundColor: foreground,
          side: const BorderSide(color: Color(0xff747775)),
        ),
        icon: busy
            ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: foreground))
            : SnphotosSocialIcon(provider),
        label: Text(label),
      ),
    );
  }
}
