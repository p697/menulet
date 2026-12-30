#!/bin/bash
# The iOS checks of a pull request, on this Mac, and then the merge. GitHub is short of Macs with Xcode 27: a five-minute check
# stood in line there for up to eighty, so its Macs only look again at main, after the merge.
#
# Usage: scripts/ci/land.sh [PR]   Without a number it only checks. Run it in the branch's own worktree, with everything committed.
set -u
cd "$(git rev-parse --show-toplevel)" || exit 2
[ -z "$(git status --porcelain)" ] || { echo "Commit first: the checks speak for a commit."; exit 2; }
git fetch -q origin main && git merge-base --is-ancestor origin/main HEAD || { echo "Merge origin/main first."; exit 7; }
head=$(git rev-parse HEAD); out=.build/checks; app=${MENULET_APP_BUILD:-.build/app}; mkdir -p "$out"
line=$(command -v agent-run || true)   # Waits for its turn when other builds are running on this Mac.
flags="-Xswiftc -O --disable-index-store -debug-info-format none"
app_flags=(ARCHS=arm64 COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO)

rules() {
  python3 scripts/validate-design.py && python3 scripts/animation/compile_scores.py --check &&
  python3 -m unittest discover -s scripts/tests -p test_release_audit.py && python3 -m unittest discover -s scripts/tests -p test_ci.py
}
kit() {
  ${line:+$line --} swift build --package-path Kit --build-tests $flags &&
  ${line:+$line --} swift test --package-path Kit --skip-build $flags
}
app() {
  xcodegen generate -q &&
  ${line:+$line --} xcodebuild build-for-testing -quiet -project Xiaojiudan.xcodeproj -scheme XiaojiudanStoreKit \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$app" "${app_flags[@]}" &&
  ${line:+$line --} xcodebuild build -quiet -project Xiaojiudan.xcodeproj -scheme Xiaojiudan -configuration Release \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$app" "${app_flags[@]}" \
    SWIFT_OPTIMIZATION_LEVEL=-Onone SWIFT_COMPILATION_MODE=singlefile DEBUG_INFORMATION_FORMAT=dwarf &&
  python3 scripts/ios/audit-release.py "$app/Build/Products/Release-iphonesimulator/Xiaojiudan.app"
}

# A commit already checked is not checked twice.
if [ "$(cat "$out/passed" 2>/dev/null)" != "$head" ]; then
  names=(rules); [ -z "$(git diff --name-only origin/main HEAD -- App Kit Config project.yml scripts)" ] || names+=(kit app)
  jobs=(); for name in "${names[@]}"; do ( $name ) > "$out/$name.log" 2>&1 & jobs+=($!); done
  failed=0
  for i in "${!names[@]}"; do
    if wait "${jobs[$i]}"; then echo "${names[$i]}: passed after ${SECONDS} s"
    else failed=1; echo "${names[$i]}: FAILED, see $out/${names[$i]}.log"; grep -E "error:|✘|FAILED|Error" "$out/${names[$i]}.log" | sort -u | head -20 | cut -c1-240; fi
  done
  [ $failed = 0 ] || exit 5
  [ "$(git rev-parse HEAD)" = "$head" ] && [ -z "$(git status --porcelain)" ] || { echo "The files changed meanwhile."; exit 11; }
  echo "$head" > "$out/passed"
fi
[ $# -gt 0 ] || exit 0
exec pr-land "$1" --head "$head" --no-cloud-checks
