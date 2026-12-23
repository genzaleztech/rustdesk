#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VCPKG_ROOT="${VCPKG_ROOT:-$HOME/vcpkg}"
VCPKG_COMMIT_ID="9e593bb18ea69cc5095e012465dcd675a822ed0d"
FLUTTER_VERSION="3.24.5"
FLUTTER_SHA256="a7c82f551a9eae018e078f6bb186171e5a77920d35a3d75a61d9a593d0a9e4ae"
FLUTTER_DIR="$HOME/flutter-${FLUTTER_VERSION}"

# Ensure ~/.bashrc runs in non-interactive shells (sourced via BASH_ENV).
touch "$HOME/.bashrc"
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true

APT_PACKAGES=(
  clang
  cmake
  curl
  gcc
  git
  g++
  libasound2-dev
  libclang-dev
  libgstreamer1.0-dev
  libgstreamer-plugins-base1.0-dev
  libgtk-3-dev
  libpulse-dev
  libssl-dev
  libunwind-dev
  libva-dev
  libvdpau-dev
  libxcb-randr0-dev
  libxcb-shape0-dev
  libxcb-xfixes0-dev
  libxdo-dev
  libxfixes-dev
  nasm
  ninja-build
  pkg-config
  unzip
  wget
  yasm
  zip
)

missing_pkgs=()
for pkg in "${APT_PACKAGES[@]}"; do
  if ! dpkg-query -W -f='${Status}\n' "$pkg" 2>/dev/null | grep -qx "install ok installed"; then
    missing_pkgs+=("$pkg")
  fi
done

if [ "${#missing_pkgs[@]}" -gt 0 ]; then
  sudo DEBIAN_FRONTEND=noninteractive apt-get update -y
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing_pkgs[@]}"
fi

git -C "$REPO_ROOT" submodule update --init --recursive

if [ ! -d "$VCPKG_ROOT/.git" ]; then
  mkdir -p "$(dirname "$VCPKG_ROOT")"
  git clone https://github.com/microsoft/vcpkg.git "$VCPKG_ROOT"
fi
if ! git -C "$VCPKG_ROOT" cat-file -e "${VCPKG_COMMIT_ID}^{commit}" 2>/dev/null; then
  git -C "$VCPKG_ROOT" fetch origin
fi
if [ "$(git -C "$VCPKG_ROOT" rev-parse HEAD)" != "$VCPKG_COMMIT_ID" ]; then
  git -C "$VCPKG_ROOT" checkout "$VCPKG_COMMIT_ID"
fi
if [ ! -x "$VCPKG_ROOT/vcpkg" ]; then
  "$VCPKG_ROOT/bootstrap-vcpkg.sh" -disableMetrics
fi

export VCPKG_ROOT
grep -qxF 'export VCPKG_ROOT="$HOME/vcpkg"' "$HOME/.bashrc" || echo 'export VCPKG_ROOT="$HOME/vcpkg"' >> "$HOME/.bashrc"

(
  cd "$REPO_ROOT"
  "$VCPKG_ROOT/vcpkg" install --x-install-root="$VCPKG_ROOT/installed"
)

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  mkdir -p "$HOME/.cache/env-setup"
  TARBALL="$HOME/.cache/env-setup/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  curl -fsSL -o "$TARBALL" "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  echo "${FLUTTER_SHA256}  ${TARBALL}" | sha256sum -c -
  rm -rf "$HOME/.cache/env-setup/flutter"
  tar -xf "$TARBALL" -C "$HOME/.cache/env-setup"
  mv "$HOME/.cache/env-setup/flutter" "$FLUTTER_DIR"
  rm -f "$TARBALL"
fi

git config --global --get-all safe.directory 2>/dev/null | grep -qxF "$FLUTTER_DIR" \
  || git config --global --add safe.directory "$FLUTTER_DIR"

PATCH_FILE="$REPO_ROOT/.github/patches/flutter_3.24.4_dropdown_menu_enableFilter.diff"
if [ -f "$PATCH_FILE" ] && git -C "$FLUTTER_DIR" apply --check "$PATCH_FILE" 2>/dev/null; then
  git -C "$FLUTTER_DIR" apply "$PATCH_FILE"
fi

export PATH="$FLUTTER_DIR/bin:$PATH"
grep -qxF "export PATH=\"\$HOME/flutter-${FLUTTER_VERSION}/bin:\$PATH\"" "$HOME/.bashrc" \
  || echo "export PATH=\"\$HOME/flutter-${FLUTTER_VERSION}/bin:\$PATH\"" >> "$HOME/.bashrc"

(
  cd "$REPO_ROOT/flutter"
  "$FLUTTER_DIR/bin/flutter" pub get --enforce-lockfile
)

(
  cd "$REPO_ROOT"
  cargo fetch --locked
)
