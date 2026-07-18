#!/bin/bash

set -euo pipefail

WORK_BRANCH="work"
PUBLIC_BRANCH="public"
REMOTE_NAME="origin"
PUBLIC_REMOTE_BRANCHES=("main" "gh-pages")

die() {
    echo "ERROR: $*" >&2
    exit 1
}

confirm() {
    local prompt=$1
    local answer

    read -r -p "$prompt [y/N]: " answer
    [ "$answer" = "y" ] || [ "$answer" = "Y" ]
}

echo "-------------------------------------------------------"
echo "ERASMUS+ PROJECT: WEBSITE PUBLISHING TOOL"
echo "-------------------------------------------------------"

[ "$(git branch --show-current)" = "$WORK_BRANCH" ] ||
    die "Start publication from the local-only '$WORK_BRANCH' branch."

[ -z "$(git status --porcelain)" ] ||
    die "Commit or discard local changes before publishing."

cat <<EOF

The '$WORK_BRANCH' branch is local-only. Once the public snapshot is pushed,
GitHub cannot restore its intermediate commits.
EOF

if confirm "Stop now to propagate '$WORK_BRANCH' privately to another host?"; then
    cat <<EOF

Publication stopped. Transfer the branch using your chosen private method,
verify it on the other host, and run this script again.
EOF
    exit 0
fi

confirm "Continue without another private copy of '$WORK_BRANCH'?" ||
    die "Publication cancelled."

commit_msg=
while [ -z "$commit_msg" ]; do
    read -r -p "Public release commit message: " commit_msg
done

repo_root=$(git rev-parse --show-toplevel)
public_worktree=$(mktemp -d "${TMPDIR:-/tmp}/smaile-public.XXXXXX")

cleanup() {
    git -C "$repo_root" worktree remove --force "$public_worktree" \
        >/dev/null 2>&1 || true
    rm -rf "$public_worktree"
}
trap cleanup EXIT

git worktree add --quiet "$public_worktree" "$PUBLIC_BRANCH"

git -C "$public_worktree" rm -r --quiet --ignore-unmatch .
git -C "$public_worktree" checkout "$WORK_BRANCH" -- .
git -C "$public_worktree" rm -rf --quiet --ignore-unmatch latex
git -C "$public_worktree" clean -fdq latex

echo
echo "Public snapshot changes:"
git -C "$public_worktree" status --short
echo
echo "The public snapshot excludes latex/ and has release-only history."

confirm "Commit and publish exactly this snapshot?" ||
    die "Publication cancelled; no commit or push was made."

git -C "$public_worktree" add -A
if git -C "$public_worktree" diff --cached --quiet; then
    die "The public snapshot is unchanged; nothing to publish."
fi
git -C "$public_worktree" commit -m "$commit_msg"

push_args=()
for branch in "${PUBLIC_REMOTE_BRANCHES[@]}"; do
    push_args+=("$PUBLIC_BRANCH:$branch")
done

echo "Pushing the release-only snapshot to GitHub..."
git -C "$public_worktree" push --atomic --force-with-lease \
    "$REMOTE_NAME" "${push_args[@]}"

echo "Published: https://smaileproject.github.io"
