#!/bin/sh
# Prints the Homebrew formula for a release.
#
#   tool/homebrew_formula.sh <version> <base url> <arm64 archive> <amd64 archive>
#
# Both archives have to be on disk, for their checksums.
set -eu

version=$1
url=$2
arm=$3
intel=$4

sha() { shasum -a 256 "$1" | cut -d ' ' -f 1; }

cat <<RUBY
class Pomelo < Formula
  desc "Git-aware Pomodoro focus timer for the terminal"
  homepage "https://github.com/eskimetalci/pomelo-cli"
  version "$version"
  license "MIT"

  depends_on :macos

  on_arm do
    url "$url/$(basename "$arm")"
    sha256 "$(sha "$arm")"
  end

  on_intel do
    url "$url/$(basename "$intel")"
    sha256 "$(sha "$intel")"
  end

  def install
    # pomelo looks for its libraries in ../lib from where it really is.
    libexec.install "bin", "lib"
    bin.install_symlink libexec/"bin/pomelo"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/pomelo version")
    # Opens the database, so SQLite has to load.
    assert_match "Focus time", shell_output("#{bin}/pomelo stats")
  end
end
RUBY
