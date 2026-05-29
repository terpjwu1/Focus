# ADHD Focus

A lightweight macOS menu bar focus app inspired by Focus.app's practical shape:

- native Swift/AppKit app
- hard domain blocking through a marked section in `/etc/hosts`
- smart path blocking through AppleScript browser control
- plain JSON config in `~/Library/Application Support/ADHD Focus/config.json`

## Build

```sh
./Scripts/build-app.sh
```

The app bundle is written to:

```text
ADHDFocus/dist/ADHD Focus.app
```

## Test

The local Command Line Tools install does not expose XCTest, so the core tests run through a tiny Swift executable harness:

```sh
swift run ADHDFocusCoreTests
```

## Run

Open the app bundle, then use the `Focus` menu bar item.

A built copy can also be placed on the Desktop:

```sh
ditto "dist/ADHD Focus.app" "$HOME/Desktop/ADHD Focus.app"
```

Starting focus prompts for an administrator password because the app edits `/etc/hosts`.
Only the block between these markers is managed:

```text
# >>> ADHD Focus block
# <<< ADHD Focus block
```

## Configure

Choose `Open Config` from the menu bar app. The default config looks like:

```json
{
  "blockedAppBundleIDs" : [],
  "browserPollIntervalSeconds" : 1,
  "hardBlockedDomains" : [
    "facebook.com",
    "instagram.com",
    "reddit.com",
    "tiktok.com",
    "twitter.com",
    "x.com",
    "youtube.com"
  ],
  "smartBlockedURLs" : [
    "youtube.com/shorts/*",
    "reddit.com/r/all/*",
    "reddit.com/r/popular/*"
  ]
}
```

`hardBlockedDomains` are system-level domain blocks. `smartBlockedURLs` are full URL/path rules for supported browsers.

Supported smart-block browsers in v1:

- Safari
- Safari Technology Preview
- Chrome
- Chrome Beta/Canary
- Brave
- Arc
- Opera

Firefox is covered by hard domain blocks, but not smart path rules yet.

## V1 limitations

- The app is unsigned, so macOS may ask you to approve opening it.
- Hard blocks are domain-level only because `/etc/hosts` cannot see URL paths.
- Smart URL rules depend on macOS Automation access for each browser.
- This version uses an administrator prompt per start/stop instead of a permanently installed privileged helper.
