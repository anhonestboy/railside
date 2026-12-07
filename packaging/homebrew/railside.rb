# Template for the tap repo `<github-user>/homebrew-tap`, file `Casks/railside.rb`.
# The release workflow prints the sha256; bump `version` + `sha256` on every release
# (or automate it with `brew bump-cask-pr` / a workflow in the tap repo).
cask "railside" do
  version "0.1.0"
  sha256 "REPLACE_WITH_SHA256_FROM_RELEASE"

  url "https://github.com/anhonestboy/railside/releases/download/v#{version}/Railside-#{version}.zip"
  name "Railside"
  desc "Side notch that shows dev servers, ports, processes, temperatures and system health"
  homepage "https://github.com/anhonestboy/railside"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"

  app "Railside.app"
  binary "#{appdir}/Railside.app/Contents/Helpers/railside"

  uninstall quit: "dev.railside.Railside"

  zap trash: [
    "~/Library/Preferences/dev.railside.Railside.plist",
  ]
end
