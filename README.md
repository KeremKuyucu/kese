# flutter_finance_tracker

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Store images and listing

```bash
# Renders the app's real screens (no device needed) -> store/images/
# Requires Python with Pillow, and Chrome or Edge.
python tool/store/build_images.py
```

Headlines are in `tool/store/captions.json`; the sample records are made up in `tool/store/capture_test.dart`. Regenerate the images after a visible design change and look at the result.

The **Kese – Update Store Listing** workflow sends `store/store_listing.txt` and `store/images/` to Google Play. It only sends what changed; `preview` lists the differences first.

## License

Copyright (C) 2026 Kerem Kuyucu. Licensed under the [GNU General Public License v3.0](LICENSE).
