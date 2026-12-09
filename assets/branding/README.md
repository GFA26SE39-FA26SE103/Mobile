# Supermarket Ops brand

`logo.svg` is the approved teal aisle-S symbol shared with the web frontend.
`logo.png` is its 256 px transparent raster export for Flutter's `Image.asset`.

Regenerate the raster assets with Python + Pillow:

```text
python tool/generate_brand_assets.py
```

This updates only the in-app logo and the five existing Android launcher PNGs.
It does not build an APK. The team can build/install Android using its normal
workflow. Notification behavior and iOS files are unchanged.
