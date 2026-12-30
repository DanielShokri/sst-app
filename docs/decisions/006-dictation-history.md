# ADR-006 :: Dictation history

Last updated: `2026.12.30`

> Daber keeps the last 200 dictations in one owner-only file on this Mac, so a text that landed in the wrong place can be copied again. It is on by default and can be turned off and cleared.

## 1. Decision

- **One file, `history.json`, in `~/Library/Application Support/daber/`**, mode 0600, newest first. Date and text, nothing else. The 201st dictation drops the oldest.
- **On by default**, with **Keep history** in Settings. Turning it off stops adding; **Clear All** in the history window deletes the file.
- **Only text that was delivered.** A dictation into a password field is discarded before it reaches the history.
- **Logs and stats still never carry text** (ADR-004).

## 2. Rationale

ADR-004 asked for an explicit opt-in. A history is wanted after something went wrong, when it is too late to turn it on, so it is on, says where it lives, and is easy to turn off. Everything stays on the Mac.

## 3. When to Revisit

- If the history should sync, or be searched across more than a few hundred entries.
