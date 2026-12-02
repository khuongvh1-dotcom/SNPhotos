# SNPhotos brand assets

`logo-mark.svg` is the supplied static SNPhotos icon. `logo-animated.svg` is the supplied three-second animation with a stationary lens. Both use the same colors on light and dark backgrounds.

`branding/scripts/render-icons.py` renders the launcher icons, masks, splash images, outlined wordmarks, web logos and Flutter animated WebP. The wordmark uses the Google Sans Bold font bundled with the app. To regenerate after updating either SVG, run from the repository root:

```sh
python -m pip install Pillow resvg-py fonttools
python branding/scripts/render-icons.py
```

Android and iOS release workflows run `branding/scripts/apply-branding.sh` before compilation. For a local branded build, run the same script in a disposable checkout before building. It also rewrites upstream translations and source files. `branding/scripts/verify-branding.sh` checks the applied overlay, including the Android 12 splash safe area and iOS icon catalog.
