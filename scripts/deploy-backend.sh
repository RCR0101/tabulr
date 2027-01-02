#!/usr/bin/env bash
# Deploys what the "Deploy Production" workflow does not, and only from a pushed
# commit that passed CI. The tag live/<name> then marks what is live.
#
#   scripts/deploy-backend.sh <name>    one of the names below
#   scripts/deploy-backend.sh check     which of them changed since their last deploy
set -euo pipefail
cd "$(dirname "$0")/.."

ALL="rules functions-node functions-python acad-drives tabulr-mcp cgpa-encryption test-logger"
paths() {
  case "$1" in
    rules) echo firestore.rules storage.rules ;;
    functions-node) echo functions ;;
    functions-python) echo functions-python ;;
    # The app code tool/mcp_generator.dart compiles in. It also imports
    # app_constants.dart, left out because every commit changes the version in it.
    tabulr-mcp) echo workers/tabulr-mcp workers/student-features.mjs workers/publication.mjs workers/drive-meter.mjs tool/mcp_generator.dart lib/models \
      lib/services/core/timetable_generator.dart lib/services/core/timetable_ranker.dart \
      lib/services/core/timetable_repair_service.dart lib/services/core/week_options.dart \
      lib/services/core/schedule_clashes.dart \
      lib/utils/course_code.dart lib/utils/datetime_utils.dart lib/utils/name_utils.dart ;;
    acad-drives) echo workers/acad-drives workers/student-features.mjs workers/publication.mjs workers/drive-meter.mjs ;;
    cgpa-encryption|test-logger) echo "workers/$1" ;;
    *) return 1 ;;
  esac
}
stop() { echo "Not deployed: $1" >&2; exit 1; }

name="${1:-}"
if [ "$name" = check ]; then
  for n in $ALL; do
    git diff --quiet "live/$n" HEAD -- $(paths "$n") 2>/dev/null ||
      echo "::warning::$n has changes that were not deployed, or was never deployed with scripts/deploy-backend.sh."
  done
  exit 0
fi
files="$(paths "$name")" || stop "name one of: $ALL"

git fetch -q origin +main:refs/remotes/origin/main '+refs/tags/live/*:refs/tags/live/*'
# New files count too: Firebase uploads whatever is in the folder.
[ -z "$(git status --porcelain)" ] || stop "there are uncommitted or new files."
sha="$(git rev-parse HEAD)"
[ "$sha" = "$(git rev-parse origin/main)" ] || stop "this is not the latest main on GitHub."
passed="$(gh run list --workflow ci.yml --commit "$sha" --event push --status success --json databaseId --jq length)"
[ "${passed:-0}" -gt 0 ] || stop "CI has not passed for ${sha:0:7}."

echo "Deploying $name from ${sha:0:7}. Changed since its last deploy:"
if git rev-parse -q --verify "refs/tags/live/$name" >/dev/null; then
  git --no-pager log --oneline "live/$name..HEAD" -- $files
  git --no-pager diff --stat "live/$name" HEAD -- $files
else
  echo "(unknown: first deploy with this script)"
fi

case "$name" in
  rules) firebase deploy --only firestore:rules,storage ;;
  functions-*) firebase deploy --only "functions:${name#functions-}" ;;
  *)
    cd "workers/$name"
    if [ "$name" = tabulr-mcp ]; then npm ci; npm run build:generator; fi
    npx --yes wrangler@4.81.0 deploy
    ;;
esac

git tag -f "live/$name" "$sha"
git push -qf origin "refs/tags/live/$name"
