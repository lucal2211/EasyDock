# Homebrew cask, updated by the release workflow.
#   brew tap lucal2211/easydock https://github.com/lucal2211/EasyDock
#   brew install --cask easydock
cask "easydock" do
  version "0.1"
  sha256 "aa61b64655a40cb7aa2d2173beaafc1ac82abe39d441e1f36066d03e4d972591"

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
