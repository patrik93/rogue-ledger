#!/usr/bin/env bash
set -euo pipefail

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
release_script="$project_root/.github/scripts/release.sh"
fixture=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/rogueledger-release.XXXXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
cd -- "$fixture"

expect_failure() {
    local message=$1 output
    shift
    if output=$("$@" 2>&1) || [[ $output != *"$message"* ]]; then
        printf 'Expected failure containing %s, got:\n%s\n' "$message" "$output" >&2
        exit 1
    fi
}

git init -q
mkdir RogueLedger
printf '## Interface: 16009\r\n## Version: 0.1.0-dev\r\n' > RogueLedger/RogueLedger.toc
printf 'synthetic addon data\n' > RogueLedger/.fixture
printf 'outside the addon\n' > unrelated.txt
git add RogueLedger unrelated.txt
git -c user.name='Release Fixture' -c user.email='fixture' -c commit.gpgsign=false commit -qm 'Synthetic release fixture'
printf 'untracked data\n' > RogueLedger/untracked.txt

export GITHUB_OUTPUT="$fixture/outputs" GITHUB_EVENT_NAME=push GITHUB_REF=refs/tags/v1.2.3-beta.1
expect_failure 'Invalid addon version' env GITHUB_REF=refs/tags/v1.2 bash "$release_script" package
expect_failure 'must use a version tag' env GITHUB_REF=refs/heads/main bash "$release_script" package
bash "$release_script" package
grep -Fxq 'game_version=1.60.9' "$GITHUB_OUTPUT"
grep -Fxq 'release_type=beta' "$GITHUB_OUTPUT"
grep -Fxq 'archive_path=releases/RogueLedger-1.2.3-beta.1.zip' "$GITHUB_OUTPUT"
archive='releases/RogueLedger-1.2.3-beta.1.zip'
diff -u <(printf '%s\n' 'RogueLedger/' 'RogueLedger/.fixture' 'RogueLedger/RogueLedger.toc') <(unzip -Z1 "$archive" | sort)
unzip -tq "$archive"
diff -u <(printf '## Interface: 16009\r\n## Version: 1.2.3-beta.1\r\n') <(unzip -p "$archive" RogueLedger/RogueLedger.toc)
git diff --exit-code -- RogueLedger/RogueLedger.toc
original_hash=$(sha256sum "$archive")
bash "$release_script" package
[[ $(sha256sum "$archive") == "$original_hash" ]]

GITHUB_EVENT_NAME=workflow_dispatch bash "$release_script" package
diff -u <(git show HEAD:RogueLedger/RogueLedger.toc) <(unzip -p releases/RogueLedger-0.1.0-dev.zip RogueLedger/RogueLedger.toc)

curl() {
    local header arg metadata=''
    read -r header
    [[ $header == 'X-Api-Token: synthetic-token' ]] || return 1
    case "${@: -1}" in
        */game/wow/versions)
            if [[ ${MOCK_MODE:-} == missing-version ]]; then
                printf '%s\n' '[{"gameVersionTypeID":517,"name":"1.60.9","id":15}]'
            else
                printf '%s\n' '[{"gameVersionTypeID":517,"name":"1.60.9","id":15},{"gameVersionTypeID":88568,"name":"1.60.9","id":25}]'
            fi
            ;;
        */projects/123/upload-file)
            [[ " $* " == *" file=@$ARCHIVE_PATH;type=application/zip "* ]] || return 1
            for arg in "$@"; do
                if [[ $arg == metadata=* ]]; then metadata=${arg#metadata=}; fi
            done
            jq -e '.gameVersions == [25] and .releaseType == "beta"' <<< "$metadata" >/dev/null || return 1
            printf '%s\n' '{"id":456}'
            ;;
        *) return 1 ;;
    esac
}

gh() {
    [[ $1 == release && $3 == v1.2.3-beta.1 ]] || return 1
    case "$2:${MOCK_MODE:-}" in
        view:new) printf '%s\n' 'release not found' >&2; return 1 ;;
        view:existing) printf '%s\n' '{"assets":[]}' ;;
        view:matching|view:conflict)
            jq -cn --arg name "$ARCHIVE_NAME" --arg digest "$MOCK_DIGEST" '{assets: [{name: $name, digest: $digest}]}'
            ;;
        create:new)
            [[ $4 == "$ARCHIVE_PATH" && " $* " == *' --verify-tag '* && " $* " == *' --prerelease '* ]] || return 1
            printf '%s\n' 'Mock release created.'
            ;;
        upload:existing)
            [[ $4 == "$ARCHIVE_PATH" && $# == 4 ]] || return 1
            printf '%s\n' 'Mock ZIP attached.'
            ;;
        *) return 1 ;;
    esac
}
export -f curl gh

export CURSEFORGE_API=synthetic-token CURSEFORGE_PROJECT_ID=123 ARCHIVE_PATH="$archive"
export ADDON_VERSION=1.2.3-beta.1 WOW_GAME_VERSION=1.60.9 RELEASE_TYPE=beta
export GITHUB_REF_NAME=v1.2.3-beta.1 ARCHIVE_NAME=${archive##*/}
bash "$release_script" curseforge | grep -Fxq 'CurseForge accepted RogueLedger 1.2.3-beta.1 as file 456.'
expect_failure 'must list one WoW Forever entry' env MOCK_MODE=missing-version bash "$release_script" curseforge
MOCK_MODE=new bash "$release_script" github | grep -Fxq 'Mock release created.'
MOCK_MODE=existing bash "$release_script" github | grep -Fxq 'Mock ZIP attached.'
hash=$(sha256sum "$archive")
MOCK_MODE=matching MOCK_DIGEST="sha256:${hash%% *}" bash "$release_script" github | grep -Fq 'already has the matching ZIP'
expect_failure 'different or unverifiable asset' env MOCK_MODE=conflict MOCK_DIGEST=sha256:other bash "$release_script" github

printf '%s\n' 'Linux release checks passed.'
