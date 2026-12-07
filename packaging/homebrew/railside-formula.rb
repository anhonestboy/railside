# Formula for the tap repo `anhonestboy/homebrew-tap`, file `Formula/railside.rb`.
#
# Why a formula and not (only) a cask: Homebrew disables casks that fail Gatekeeper,
# but formulae are exempt, whether built from source or poured from bottles.
# With bottles built by the tap's CI (`brew tap-new` scaffolds that workflow),
# users get a prebuilt app with no Xcode, no Developer ID and no quarantine prompt:
#
#   brew install anhonestboy/tap/railside
#   brew services start railside      # launch now and at every login
#
class Railside < Formula
  desc "Side notch for macOS: dev servers, ports, processes, temperatures and health"
  homepage "https://github.com/anhonestboy/railside"
  url "https://github.com/anhonestboy/railside/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "REPLACE_WITH_TARBALL_SHA256"
  license "MIT"
  head "https://github.com/anhonestboy/railside.git", branch: "main"

  livecheck do
    url :stable
    strategy :github_latest
  end

  # Only needed when building from source; bottle users don't need Xcode.
  # (The Command Line Tools for macOS 27 lack the SwiftUI macro plugin, so full Xcode is required.)
  depends_on xcode: ["16.0", :build]
  depends_on macos: :sonoma

  def install
    ENV["VERSION"] = version.to_s
    ENV["BUILD"] = "1"
    ENV["NO_ZIP"] = "1"
    ENV["SWIFTPM_FLAGS"] = "--disable-sandbox"
    # Homebrew installs update with `brew upgrade`: build without the Sparkle updater.
    ENV["RAILSIDE_NO_SPARKLE"] = "1"
    system "scripts/build-app.sh"

    prefix.install "dist/Railside.app"
    bin.install_symlink prefix/"Railside.app/Contents/Helpers/railside"
  end

  service do
    run [opt_prefix/"Railside.app/Contents/MacOS/Railside"]
    keep_alive false
    process_type :interactive
  end

  def caveats
    <<~EOS
      Start Railside now and at every login:
        brew services start railside

      Or open it once:
        open #{opt_prefix}/Railside.app

      To find it in Spotlight/Launchpad, link it into ~/Applications:
        ln -sf #{opt_prefix}/Railside.app ~/Applications/Railside.app

      Toggle the panel with ⌥⌘N. CLI: `railside ls`, `railside ports`, `railside health`.
    EOS
  end

  test do
    assert_match "Health:", shell_output("#{bin}/railside health")
    assert_match "PORT", shell_output("#{bin}/railside ports")
  end
end
