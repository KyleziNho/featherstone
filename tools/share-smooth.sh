#!/bin/zsh
# Commit and push only the named paths to the branch `smooth`, from your own clone of it.
# tools/share-smooth.sh "WHO: what changed" path [path...]
cd "${0:A:h}/.." || exit 1
[ $# -ge 2 ] || { echo 'usage: tools/share-smooth.sh "WHO: what" path...'; exit 1; }
[ "$(git branch --show-current)" = smooth ] || { echo "not on smooth"; exit 1; }
msg=$1; shift
# This repository only: never the address of the computer it runs on.
git config user.name KyleziNho; git config user.email 186487895+KyleziNho@users.noreply.github.com
export GH_TOKEN=$(gh auth token --user KyleziNho)
g() { git -c credential.helper= -c credential.helper='!gh auth git-credential' "$@"; }
git add -A -- "$@" || exit 1
git diff --cached --quiet && echo "nothing new" || git commit -q -m "$msg

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" || exit 1
for try in 1 2 3; do
	g fetch -q origin smooth && git merge -q --no-edit FETCH_HEAD || { git merge --abort 2>/dev/null; echo "committed here, NOT pushed: clashes. Merge origin/smooth by hand."; exit 1; }
	g push -q origin HEAD:smooth && { echo "pushed $(git log -1 --format='%h %s')"; exit 0; }
done
echo "NOT pushed, try again"; exit 1
