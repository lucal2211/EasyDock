# Homebrew cask, updated by the release workflow.
#   brew tap lucal2211/easydock https://github.com/lucal2211/EasyDock
#   brew install --cask easydock
cask "easydock" do
  version "0.1"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/lucal2211/EasyDock/releases/download/v#{version}/EasyDock-#{version}.dmg"
  name "EasyDock"
  desc "Dock with widgets, workspaces and themes"
  homepage "https://github.com/lucal2211/EasyDock"

  depends_on macos: ">= :tahoe"

  app "EasyDock.app"

  # The app isn't notarized (no paid developer account), so macOS would block the first launch.
  postflight do
    system_command "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "#{appdir}/EasyDock.app"]
  end

  uninstall quit: "de.luca.easydock"

  zap trash: [
    "~/Library/Application Support/EasyDock",
    "~/Library/Preferences/de.luca.easydock.plist",
  ]
end
