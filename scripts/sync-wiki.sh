#!/usr/bin/env bash
# Publish wiki/*.md to the GitHub Wiki remote.
# Requires: Wiki enabled on the GitHub repo, and push credentials.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="${root}/wiki"
remote_url="${WIKI_REMOTE:-https://github.com/Dad-Ju/autodarts-desktop.wiki.git}"
tmp="$(mktemp -d)"
cleanup() { rm -rf "$tmp"; }
trap cleanup EXIT

if [[ ! -d "$src" ]]; then
  echo "missing ${src}" >&2
  exit 1
fi

echo "Cloning ${remote_url}"
if ! git clone --depth 1 "$remote_url" "${tmp}/wiki" 2>/dev/null; then
  echo "Clone failed. Enable the Wiki on GitHub (Settings → Features → Wikis)," >&2
  echo "open the Wiki once to create the empty repo, then re-run." >&2
  exit 1
fi

# Replace page content; keep .git
find "${tmp}/wiki" -maxdepth 1 -type f -name '*.md' -delete
cp -a "${src}/." "${tmp}/wiki/"

cd "${tmp}/wiki"
git add -A
if git diff --cached --quiet; then
  echo "Wiki already up to date."
  exit 0
fi

git -c user.name="${GIT_AUTHOR_NAME:-autodarts-wiki-sync}" \
    -c user.email="${GIT_AUTHOR_EMAIL:-wiki-sync@localhost}" \
    commit -m "Sync wiki from repo wiki/ tree"

git push origin HEAD
echo "Wiki synced."
