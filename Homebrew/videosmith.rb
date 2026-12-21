# Homebrew cask for Videosmith. The copy people install is Casks/videosmith.rb in
# github.com/filipebatista/homebrew-tap. The release workflow copies this file there and
# fills in `version` and `sha256`, so the values here are only placeholders.
# Install: brew install --cask filipebatista/tap/videosmith
cask "videosmith" do
  version "0.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/filipebatista/videosmith/releases/download/v#{version}/Videosmith-#{version}.dmg"
  name "Videosmith"
  desc "Turns videos into compact MP4 files"
  homepage "https://github.com/filipebatista/videosmith"

  depends_on macos: :monterey

  app "Videosmith.app"
  binary "#{appdir}/Videosmith.app/Contents/Resources/videosmith"

  zap trash: [
    "~/Library/Preferences/com.filipebaptista.videosmith.plist",
    "~/Library/Saved Application State/com.filipebaptista.videosmith.savedState",
  ]

  caveats <<~EOS
    Videosmith isn't notarized by Apple, so macOS blocks the first launch.
    Open Videosmith once, then go to System Settings → Privacy & Security and click
    "Open Anyway" next to the Videosmith message. Do this before using the
    `videosmith` command.

    The app includes ffmpeg, which is under the GNU GPL version 3 or later.
  EOS
end
