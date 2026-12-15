#!/usr/bin/env bash
# Install the Rust -> Charon -> Aeneas -> Lean toolchain on this host.
# Idempotent: skips anything already present.
set -euo pipefail

LEAN_TOOLCHAIN="${LEAN_TOOLCHAIN:-leanprover/lean4:v4.36.0}"
AENEAS_TAG="${AENEAS_TAG:-nightly-2026.12.15-b89ab1e}"
AENEAS_HOME="${AENEAS_HOME:-$HOME/.local/share/aeneas-verif}"
RUST_TOOLCHAIN="${RUST_TOOLCHAIN:-nightly-2026-11-25}"
COMPONENTS=(rustc-dev llvm-tools rust-src miri)

case "$(uname -m)" in
  x86_64) ARCH=x86_64 ;;
  aarch64|arm64) ARCH=aarch64 ;;
  *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;;
esac

echo "== 1/4 elan + Lean ($LEAN_TOOLCHAIN)"
if [ ! -x "$HOME/.elan/bin/elan" ]; then
  curl -sSf https://elan.lean-lang.org/elan-init.sh | sh -s -- -y --default-toolchain none
fi
"$HOME/.elan/bin/elan" toolchain list | grep -q "${LEAN_TOOLCHAIN#*:}" \
  || "$HOME/.elan/bin/elan" default "$LEAN_TOOLCHAIN"
# zsh does not read ~/.profile, where elan-init writes the PATH line
if ! grep -qs '\.elan/bin' "$HOME/.zshrc" "$HOME/.zprofile" 2>/dev/null; then
  echo 'export PATH="$HOME/.elan/bin:$PATH"' >> "$HOME/.zprofile"
fi

echo "== 2/4 Aeneas bundle ($AENEAS_TAG) -> $AENEAS_HOME"
if [ ! -x "$AENEAS_HOME/aeneas" ]; then
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/aeneas.tar.gz" \
    "https://github.com/AeneasVerif/aeneas/releases/download/$AENEAS_TAG/aeneas-linux-$ARCH.tar.gz"
  mkdir -p "$AENEAS_HOME"
  tar xzf "$tmp/aeneas.tar.gz" -C "$AENEAS_HOME"
  rm -rf "$tmp"
fi
mkdir -p "$HOME/.local/bin"
ln -sf "$AENEAS_HOME/aeneas" "$HOME/.local/bin/aeneas"
ln -sf "$AENEAS_HOME/charon" "$HOME/.local/bin/charon"

echo "== 3/4 rustup toolchain ($RUST_TOOLCHAIN)"
if [ -x "$HOME/.cargo/bin/rustup" ]; then
  RUSTUP="$HOME/.cargo/bin/rustup"
elif command -v rustup >/dev/null 2>&1; then
  RUSTUP="$(command -v rustup)"
else
  curl -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --default-toolchain none
  RUSTUP="$HOME/.cargo/bin/rustup"
fi
"$RUSTUP" toolchain list | grep -q "^$RUST_TOOLCHAIN" \
  || "$RUSTUP" toolchain install "$RUST_TOOLCHAIN" --profile minimal
for c in "${COMPONENTS[@]}"; do
  "$RUSTUP" component list --installed --toolchain "$RUST_TOOLCHAIN" 2>/dev/null | grep -q "^$c" \
    || "$RUSTUP" component add --toolchain "$RUST_TOOLCHAIN" "$c"
done
if ! grep -qs '\.cargo/bin' "$HOME/.zshrc" "$HOME/.zprofile" 2>/dev/null; then
  echo 'export PATH="$HOME/.cargo/bin:$PATH"' >> "$HOME/.zprofile"
fi

echo "== 4/4 verify"
export PATH="$HOME/.elan/bin:$HOME/.cargo/bin:$HOME/.local/bin:$PATH"
lake --version
lean --version
aeneas -version
charon version
rustup toolchain list
echo "OK"
