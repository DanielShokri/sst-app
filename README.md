<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/icon-dark.png">
    <img src="docs/assets/icon.png" width="96" alt="parrot">
  </picture>
</p>

# parrot

Tap `fn`, speak, tap again. Your words appear at the cursor. On-device dictation for macOS, in Hebrew and English.

This is a copy of [humanitas-labs/parrot](https://github.com/humanitas-labs/parrot) (MIT) that runs [tinyasr](https://github.com/dkaraush/tinyasr), Telegram's small speech model.

## 1. Install

Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/DanielShokri/sst-app/main/install.sh | bash
```

Or use [Homebrew](https://brew.sh):

```sh
brew tap danielshokri/parrot https://github.com/DanielShokri/sst-app
brew install --cask danielshokri/parrot/parrot
```

If Parrot is already in Applications, add `--force` to the last line; Homebrew doesn't replace an app it didn't install.

Then allow the microphone and Accessibility. The first start downloads the speech model (77 MB).

Apple has not notarized the app. Both commands install it so that it opens without a warning. If you download [Parrot.zip](https://github.com/DanielShokri/sst-app/releases/latest/download/Parrot.zip) in a browser instead, macOS blocks the first launch: choose **Open Anyway** in System Settings → Privacy & Security.

Parrot updates itself. It checks every four hours, and installs a new version once your Mac has been idle for a minute; permissions stay. **Check for Updates…** in its menu checks now.

Requires macOS 14+ on Apple Silicon.

## 2. Usage

1. Click into any text field.
2. Tap `fn` and speak. A small pill at the bottom of the screen shows the mic is live. On a keyboard where `fn` does nothing (Logitech and most third-party keyboards), pick another under **Hotkey** in **Settings…**, or choose **Record Shortcut…** there and press any key or combination: ⌃⌥Space, F5, or ⌃ and ⌥ together. A key that types something needs ⌃, ⌥ or ⌘ with it. The change applies from the next press.
3. Tap `fn` again. The transcript is pasted at the cursor, usually within 200–300 ms, and your clipboard is restored.

Choose **Launch at login** in **Settings…** to start Parrot with your Mac. To hold the key while speaking instead, choose **Hold while speaking** under **Recording**. Pressing the hotkey as part of another shortcut, such as ⌥C, does not record. A tapped recording stops by itself after 10 minutes. If `fn` is mapped to input source or emoji, `parrot doctor` shows how to fix it.

Parrot hears whether each dictation is in Hebrew or English. To always use one, choose it under **Language** in Settings. Each dictation is transcribed in one language, so words of the other inside it come out less reliably.

**Cleanup** in Settings tidies each dictation before it is pasted. **Basic** removes "um", "אממ" and doubled small words, in both languages. **Full**, the default, then has Apple's on-device model fix grammar and false starts; it needs macOS 26 with Apple Intelligence on, and works for the languages Apple's model knows. Anywhere else, and whenever the model is slow or changes too much, you get Basic.

## 3. Dictionary

Add your names and technical terms to `~/.config/parrot/dictionary`, a plain-text table of each word and what the model writes instead, and Parrot spells them your way. **Open Dictionary File** in Settings opens it. Edits apply on the next dictation. See [docs/dictionary.md](docs/dictionary.md).

## 4. CLI

| Command | What it does |
|---|---|
| `parrot` | Run in the foreground (^C to quit) |
| `parrot setup` | One-time setup: permissions and model download |
| `parrot doctor` | Check permissions, and the `fn` key setting when the hotkey is `fn` |
| `parrot install --launch-at-login` | Start Parrot at login |
| `parrot install --cli` | Link `/usr/local/bin/parrot` to Parrot.app |
| `parrot install --uninstall` | Stop launching at login and remove logs |
| `parrot models list` | Show the speech model and whether it is downloaded |
| `parrot --hotkey control+option+space` | Use another hotkey for this run only; Settings… changes the saved one |
| `parrot --no-overlay` | Hide the recording pill |
| `parrot --inject-mode type-unicode` | Type instead of paste (leaves the clipboard alone) |

## 5. How it works

tinyasr runs on the CPU (a 77 MB download). Core Audio captures the mic, macOS reports the hotkey, and a synthesized ⌘V pastes the result. Nothing leaves your Mac, and logs never contain what you said. See [docs/architecture.md](docs/architecture.md).

## 6. Build from source

```sh
swift build -c release && swift test
scripts/dev-install.sh      # build, sign, install Parrot.app, link the CLI
```

## 7. License

[MIT](LICENSE). The tinyasr library in `Vendor/` and its models are under the [Apache License 2.0](Vendor/tinyasr-LICENSE).
