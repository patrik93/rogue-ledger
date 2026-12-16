#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

package() {
    local toc version interface game_version release_type archive_name archive_path
    local -a versions interfaces
    toc=$(git show HEAD:RogueLedger/RogueLedger.toc | sed -E 's/[[:space:]]+$//')
    mapfile -t versions < <(sed -nE 's/^## Version:[[:blank:]]*(.*)$/\1/p' <<< "$toc")
    mapfile -t interfaces < <(sed -nE 's/^## Interface:[[:blank:]]*(.*)$/\1/p' <<< "$toc")
    if (( ${#versions[@]} != 1 || ${#interfaces[@]} != 1 )); then
        fail 'RogueLedger.toc must declare one Version and one Interface.'
    fi

    if [[ ${GITHUB_EVENT_NAME:-} == push ]]; then
        [[ ${GITHUB_REF:-} == refs/tags/v* ]] || fail 'A release push must use a version tag starting with v.'
        version=${GITHUB_REF#refs/tags/v}
    else
        version=${versions[0]}
    fi
    interface=${interfaces[0]}
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9]+([.-][a-zA-Z0-9]+)*)?$ ]] || fail 'Invalid addon version. Use a version such as 0.7.22 or 0.7.22-beta.1.'
    [[ $interface =~ ^([1-9][0-9]?)([0-9]{2})([0-9]{2})$ ]] || fail 'Invalid TOC Interface.'
    printf -v game_version '%d.%d.%d' "${BASH_REMATCH[1]}" "$((10#${BASH_REMATCH[2]}))" "$((10#${BASH_REMATCH[3]}))"

    if [[ ${version,,} =~ -(beta|rc)([.-]?[0-9]+)?$ ]]; then
        release_type=beta
    elif [[ $version == *-* ]]; then
        release_type=alpha
    else
        release_type=release
    fi

    archive_name="RogueLedger-$version.zip"
    archive_path="releases/$archive_name"
    mkdir -p releases
    git archive --format=zip --output="$archive_path" HEAD -- RogueLedger/
    if [[ ${GITHUB_EVENT_NAME:-} == push ]]; then
        python3 "$script_dir/stamp-toc.py" "$archive_path" "$version"
    fi
    printf '%s\n' \
        "archive_name=$archive_name" "archive_path=$archive_path" "version=$version" \
        "game_version=$game_version" "release_type=$release_type" >> "$GITHUB_OUTPUT"
}

curseforge_request() {
    curl --disable --silent --show-error --fail --connect-timeout 30 --max-time 120 \
        --header @- "$@" <<< "X-Api-Token: $CURSEFORGE_API"
}

publish_curseforge() {
    [[ -n ${CURSEFORGE_API:-} ]] || fail 'Set the curseforge_api Actions secret before publishing.'
    [[ ${CURSEFORGE_PROJECT_ID:-} =~ ^[1-9][0-9]*$ ]] || fail 'Set CURSEFORGE_PROJECT_ID to the numeric project ID.'
    [[ -f $ARCHIVE_PATH ]] || fail "Release ZIP is missing: $ARCHIVE_PATH"

    local api='https://wow.curseforge.com/api'
    local versions version_id metadata result file_id
    versions=$(curseforge_request "$api/game/wow/versions") || fail 'CurseForge game version lookup failed.'
    # CurseForge uses game version type 88568 for WoW Forever.
    version_id=$(jq -er --arg version "$WOW_GAME_VERSION" '
        map(select(.gameVersionTypeID == 88568 and .name == $version))
        | select(length == 1) | .[0].id | tonumber | select(. > 0 and floor == .)
    ' <<< "$versions" 2>/dev/null) || fail "CurseForge must list one WoW Forever entry for $WOW_GAME_VERSION before publishing."

    metadata=$(jq -cn --arg addon "$ADDON_VERSION" --arg game "$WOW_GAME_VERSION" \
        --argjson version_id "$version_id" --arg release_type "$RELEASE_TYPE" '{
        changelog: "RogueLedger \($addon) for WoW Forever \($game).",
        displayName: "RogueLedger \($addon)",
        gameVersions: [$version_id],
        releaseType: $release_type
    }')
    result=$(curseforge_request --form-string "metadata=$metadata" --form "file=@$ARCHIVE_PATH;type=application/zip" \
        "$api/projects/$CURSEFORGE_PROJECT_ID/upload-file") || fail 'CurseForge upload failed. Check the project files before retrying an uncertain upload.'
    file_id=$(jq -er '.id | tonumber | select(. > 0 and floor == .)' <<< "$result" 2>/dev/null) \
        || fail 'CurseForge did not return a file ID. Check the project files before retrying.'
    printf 'CurseForge accepted RogueLedger %s as file %s.\n' "$ADDON_VERSION" "$file_id"
}

publish_github() {
    local tag=$GITHUB_REF_NAME archive="releases/$ARCHIVE_NAME"
    local existing asset_digest hash notes
    local -a options=(--verify-tag --title "RogueLedger $ADDON_VERSION")
    [[ -f $archive ]] || fail "Release ZIP is missing: $archive"

    if existing=$(gh release view "$tag" --json assets 2>&1); then
        asset_digest=$(jq -r --arg name "$ARCHIVE_NAME" '.assets[] | select(.name == $name) | .digest // "unknown"' <<< "$existing")
        if [[ -z $asset_digest ]]; then
            gh release upload "$tag" "$archive"
            return
        fi
        hash=$(sha256sum "$archive")
        [[ $asset_digest == "sha256:${hash%% *}" ]] || fail "GitHub already has a different or unverifiable asset named $ARCHIVE_NAME on $tag."
        printf 'GitHub already has the matching ZIP on %s.\n' "$tag"
        return
    fi
    [[ $existing == 'release not found' ]] || fail "GitHub could not check for a release on $tag."

    if [[ $RELEASE_TYPE != release ]]; then
        options+=(--prerelease)
    fi
    notes="For WoW Forever $WOW_GAME_VERSION. Extract the attached ZIP into your Interface/AddOns folder."
    gh release create "$tag" "$archive" --notes "$notes" "${options[@]}"
}

case "${1:-}" in
    package) package ;;
    curseforge) publish_curseforge ;;
    github) publish_github ;;
    *) fail 'Usage: release.sh {package|curseforge|github}' ;;
esac
