#!/usr/bin/env bash
# Local pre-PR checks mirroring .github/workflows/quality.yml
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

mapfile -t sh_files < <(find . -type f -name '*.sh' \
  ! -path './.git/*' ! -path './iso/out/*' ! -path './iso/cache/*' \
  ! -path './iso/work/*' ! -path './node_modules/*' | sort)

echo "==> shellcheck"
command -v shellcheck >/dev/null || {
  echo "install shellcheck (e.g. pacman -S shellcheck / apt install shellcheck)" >&2
  exit 1
}
shellcheck -x -- "${sh_files[@]}"

echo "==> shfmt -d"
command -v shfmt >/dev/null || {
  echo "install shfmt (e.g. pacman -S shfmt / go install mvdan.cc/sh/v3/cmd/shfmt@latest)" >&2
  exit 1
}
shfmt -i 2 -ci -bn -d -- "${sh_files[@]}"

echo "==> ruff"
command -v ruff >/dev/null || {
  echo "install ruff (e.g. pipx install ruff / pacman -S ruff)" >&2
  exit 1
}
ruff check python iso/patch-boot.py
ruff format --check python iso/patch-boot.py

echo "==> prettier"
if [[ ! -d node_modules/prettier ]]; then
  npm ci
fi
npm run format:check

echo "quality ok"
