# whyDTMHP

A native macOS document app, built with AppKit.

## Build and test

Use Xcode 27.2 (Swift 6.4). The app targets macOS 14.0 and later and has no third-party dependencies.

```sh
xcodebuild -project whyDTMHP.xcodeproj -scheme whyDTMHP -destination 'platform=macOS' build
xcodebuild -project whyDTMHP.xcodeproj -scheme whyDTMHP -destination 'platform=macOS' test
```

To run interactively, open `whyDTMHP.xcodeproj`, select the shared `whyDTMHP` scheme and run it on My Mac. The app opens an untitled document; press Command-N to open another. Use File > Open to open PNG or JPEG images, and File > Save As to choose either format. JPEG saves transparent areas against white.

See the [performance baseline](docs/performance.md) for Release measurements and how to repeat them.

Git conventions: [docs/contributing/git](docs/contributing/git/)
