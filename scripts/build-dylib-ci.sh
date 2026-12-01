#!/bin/bash
# Build WatchPair11.dylib on a macOS runner and fetch it into ci-dist/.
# Only sends the tweak sources to the private build repo ; never touches the public one.
set -euo pipefail

REPO=plokijuter/WatchPair11-build
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

gh repo view "$REPO" >/dev/null 2>&1 || gh repo create "$REPO" --private --description "CI build of WatchPair11.dylib" >/dev/null

mkdir -p "$WORK/.github/workflows"
cp "$ROOT/Tweak.xm" "$ROOT/WatchPair11.plist" "$ROOT/control" "$WORK/"
cp "$ROOT/ci/Makefile" "$WORK/Makefile"
cp "$ROOT/ci/build.yml" "$WORK/.github/workflows/build.yml"

cd "$WORK"
git init -q -b main
git add -A
git -c user.name=plokijuter -c user.email=plokijuter@users.noreply.github.com commit -q \
    -m "Build $(git -C "$ROOT" rev-parse --short HEAD) $(date +%F-%H%M)" \
    -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
SHA=$(git rev-parse HEAD)
git push -q -f "https://github.com/$REPO.git" main

echo "Waiting for the run of $SHA..."
RUN=""
for _ in $(seq 1 30); do
    RUN=$(gh run list -R "$REPO" --commit "$SHA" --json databaseId --jq '.[0].databaseId // empty')
    [ -n "$RUN" ] && break
    python3 -c 'import time; time.sleep(4)'
done
[ -n "$RUN" ] || { echo "no run started for $SHA" >&2; exit 1; }

gh run watch "$RUN" -R "$REPO" --exit-status --interval 15 >/dev/null || {
    gh run view "$RUN" -R "$REPO" --log-failed | tail -60 >&2
    exit 1
}

mkdir -p "$ROOT/ci-dist"
rm -f "$ROOT/ci-dist/WatchPair11.dylib"
gh run download "$RUN" -R "$REPO" -n dylib -D "$ROOT/ci-dist"
python3 "$ROOT/scripts/check_dylib.py" "$ROOT/ci-dist/WatchPair11.dylib"
(cd "$ROOT" && sha256sum Tweak.xm > ci-dist/source.sha256)
sha256sum "$ROOT/ci-dist/WatchPair11.dylib"
