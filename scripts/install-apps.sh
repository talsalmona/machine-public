#!/bin/zsh
# Apps not available from Homebrew (GitHub releases, vendor installers). Needs `gh auth login` first.
# Read any install script fully before adding it here, and list the app in EXTRA_APPS in machine.local.
set -e
# Example: an app published as a GitHub release zip
# if [ ! -d "/Applications/Some App.app" ]; then
#   t=$(mktemp -d) && gh release download --repo owner/some-app --pattern some-app-macos-arm64.zip --dir "$t" \
#     && ditto -x -k "$t/some-app-macos-arm64.zip" /Applications && rm -rf "$t"
# fi
