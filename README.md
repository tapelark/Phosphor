# Phosphor

![App Store: pending review](https://img.shields.io/badge/App%20Store-pending%20review-orange?logo=apple) ![iOS 26+](https://img.shields.io/badge/iOS-26%2B-black) [![Licence: noncommercial, with credit](https://img.shields.io/badge/licence-noncommercial%2C%20with%20credit-D6336C)](LICENSE)

**Privacy-preserving, system-wide URL filtering for iOS 26 — powered by Apple's `NEURLFilterManager` API.**

Phosphor blocks ads, trackers, malware, and adult content across Safari, in-app browsers, and URLSession-based apps. It uses Apple's Private Information Retrieval (PIR) with homomorphic encryption so **the app never sees the URLs you visit**.

<p align="center">
  <img src="screenshots/readme/01-home.png" width="200" alt="Light on. Ads off. Home says Protection is on, and a firefly sits at the top of a thick stem, so the two make a letter p.">
  <img src="screenshots/readme/02-check.png" width="200" alt="Page not loading? Check it. Check a site says that a made-up address is blocked, by which list, and how to allow it.">
  <img src="screenshots/readme/03-lists.png" width="200" alt="No VPN. No account. Four switches. What to block, with a switch each for ads, trackers, dangerous sites and adult sites.">
  <img src="screenshots/readme/04-paused.png" width="200" alt="Want a break? It naps. Home says Protection is paused, with 17 minutes left. The firefly sleeps at the bottom of the stem.">
</p>
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/readme/05-ipad-dark.png">
    <img src="screenshots/readme/05-ipad.png" width="640" alt="Phosphor on iPad: Home on the left; checking a site, what to block and the allowed sites on the right.">
  </picture>
</p>

## Status

Phosphor is **not on the App Store yet**. Version 1.0 is in TestFlight, where filtering
works through Apple's Oblivious HTTP relay, and is being prepared for review.
Development builds talk to the server directly.

On the App Store it will be a subscription (7 days free, then $12.99 a year or $1.99 a
month) that pays for the PIR server. The code is here for anyone to read, and you can build it
yourself for noncommercial use. See [License](#license).

## How It Works

```
URL Request → On-Device Bloom Filter → (miss) → Allow immediately
                                     → (hit)  → Encrypted PIR query
                                                 via Apple OHTTP Relay
                                               → Block or Allow
```

1. **Bloom filter (on-device):** A compact bit array instantly checks if a URL *might* be blocked. Most URLs are cleared here with zero network traffic.
2. **PIR query (encrypted):** For Bloom filter matches, the system sends a homomorphically encrypted query to the PIR server. The server processes the query *without decrypting it*.
3. **OHTTP relay (anonymous):** Queries route through Apple's Oblivious HTTP relay. Your IP is hidden from the PIR server; query content is hidden from Apple. Neither party sees both.
4. **Result:** The encrypted response is decrypted on-device. The app never learns which URL was checked.

## Features

- **5 built-in filter lists** — Ads (Peter Lowe, StevenBlack hosts), Trackers (EasyPrivacy), Malware (URLhaus), Adult Content (StevenBlack) — 159K+ domains. The lists come with the app and change with app updates, because a domain is blocked only when the PIR server has it too
- **Four switches** — Ads, trackers, dangerous sites and adult sites, each on or off
- **Check a site** — Type an address to see if it is blocked and by which list, and allow it from there. iOS does not tell apps which URLs it blocked, so there are no per-block statistics
- **Always allowed** — Sites that load even if they are on a list
- **Pause** — 15 minutes, 1 hour, or the rest of today. Opening the app after that starts the filter again
- **Save your choices** — Switches and allowed sites, to and from a JSON file
- **iPad layout** — Home and everything you can change side by side, in light and dark
- **Zero telemetry** — No analytics SDKs, no crash reporters, nothing phones home
- **Accessibility** — Full VoiceOver support, Dynamic Type up to AX5, WCAG AA contrast

## Requirements

- **iOS 26.0+** (iPhone and iPad)
- **Xcode 27+** with the iOS 27 SDK (the app itself runs on iOS 26 and later)
- **Apple Developer account** (organization account required per Guideline 5.4 for NetworkExtension entitlements)

## Install

### Prerequisites

```bash
# Install XcodeGen (generates .xcodeproj from project.yml)
brew install xcodegen
```

### Build

```bash
git clone https://github.com/yourname/Phosphor.git
cd Phosphor

# Generate the Xcode project
xcodegen generate

# Open in Xcode
open Phosphor.xcodeproj
```

### Entitlements Setup

Before building on a device, you need:

1. **Network Extension entitlement** — Request `com.apple.developer.networking.networkextension` with the `url-filter-provider` value from your Apple Developer account
2. **App Groups** — Enable App Groups with identifier `group.com.example.phosphor` (update `PhosphorShared/Constants.swift` with your real identifier)
3. **Bundle identifiers** — Update `project.yml` with your real bundle ID prefix and team ID

> **Note:** NetworkExtension entitlements require an **organization** Apple Developer account, not an individual one. Simulator support for NetworkExtension is limited — test on a real device.

### Secrets

Secrets are kept out of the repository. Copy the example files and fill in your own values:

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
cp PIRServer/data/server-config.example.json PIRServer/data/server-config.json
```

`PIR_AUTH_TOKEN` in `Secrets.xcconfig` must match a token listed in your PIR server config. The token must be valid base64, for example 64 hex characters from `openssl rand -hex 32`; iOS silently ignores a token it cannot decode and the filter never starts. Re-run `xcodegen generate` after creating the file. Without it the app still builds, but it won't enable the filter.

### PIR Server

The `NEURLFilterManager` API requires a PIR server for full URL verification. See [`PIRServer/README.md`](PIRServer/README.md) for setup instructions using Apple's reference implementation.

For development, the Bloom filter prefilter still works locally without a PIR server — URLs that don't match the Bloom filter are allowed instantly. Only Bloom filter matches require the PIR server for confirmation.

### Run Tests

```bash
cd PhosphorShared
swift test
```

## Project Structure

```
Phosphor/
├── project.yml                     # XcodeGen project definition
├── Phosphor/                       # Main app target (SwiftUI)
│   ├── PhosphorApp.swift           # Entry point, scene and background tasks
│   ├── Model/                      # AppModel: the one observable model all screens share
│   ├── Shell/                      # Root view, navigation, one or two panes
│   ├── Screens/                    # Home, What to block, Check a site, setup, plans, Settings
│   ├── Design/                     # Firefly, big text, buttons, rows, spacing, motion
│   ├── Store/                      # StoreKit 2 plan, gate and reminders
│   ├── Debug/                      # Demo states for screenshots (debug builds only)
│   ├── Filter*.swift               # Pause, refresh, probe and parsing around NEURLFilterManager
│   └── Resources/                  # Assets, font, string catalog, bundled filter lists
├── PhosphorFilterExtension/        # Network Extension target
│   └── FilterControlProvider.swift # NEURLFilterControlProvider — Bloom filter serving
├── PhosphorShared/                 # Local Swift package (shared by app + extension)
│   ├── BloomFilter.swift           # FNV-1a + MurmurHash3 double hashing
│   ├── FilterListStore.swift       # JSON persistence to App Group container
│   ├── BundledListLoader.swift     # First-launch list import
│   └── ...                         # Models: FilterList, FilterRule, FilterCategory, BlockStats
├── PIRServer/                      # Server component documentation
└── Tools/                          # Download script for filter lists
```

## Comparison

| Feature | Phosphor | NextDNS | AdGuard Pro | Lockdown Privacy | 1.1.1.1 + WARP |
|---------|----------|---------|-------------|------------------|-----------------|
| System-wide filtering | Yes | Yes (DNS) | Yes (DNS/VPN) | Yes (VPN) | Partial (DNS) |
| No VPN required | **Yes** | No* | No | No | No |
| Privacy model | PIR + HE | Trust DNS | Trust VPN | On-device | Trust Cloudflare |
| App sees your URLs | **Never** | Yes (DNS) | Yes (VPN) | No | Yes (DNS) |
| Code you can read | **Yes** | No | Partial | Yes | No |
| Custom filter lists | Not yet | Yes | Yes | Limited | No |
| iOS 26 native API | **Yes** | No | No | No | No |
| Price | $12.99/yr, 7 days free (App Store); free to build yourself† | Freemium | Paid | Free | Freemium |

*NextDNS can use DNS-over-HTTPS without a VPN profile, but this doesn't cover all app traffic.

†Building it yourself needs your own PIR server (see below) and an Apple developer account that can use the URL filter entitlement.

## Architecture

See [ARCHITECTURE.md](ARCHITECTURE.md) for a detailed explanation of how `NEURLFilterManager`, PIR, Bloom filters, and OHTTP work together.

## Security

See [SECURITY.md](SECURITY.md) for the threat model and vulnerability disclosure policy.

## License

Phosphor's code is public, but it is not open source in the usual sense. The terms are in [LICENSE](LICENSE). In short:

- **Noncommercial use is free.** You may read, use, change and share the code for noncommercial purposes, under the [PolyForm Noncommercial License 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md).
- **Credit Phosphor with a link.** An app, website or anything else based on this code has to say so where people can see it: "Based on [Phosphor](https://phosphor.online)". The link goes to phosphor.online or to Phosphor's page in the App Store.
- **Commercial use needs permission.** That includes selling an app based on this code. Write to legal@phosphor.online first.
- **The name, logo, app icon and firefly are not included.** Use your own name and branding.

The filter lists, the fonts and [Plain CMS](https://github.com/plain-cms/plain), which builds the website, are the work of others and keep their own licences.
