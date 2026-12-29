# Paseban iOS

Native iPhone client • iOS 17+ • Swift 6 • 1.0.0

An iPhone chat client for your own API keys. Stream answers, compare models, share Markdown and work with photos or PDFs. English, Indonesian and Javanese interfaces are included. See [Releases](https://github.com/gerb4803-jpg/paseban-ios/releases) for unsigned IPAs.

## First launch

1. Open the drawer and go to **Settings → Providers and models**. Pick a preset or add a custom provider. The base URL must include the API path. Use HTTPS for all keys. For a keyless local Ollama or LM Studio server, use a LAN address ending in `/api` or `/v1`, respectively.
2. Tap **Save and fetch models → Manage models**. Enable models and check the capability labels. Use **Capabilities** to supply missing metadata. Refreshing the list restores the provider's metadata. Model tests send a short real prompt.
3. Return to chat. Select a model, tap a suggestion or write a prompt, then tap the send button. Tap **+** for photos and PDFs. PDF text is extracted locally. Scans are rendered for vision models. Split large files before sending. Each message supports at most 12 images, 20 MB converted images and 200,000 extracted characters. Individual files are limited to 64 MB.
4. The overflow menu opens comparison, instructions and Markdown export. Settings includes model fallback, statistics, personas, notes, theme, language and the changelog. Missing usage is displayed as a dash. Use the system app-language control for operating-system dialogs.

## Data and privacy

The client has no Paseban account, server or web browser. API keys use device-only Keychain entries. Chat data and attachments are stored locally with SwiftData. Deleting a conversation leaves aggregate usage records. Requests include the applicable history, attachments, persona, system instructions and notes. An enabled fallback chain may send the same context to other configured providers and incur usage charges. Comparisons send the prompt and notes to each selected model. The app never asks for provider login credentials. Run provider tests only with services you trust.

## Device checks

Use Sideloadly to sign the unsigned asset. Check launch and relaunch, Keychain persistence, model streaming and stop, regeneration, table layout, code copying, a text PDF and a scan, Photos permission, comparisons, fallback, searchable history, Markdown sharing, dark mode and each language. Image generation and editing require a compatible endpoint and model.

## Build on GitHub

Use a dedicated iOS repository with these files at its root. Include the hidden `.github` directory. A push to `main` starts **Paseban iOS** under Actions. Pull requests and manual runs also build. Only successful builds on `main` can publish. No signing certificate or provider secret is needed.

1. The macOS job selects the latest stable installed Xcode, runs the packaging tests, and archives the shared Paseban scheme with signing disabled.
2. The packaging script checks the arm64 executable, bundle metadata, absence of signing material, and ZIP layout. The archive must contain `Payload/Paseban.app`.
3. A separate release job publishes the verified IPA under the version taken from the app. Open the job summary for the direct download or go to **Releases → v1.0.0 → Paseban-1.0.0.ipa**. A private repository requires GitHub access to download.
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
