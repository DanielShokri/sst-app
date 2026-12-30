# ADR-003 :: Push-to-talk on any key, without seeing what is typed

Last updated: `2026.12.30`

> Parrot has one interaction: hold a hotkey, speak, release. The hotkey is one modifier, several modifiers together, or a key with or without modifiers. The event tap listens to modifier changes only, and macOS itself reports the other hotkeys, so Parrot never sees what the user types.

## 1. Decision

- **Push-to-talk only.** Recording starts on key-down and ends on key-up. There is no toggle mode and no double-tap latch.
- **Modifiers are watched with an event tap.** One modifier (fn by default, or the left or right Option, Command, Control or Shift key, matched by keycode so left and right are distinct), or several together on either side.
- **Any other hotkey is registered with macOS** through Carbon's `RegisterEventHotKey` (`ShortcutRegistration`). macOS matches it, reports its press and release, and keeps it from the focused app. A key that types something needs ⌃, ⌥ or ⌘ with it, or the user could no longer type it.
- **The event tap is `flagsChanged`-only and listen-only.** It never subscribes to key-down or key-up events and never swallows events.
- **Shortcuts on the hotkey do not produce text.** A capture shorter than 0.3 s is discarded without transcribing, and a recording on modifiers is cancelled if another modifier changes while they are held.
- **Recording a hotkey reads keys in Parrot's own window only**, through a local event monitor that exists while the user records. The current hotkey is off meanwhile.

## 2. Rationale

A tap that sees key-down events sees every keystroke, including passwords; that is keylogger surface Parrot does not need. A modifier-only tap cannot see the C in ⌘C, which is why side-specific shortcuts are handled with the short-capture and chord rules rather than by inspecting keys.

Until 2026.12 only single modifiers were allowed, because a listen-only tap cannot stop other keys from also reaching the focused app. `RegisterEventHotKey` can, and needs no tap. It is old API without a replacement, and is what menu-bar apps use for global shortcuts. It takes no fn, so fn combines with other modifiers only.

Toggle and latch modes were proposed in several PRs. They were rejected to keep one interaction that is predictable, starts instantly, and cannot be left recording by accident; they also need a length cap and recovery for a missed release, which push-to-talk avoids.

Fn stays the default because it is otherwise unused on Apple keyboards, but it never reaches macOS on many third-party keyboards and the macOS 27 beta stops delivering it to taps, so a configurable key is required.

## 3. Design Implications

- Rule: the event tap mask is `flagsChanged` only, including in debug modes.
- Gesture logic (short-capture discard, chord cancel) and hotkey recording (`HotkeyCapture`) are small pure types with tests, separate from audio and UI.
- Focus-drift detection happens at delivery time through Accessibility, never by widening the tap.

## 4. When to Revisit

- If users need hands-free dictation (for long-form writing or accessibility), a toggle mode with a length cap would reopen this.
