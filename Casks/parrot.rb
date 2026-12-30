# This repository is its own Homebrew tap:
#   brew tap danielshokri/parrot https://github.com/DanielShokri/sst-app
#   brew install --cask danielshokri/parrot/parrot
cask "parrot" do
  # Always the latest release. The app updates itself after that.
  version :latest
  sha256 :no_check

  url "https://github.com/DanielShokri/sst-app/releases/latest/download/Parrot.zip"
  name "Parrot"
  desc "Dictation in Hebrew and English, on your Mac"
  homepage "https://github.com/DanielShokri/sst-app"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Parrot.app"

  # Homebrew marks what it downloads, and macOS blocks marked apps that Apple
  # hasn't notarized (docs/decisions/005-signed-app-identity.md).
  preflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "."], chdir: "Parrot.app"
  end

  uninstall quit: "io.github.danielshokri.sst-app"

  zap trash: [
    "~/.config/parrot",
    "~/Library/Application Support/parrot",
    "~/Library/Caches/parrot",
    "~/Library/Logs/parrot",
    "~/Library/Preferences/io.github.danielshokri.sst-app.plist",
  ]

  caveats "Parrot isn't notarized by Apple. This cask lets it open without a warning."
end
