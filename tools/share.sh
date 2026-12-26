#!/bin/zsh
# Commit and push only the named paths. Safe with several agents working in this folder.
# tools/share.sh "WHO: what changed" path [path...]
cd "${0:A:h}/.." || exit 1
[ $# -ge 2 ] || { echo 'usage: tools/share.sh "WHO: what" path...'; exit 1; }
msg=$1; shift; L=.git/share.lock; n=0
until mkdir $L 2>/dev/null; do n=$((n+1)); [ $n -gt 60 ] && { echo "still locked, try again later"; exit 1; }; sleep 1; done
trap 'rmdir $L' EXIT
export GH_TOKEN=$(gh auth token --user KyleziNho)
g() { git -c credential.helper= -c credential.helper='!gh auth git-credential' "$@"; }
git add -- "$@" || exit 1
git diff --cached --quiet && echo "nothing new" || git commit -q -m "$msg

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" || exit 1
g fetch -q origin && git merge -q --no-edit origin/main || { git merge --abort 2>/dev/null; echo "committed here, NOT pushed: clashes with the PC. Tell the coordinator."; exit 1; }
g push -q origin HEAD:main && echo "pushed $(git log -1 --format='%h %s')"
