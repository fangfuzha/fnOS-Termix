#!/bin/bash

### Shared helpers for locating the application data directory and the
### legacy Docker named volume.
###
### Why this file exists: fnOS does not expose one single documented path
### for an application's runtime data.  The compose file receives
### TRIM_PKGVAR, but install_init runs before the app center injects its
### variables in some flows and uninstall_init runs in a different context
### again, so neither script can rely on one source alone.  Both lifecycle
### scripts source this file so they agree on one directory; the helpers
### try several sources in a fixed order and take the first plausible
### answer.
###
### This file is a library: it is sourced, never executed on its own.
### When executed directly it is a no-op that returns 0.

# resolve_data_dir
#
# Prints the target data directory on stdout and returns 0, or returns 1
# when nothing could be resolved.  Candidates are tried in order and the
# first one that exists as a directory, or whose parent directory exists
# (fresh install: the directory itself is created later), is used:
#   1. $TRIM_PKGVAR                        (fnOS runtime data directory)
#   2. readlink -f /var/apps/<app>/var     (the symlink fnOS creates)
#   3. the volume of $TRIM_APPDEST moved   (/vol1/@appcenter/x ->
#      from @appcenter to @appdata          /vol1/@appdata/x)
#   4. the volume of the legacy named      (its backing directory lives
#      volume's mountpoint                  on /vol{n}/docker/volumes/...)
#   5. /vol1/@appdata/<app>                (single-volume default)
resolve_data_dir() {
    local appname="${TRIM_APPNAME:-termix}"
    local candidate=""

    # 1) fnOS injects TRIM_PKGVAR for compose: the runtime data directory.
    if [ -n "${TRIM_PKGVAR:-}" ]; then
        candidate="${TRIM_PKGVAR}"
        if [ -d "$candidate" ] || [ -d "$(dirname "$candidate")" ]; then
        printf '%s\n' "$candidate"
            return 0
        fi
    fi

    # 2) The symlink /var/apps/<app>/var -> /vol{n}/@appdata/<app>.
    candidate="$(readlink -f "/var/apps/${appname}/var" 2>/dev/null || true)"
    if [ -n "$candidate" ] && { [ -d "$candidate" ] || [ -d "$(dirname "$candidate")" ]; }; then
        printf '%s\n' "$candidate"
            return 0
    fi

    # 3) The app is installed under /vol{n}/@appcenter/<app>; the data
    #    directory belongs on the same volume under @appdata instead.
    if [ -n "${TRIM_APPDEST:-}" ]; then
        local root="${TRIM_APPDEST%/@appcenter/*}"
        if [ "$root" = "${TRIM_APPDEST}" ]; then
            root="${TRIM_APPDEST%/*}"
        fi
        candidate="${root}/@appdata/${appname}"
        if [ -d "$candidate" ] || [ -d "$(dirname "$candidate")" ]; then
        printf '%s\n' "$candidate"
            return 0
        fi
    fi

    # 4) The legacy named volume lives on /vol{n}/docker/volumes/...;
    #    reuse that volume for the data directory.
    local legacy=""
    legacy="$(legacy_volume_mountpoint 2>/dev/null || true)"
    if [ -n "$legacy" ]; then
        local root="${legacy%/docker/volumes/*}"
        candidate="${root}/@appdata/${appname}"
        if [ -d "$candidate" ] || [ -d "$(dirname "$candidate")" ]; then
        printf '%s\n' "$candidate"
            return 0
        fi
    fi

    # 5) Single-volume default.
    candidate="/vol1/@appdata/${appname}"
    if [ -d "$candidate" ] || [ -d "$(dirname "$candidate")" ]; then
        printf '%s\n' "$candidate"
            return 0
    fi

    return 1
}

# legacy_volume_mountpoint
#
# Prints the mountpoint of the legacy Docker named volume
# "termix_termix-data" on stdout and returns 0, or returns 1 when the
# volume does not exist (fresh installs, or once it was migrated away).
legacy_volume_mountpoint() {
    if ! command -v docker >/dev/null 2>&1; then
        return 1
    fi
    local mountpoint=""
    mountpoint="$(docker volume inspect -f '{{.Mountpoint}}' termix_termix-data 2>/dev/null || true)"
    if [ -n "$mountpoint" ] && [ -d "$mountpoint" ]; then
        printf '%s\n' "$mountpoint"
        return 0
    fi
    return 1
}

# Executed directly: nothing to do, report success.  When sourced, $0 is
# the caller's script, so sourcing continues into the caller's body.
if [ "${0##*/}" = "data_dir.sh" ]; then
    exit 0
fi
