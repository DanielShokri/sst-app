# ADR-005 :: Signed app identity

Last updated: `2026.12.30`

> Daber ships as `Daber.app` with bundle ID `io.github.danielshokri.sst-app`, signed with one self-signed certificate, and updates itself through Sparkle. A stable code identity is what makes the Microphone and Accessibility grants survive updates.

## 1. Decision

- **Bundle ID `io.github.danielshokri.sst-app`.** Upstream's was `com.humanitas.parrot`; this is another app. The first release, 1.0.1, was still called Parrot; keeping the bundle ID through the rename kept its permissions and its updates.
- **A self-signed certificate, not a Developer ID.** It is free. The app isn't notarized, so macOS blocks the first launch of a copy downloaded in a browser until the user chooses Open Anyway. Updates installed by Sparkle are not blocked.
- **Installed with `install.sh` or Homebrew.** macOS checks apps that carry the quarantine mark. curl doesn't add it; `Casks/daber.rb` removes the one Homebrew adds. `install.sh` checks the certificate itself before installing.
- **Merging into `main` releases.** `release.yml` builds, signs and publishes version 1.0.N on this repository's releases, with the appcast the app reads.
- **Updates install themselves** once downloaded, when no dictation is running and the Mac has been idle for a minute.
- **`SMAppService` for launch at login.**
- **One binary, two roles.** The executable inside the bundle runs the dictation loop when launched with no subcommand and serves the CLI through a symlink.

## 2. Rationale

macOS keys its permission grants to the code identity. An ad-hoc signed app is a new identity with every build: after an update, Accessibility silently stops applying and dictation types nothing. With a certificate, the identity is the bundle ID and that certificate.

## 3. Design Implications

- Changing the bundle ID or the certificate resets every permission grant, and the certificate's hash is also in `install.sh`; changing the update key stops installed apps from updating.
- The certificate and the update key are in `packaging/release-keys.enc`, encrypted with a random 240-bit passphrase kept in the `RELEASE_PASSPHRASE` repository secret. Whoever has the passphrase can publish updates that every installed Daber accepts. If it leaks, make new keys; installed apps then need one manual install.
- `scripts/test-update.sh` runs a whole update in CI, with throwaway keys.
- No hardened runtime: it loads only libraries signed by the app's own team, and a self-signed certificate has none.

## 4. When to Revisit

- People who won't use a terminal: a Developer ID (99 USD a year) and notarization remove the first-launch block for browser downloads too.
