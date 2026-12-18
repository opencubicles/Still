<div align="center">

# Still

### A browser, not a business model.

**Just browse. Nothing else.**

A tiny, privacy-first web browser for macOS, built with AI.<br>
One Objective-C file. The system's own WebKit engine. **0 dependencies. 0 telemetry. 0 accounts.**

`288 KB` · universal (Apple Silicon + Intel) · macOS 12+ · public domain

### [⬇ Download Still for macOS](https://github.com/opencubicles/Still/releases/latest/download/Still.dmg)

</div>

---

## Why Still?

Still is built on a simple idea: **a browser should browse.**

No accounts. No ads. No telemetry. No unnecessary background processes. Just a
lightweight window to the internet that keeps little of what you do.

| | Still |
|---|---|
| Accounts / sign-in | None |
| Telemetry, analytics, crash uploads | None |
| Ads, sync, remote config, auto-updater | None |
| Browser engine | The macOS system WebKit (no bundled Chromium, no Electron) |
| Third-party dependencies | 0 |
| History, cookies, sessions | In memory only, separate for each window, gone when you close it |
| App size | ~288 KB |

## Install

1. **[Download Still.dmg](https://github.com/opencubicles/Still/releases/latest/download/Still.dmg)** (78 KB)
2. Open it and drag **Still** onto **Applications**
3. Open Still from Applications

**The first time you open it**, macOS says it can't verify the developer. Still is
free and has no paid Apple developer certificate, so macOS can't check it.

- Go to **System Settings → Privacy & Security**, scroll down, click **Open Anyway** and confirm. You only do this once.
- Or run this in Terminal: `xattr -dr com.apple.quarantine /Applications/Still.app`

Don't want to trust a download? Build it yourself from source in about 10 seconds (see below).

## Benchmarks

Measured on an Apple M2 Pro with 16 GB of RAM, macOS 15.5, over 5 cold launches to a blank window.

| Metric | Still |
|---|---|
| App size on disk | **288 KB** |
| Download (DMG) | **78 KB** |
| Cold launch to window | **~0.35 s** (332–436 ms) |
| Idle memory (app + 3 WebKit helpers) | **~155 MB** (128–159 MB) |
| Idle CPU | **0.0%** |
| Network connections at idle (15 s) | **0** |
| Background processes when quit | **0** |

How app size compares with other browsers installed on the same Mac:

| Browser | App size |
|---|---|
| **Still** | **288 KB** |
| Firefox | 530 MB |
| Google Chrome | 1.5 GB |

<sub>Still is ~1,800× smaller than Firefox and ~5,400× smaller than Chrome. It's this small because it uses the WebKit engine that comes with macOS instead of bundling its own; Safari does the same. Memory was measured with `ps` RSS, and the launch time includes the polling overhead of the measuring script. To check these numbers on your own machine, see [TESTING.md](TESTING.md).</sub>

## Built with AI

Still was designed and written with an AI coding assistant, start to finish. The
whole browser is one readable source file ([`main.m`](main.m)), a hand-reviewed
tracker list ([`trackers.txt`](trackers.txt)) and a build script. It's small enough
to read in an afternoon, so you can check what it does yourself.

## Quick start

```sh
git clone https://github.com/opencubicles/Still.git
cd Still
bash build.sh
open build/Still.app
```

That's it. No package manager, no downloads. If Apple's Command Line Tools are
missing, run `xcode-select --install` first, then rerun `bash build.sh`.

To keep it, drag `build/Still.app` into **Applications**.

> The build signs the app ad hoc (no Apple Developer ID, no notarization). Build it
> on your own Mac instead of passing the compiled app around.

### What the build does

1. Compiles a universal (arm64 + x86_64) binary against the system WebKit
2. Signs it locally with App Sandbox entitlements and checks the signature
3. Runs a built-in self-test of URL handling, with both content-blocking rule
   lists compiled by WebKit's real rule compiler. **It never contacts a website.**

## Controls

| Shortcut | Action |
|---|---|
| ⌘L | Focus the address bar |
| ⌘R | Reload / stop |
| ⌘[ / ⌘] | Back / forward |
| ⌘N | New, independent private window |
| ⌘W | Close window |
| ⌘⇧K | Toggle **Lockdown** mode |
| ⌘⇧D | Clear this window's session |

- Type a URL, or type a search and press Enter (searches go to DuckDuckGo only when you press Enter).
- `localhost:3000` and other loopback HTTP addresses are allowed for local development.
- To download a file you pick a new filename in the macOS save dialog. Still never opens downloaded files on its own.

## Privacy model

**Nothing phones home.** The app makes no outbound requests of its own. It starts on `about:blank`.

- **Separate sessions in memory.** Each window gets its own non-persistent WebKit data store. Still keeps no history database and restores nothing after you quit.
- **Tracker blocking.** 109 common tracker domains plus endpoint rules block matching third-party requests. Both rule lists must compile before any website opens.
- **Clean links.** Still removes campaign tags (`utm_*`, `fbclid`, `gclid`, …) from top-level URLs and leaves known signed URLs intact.
- **Cookie isolation.** WebKit's Intelligent Tracking Prevention is on. On top of that, a content rule removes cookies from cross-site resource requests.
- **HTTPS only.** External HTTP is upgraded to HTTPS. There's no way to bypass a certificate error, and `file://` and `javascript:` are rejected.
- **Lockdown mode** (⌘⇧K) also blocks *all* cross-site resource requests. It's stronger, but it can break CDNs, sign-in widgets, payments and embedded video.
- **Locked down.** Script-created popups are suppressed, camera and microphone access are denied, and the App Sandbox limits file access.

### What "zero tracking" does and doesn't mean

Still doesn't collect or send telemetry. **That doesn't make you anonymous.**
Websites, search engines, your ISP, DNS resolvers and Apple system services can
still see things like your IP address, account logins, first-party analytics and
browser fingerprints. Trackers that aren't on the bundled list aren't blocked.
Still doesn't promise forensic erasure either: macOS, WebKit caches, swap and
system logs are outside its control.

Keep macOS up to date, because WebKit security fixes come from Apple.

## Updating the tracker list

The block list never updates itself; that's deliberate. To change it:

```sh
$EDITOR trackers.txt
python3 generate_rules.py   # regenerates Resources/*.json
python3 test_rules.py       # checks rule structure and fixtures
bash build.sh
```

## Testing

`bash build.sh` runs the native self-test on every build. For a full manual
check (memory, session isolation, link cleaning, blocking, downloads) see
[TESTING.md](TESTING.md).

## Not included (on purpose, for now)

Tabs, bookmarks, history UI, extensions, password manager, setting Still as the
default browser. Still adds features slowly, and only ones that keep it small.

## Project layout

```
main.m               the entire browser (AppKit + WebKit)
build.sh             build, sign, self-test
trackers.txt         human-readable tracker domain list
generate_rules.py    trackers.txt → WebKit content rules
test_rules.py        rule list tests
Resources/           generated privacy + lockdown rule lists
Info.plist           app metadata
Still.entitlements   App Sandbox entitlements
```

## License

**None needed. Use it any way you want.**

Still is released into the public domain under the [Unlicense](UNLICENSE). You can copy
it, fork it, sell it, rebrand it or ship it inside your own product. No attribution
is required and you don't need to ask.

## References

- Apple: [WKWebsiteDataStore](https://developer.apple.com/documentation/webkit/wkwebsitedatastore)
- Apple: [Creating a content blocker](https://developer.apple.com/documentation/safariservices/creating-a-content-blocker)
- WebKit: [Tracking prevention](https://webkit.org/tracking-prevention/)

---

<div align="center">

**Still**: all the web, none of the noise.

</div>
