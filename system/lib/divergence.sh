# Sourced by ./update and system/bin/caelestia-update-check, so both tell the
# kinds of divergence from origin apart in exactly the same way.

# Local commits that origin/<branch> has NEVER carried, as far as this clone
# knows. Empty means the other machine ported and force-pushed, so adopting
# origin loses no work. Anything printed was committed (or ported) only here.
#
# "Carried" is judged by CONTENT IDENTITY, not by SHA. A commit counts as seen
# when origin has, at any point, held:
#   - that exact commit (any value in the tracking ref's reflog), or
#   - a commit with the same author date and subject: the same change before
#     or after a rebase. A port keeps both, and a re-port on THIS machine gives
#     every fork commit a new SHA without making it new work.
#
# Matching against every value origin has had, not only its current tip,
# matters: a commit the other machine's port dropped on purpose (superseded by
# upstream) is missing from the new tip but was on the old one, so it is not
# lost work.
#
# Upstream commits (reachable from upstream/main) never count: if this side
# synced to a newer upstream than origin, the next port picks them up again.
#
# 2026-12-15: the SHA-only version of this test refused to adopt the 12-05 port
# from the other machine, because this machine had re-ported (unpushed) on
# 11-30. A manual `git rebase` then tried to replay the fork from v2.0.3.
unseen_local_commits() {
    local ref="refs/remotes/origin/$1" h at s keys
    local seen=()
    # Read the raw log, not `git reflog show`: each line holds the OLD and the
    # NEW value, and the old one is often the only record of the pre-port tip
    # (a clone does not log the tracking ref's initial value).
    while read -r h; do
        # Reflog entries can outlive their objects after a gc; skip those.
        git cat-file -e "$h^{commit}" 2>/dev/null && seen+=("$h")
    done < <(awk '{print $1; print $2}' "$(git rev-parse --git-path "logs/$ref")" 2>/dev/null \
                 | grep -v '^0\{40\}$' | sort -u)
    seen+=("$ref")

    local not_upstream=()
    git rev-parse -q --verify upstream/main >/dev/null 2>&1 && not_upstream=(upstream/main)

    keys="$(git log --format='%at %s' "${seen[@]}" --not "${not_upstream[@]}" -- 2>/dev/null)"
    git log --format='%H %at %s' HEAD --not "${seen[@]}" "${not_upstream[@]}" -- 2>/dev/null \
        | while read -r h at s; do
            grep -qxF -- "$at $s" <<<"$keys" || printf '%s\n' "$h"
        done
}

# Is HEAD based on a strictly NEWER upstream than origin/<branch>? Then THIS
# machine ported (and has not published yet), whatever unseen_local_commits
# says: a port keeps author date + subject, so by content alone origin "has
# seen" every ported commit, and adopting it would silently undo the port.
# Returns 1 when unsure (no upstream/main fetched).
local_port_is_newer() {
    local here there
    git rev-parse -q --verify upstream/main >/dev/null 2>&1 || return 1
    here="$(git merge-base HEAD upstream/main 2>/dev/null)" || return 1
    there="$(git merge-base "origin/$1" upstream/main 2>/dev/null)" || return 1
    [ "$here" != "$there" ] && git merge-base --is-ancestor "$there" "$here"
}
