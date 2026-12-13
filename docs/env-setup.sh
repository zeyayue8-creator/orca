#!/usr/bin/env bash
set -euo pipefail

REPO_SLUG="stablyai/orca"
REPO_DIR="/home/antigravity/stablyai/orca"
NODE_VERSION="24.22.3"
PNPM_VERSION="12.18.0"
BUN_VERSION="1.4.4"
PATH_LINE='export PATH="$HOME/.bun/bin:/opt/nvm/current/bin:$PATH"'

# Strip non-interactive early-return guard from ~/.bashrc so non-interactive shells load PATH exports.
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true
grep -qxF "$PATH_LINE" "$HOME/.bashrc" || printf '%s\n' "$PATH_LINE" >> "$HOME/.bashrc"
export PATH="$HOME/.bun/bin:/opt/nvm/current/bin:$PATH"

# 1. System packages required by Electron and native module builds (Ubuntu 24.04+)
required_pkgs=(build-essential python3 xvfb libgtk-3-0t64 libnss3 libgbm1 libasound2t64)
missing_pkgs=()
for pkg in "${required_pkgs[@]}"; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    missing_pkgs+=("$pkg")
  fi
done
if [ "${#missing_pkgs[@]}" -gt 0 ]; then
  sudo DEBIAN_FRONTEND=noninteractive apt-get update
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing_pkgs[@]}"
fi

# 2. Node.js 24.22.3 via /opt/nvm (nvm.sh is incompatible with set -u)
export NVM_DIR="/opt/nvm"
set +eu
# shellcheck source=/dev/null
. "$NVM_DIR/nvm.sh"
if [ ! -x "$NVM_DIR/versions/node/v${NODE_VERSION}/bin/node" ]; then
  nvm install "$NODE_VERSION"
fi
nvm alias default "$NODE_VERSION"
set -euo pipefail
[ -x "$NVM_DIR/versions/node/v${NODE_VERSION}/bin/node" ]
ln -sfn "$NVM_DIR/versions/node/v${NODE_VERSION}" "$NVM_DIR/current"

# 3. pnpm 12.18.0
if [ ! -x "/opt/nvm/current/bin/pnpm" ] || [ "$(/opt/nvm/current/bin/pnpm --version 2>/dev/null || true)" != "$PNPM_VERSION" ]; then
  /opt/nvm/current/bin/npm install -g "pnpm@${PNPM_VERSION}"
fi

# 4. Bun 1.4.4 in $HOME/.bun (overrides preinstalled /usr/local/bun/bin/bun via PATH)
if [ ! -x "$HOME/.bun/bin/bun" ] || [ "$("$HOME/.bun/bin/bun" --version 2>/dev/null || true)" != "$BUN_VERSION" ]; then
  curl -fsSL https://bun.sh/install | BUN_INSTALL="$HOME/.bun" bash -s "bun-v${BUN_VERSION}"
fi

# 5. Clone repository if not already attached/cloned by the platform
mkdir -p "$(dirname "$REPO_DIR")"
if [ ! -d "$REPO_DIR/.git" ]; then
  gh repo clone "$REPO_SLUG" "$REPO_DIR"
fi

# 6. Install root + mobile dependencies (retry root install once on transient node-gyp header fetch timeouts)
(
  cd "$REPO_DIR"
  if ! pnpm install --frozen-lockfile; then
    echo "Retrying pnpm install --frozen-lockfile..." >&2
    pnpm install --frozen-lockfile
  fi
  pnpm -C mobile install --frozen-lockfile
)
