# Paseban iOS

Native iPhone client • iOS 17+ • Swift 6 • 0.5.0

Attach photos or PDF files in the composer. Scanned PDFs require a vision model. If a provider omits capabilities you can set them in Manage models. A message accepts up to 12 images, 20 MB of converted image data and 200,000 extracted characters. The file reader limits individual files to 64 MB. The provider may impose smaller limits. Use Save to Photos for image results.

## Build on GitHub

Use a dedicated iOS repository with these files at its root. Include the hidden `.github` directory. A push to `main` starts **Paseban iOS** under Actions. Pull requests and manual runs also build. Only successful builds on `main` can publish. No signing certificate or provider secret is needed.

1. The macOS job selects the latest stable installed Xcode, runs the packaging tests, and archives the shared Paseban scheme with signing disabled.
2. The packaging script checks the arm64 executable, bundle metadata, absence of signing material, and ZIP layout. The archive must contain `Payload/Paseban.app`.
3. A separate release job publishes the verified IPA under the version taken from the app. Open the job summary for the direct download or go to **Releases → v0.5.0 → Paseban-0.5.0.ipa**. A private repository requires GitHub access to download.
4. For a different release commit, update both target configurations’ `MARKETING_VERSION` and increment `CURRENT_PROJECT_VERSION`. The workflow will not replace a tag from a different revision.

GitHub Actions must be enabled and the release job must be allowed to write repository contents. The workflow uses GitHub’s temporary token. The Xcode selection action runs only in CI.

## Local checks

Run `python3 -m unittest discover -s ci -v` to exercise the package validator with test data. These tests do not compile the app.

For a local archive with Xcode on a Mac, run the following from the repository root.

```sh
out="$(mktemp -d)"
xcodebuild archive -project Paseban.xcodeproj -scheme Paseban \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$out/Paseban.xcarchive" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
bash ci/package.sh "$out/Paseban.xcarchive" "$out/package"
```

The project uses Swift 6 and bundle identifier `id.paseban.ios`.

## Markdown rendering

Swift Package Manager resolves MarkdownUI 2.4.1 for GitHub Flavored Markdown tables, nested blocks, task lists and copyable code. SwiftUI Text alone only handles inline Markdown. Remote Markdown images are disabled to prevent unsolicited network requests.
