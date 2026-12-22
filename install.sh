#!/bin/sh
# petal installer. Usage:
#   curl -fsSL https://raw.githubusercontent.com/binaryofbaaj/petal/main/install.sh | sh
# Options (environment): PREFIX=~/.local (install location), PETAL_FROM_SOURCE=1 (build instead of download).
set -eu

REPO="${PETAL_REPO:-binaryofbaaj/petal}"
PREFIX="${PREFIX:-$HOME/.local}"

say() { printf '\033[38;5;218mpetal\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31mpetal\033[0m %s\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "This installer is for macOS. On Windows, see install.ps1 in the README."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 13 ] || fail "petal needs macOS 13 Ventura or later (this Mac runs $(sw_vers -productVersion))."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ "${PETAL_FROM_SOURCE:-0}" != "1" ] &&
   curl -fsSL "https://github.com/$REPO/releases/latest/download/petal-macos.tar.gz" -o "$tmp/petal.tar.gz" 2>/dev/null; then
    tar -xzf "$tmp/petal.tar.gz" -C "$tmp"
    say "Downloaded the latest release."
else
    if ! xcrun --find swiftc >/dev/null 2>&1; then
        xcode-select --install 2>/dev/null || true
        fail "Building needs Apple's Command Line Tools. Finish their install, then run this again."
    fi
    say "Building from source..."
    curl -fsSL "https://github.com/$REPO/archive/refs/heads/main.tar.gz" | tar -xz -C "$tmp"
    src=$(find "$tmp" -maxdepth 1 -type d -name 'petal*' | head -n 1)
    (cd "$src" && make -s .build/petal) || fail "Build failed."
    mkdir -p "$tmp/petal/bin" && cp "$src/.build/petal" "$tmp/petal/bin/"
fi

[ -x "$tmp/petal/bin/petal" ] || fail "The download didn't contain petal."
mkdir -p "$PREFIX/bin"
cp "$tmp/petal/bin/petal" "$PREFIX/bin/petal"
xattr -d com.apple.quarantine "$PREFIX/bin/petal" 2>/dev/null || true
"$PREFIX/bin/petal" --help >/dev/null || fail "Installed, but petal didn't start. Try PETAL_FROM_SOURCE=1."

case ":$PATH:" in
    *":$PREFIX/bin:"*) ;;
    *)
        rc="$HOME/.zshrc"
        [ "${SHELL##*/}" = "bash" ] && rc="$HOME/.bash_profile"
        line="export PATH=\"$PREFIX/bin:\$PATH\""
        if ! grep -qsF "$line" "$rc"; then
            printf '\n# Added by the petal installer\n%s\n' "$line" >> "$rc"
            say "Added $PREFIX/bin to your PATH in $rc. Open a new terminal tab to use it."
        fi
        ;;
esac

say "Installed. Run:  petal"
say "Leave it open in a corner while you work; it grows a branch about every half hour."
say "Uninstall:  rm \"$PREFIX/bin/petal\" && rm -rf ~/.local/state/petal"
