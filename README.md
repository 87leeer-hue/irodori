# Irodori iOS

Native iOS shell for the Irodori practice page, same unsigned IPA pipeline as 精听 (87leeer-hue/jingting).

- SwiftUI + WKWebView
- Bundled page and assets served by `irodori-local://app/...`
- `WKURLSchemeHandler` returns HTTP 206 for `Range` requests so MP3 seeking works in iOS WebKit
- `AVAudioSession` category `.playback`, so audio plays with the silent switch on
- `WKWebsiteDataStore.default()` keeps `localStorage` for the stable origin `irodori-local://app`
- Pronunciation uses the official human MP3 recordings only. The shell disables browser `speechSynthesis`, and the app does not use `AVSpeechSynthesizer`.

## Build

GitHub Actions workflow `.github/workflows/build-ios.yml` on `macos-latest`:

1. `brew install xcodegen`
2. `xcodegen generate`
3. unsigned `xcodebuild` for iphoneos Release
4. zip `Payload/Irodori.app` into `Irodori.ipa`
5. upload artifact `Irodori.ipa`

Install with Sideloadly, same as 精听.

## Bundle the page

After `/workspace/irodori-web/irodori.html` is v1.1:

```bash
python3 /workspace/irodori-ios/bundle_v11.py
```

This rewrites official illustration and wordlist audio URLs to `illust/...` and `audio/...`.
