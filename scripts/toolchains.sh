#!/bin/zsh
# Language toolchains on top of the Brewfile (fnm, uv, rustup must be installed). Safe to re-run.
set -e
eval "$(/opt/homebrew/bin/brew shellenv)"
export PATH="/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH"

eval "$(fnm env)"; fnm install --lts && fnm default lts-latest        # Node LTS
uv python install --default                                          # Python, also the default python3
rustup default stable                                                # Rust stable
GCLOUD_PROJECT=''; [ -f ~/machine/machine.local ] && source ~/machine/machine.local
[ -n "$GCLOUD_PROJECT" ] && command -v gcloud >/dev/null && gcloud config set project $GCLOUD_PROJECT  # default GCP project
