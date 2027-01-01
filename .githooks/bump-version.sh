#!/usr/bin/env bash
#
# Bumps the app version by one patch + one build number and writes it to the
# four places that must stay in lockstep:
#   - pubspec.yaml              version: MAJOR.MINOR.PATCH+BUILD
#   - app_constants.dart        AppMeta.version = 'MAJOR.MINOR.PATCH'
#   - web/version.json          {"version": "MAJOR.MINOR.PATCH+BUILD"}
#   - web/index.html            <meta name="app-version" content="…+BUILD">
#
# Invoked by .githooks/pre-commit, but safe to run by hand too. Pass --stage to
# also `git add` the changed files (the hook does this so the bump lands in the
# same commit).
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "$REPO_ROOT"

PUBSPEC="pubspec.yaml"
CONFIG="lib/constants/app_constants.dart"
WEB_JSON="web/version.json"
WEB_PAGE="web/index.html"

for f in "$PUBSPEC" "$CONFIG" "$WEB_JSON" "$WEB_PAGE"; do
  if [ ! -f "$f" ]; then
    echo "bump-version: missing $f" >&2
    exit 1
  fi
done

parse_version() {  # reads "version: X.Y.Z+B" from stdin
  sed -n 's/^version:[[:space:]]*\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*+[0-9][0-9]*\).*/\1/p' | head -1
}

# Current "version: X.Y.Z+B" from pubspec (the single source of truth).
current="$(parse_version < "$PUBSPEC")"
if [ -z "$current" ]; then
  echo "bump-version: could not parse 'version: X.Y.Z+B' from $PUBSPEC" >&2
  exit 1
fi

# Already bumped since the last commit? Leave it alone.
#
# Git runs pre-commit (which calls this) BEFORE commit-msg, and only pre-commit
# can add files to the commit being built — so the bump cannot be deferred until
# after the message is validated. When commit-msg then rejects the message, the
# commit does not happen but this bump is already written and staged. Without
# this check the retry bumped a second time and the version number silently
# skipped one.
#
# Comparing against HEAD rather than tracking state: if the working version
# already differs from the committed one, a bump is pending and re-running is a
# no-op.
committed="$(git show HEAD:"$PUBSPEC" 2>/dev/null | parse_version || true)"
if [ -n "$committed" ] && [ "$current" != "$committed" ]; then
  echo "bump-version: $current already pending since $committed; not bumping again"
  if [ "${1:-}" = "--stage" ]; then
    git add "$PUBSPEC" "$CONFIG" "$WEB_JSON" "$WEB_PAGE"
  fi
  exit 0
fi

semver="${current%%+*}"   # X.Y.Z
build="${current##*+}"    # B
major="${semver%%.*}"
patch="${semver##*.}"
rest="${semver#*.}"
minor="${rest%%.*}"

new_patch=$((patch + 1))
new_build=$((build + 1))
new_semver="${major}.${minor}.${new_patch}"
new_full="${new_semver}+${new_build}"

# Rewrite in place. perl -i is portable across macOS/Linux (BSD vs GNU sed).
# Only the top-level `version:` line (column 0) is touched, never indented
# dependency version fields.
perl -0pi -e "s/^version:[ \t]*\Q$current\E[ \t]*\$/version: $new_full/m" "$PUBSPEC"

# Replace whatever is inside the AppMeta.version string literal, regardless of its
# old value, so the files can't drift.
perl -0pi -e "s/(static const String version = ')[^']*(')/\${1}$new_semver\${2}/" "$CONFIG"

# Replace the JSON "version" value.
perl -0pi -e "s/(\"version\"\s*:\s*\")[^\"]*(\")/\${1}$new_full\${2}/" "$WEB_JSON"

# The page knows its own version, to tell whether it is the current one.
perl -0pi -e "s/(<meta name=\"app-version\" content=\")[^\"]*(\")/\${1}$new_full\${2}/" "$WEB_PAGE"

echo "bump-version: $current -> $new_full"

if [ "${1:-}" = "--stage" ]; then
  git add "$PUBSPEC" "$CONFIG" "$WEB_JSON" "$WEB_PAGE"
fi
