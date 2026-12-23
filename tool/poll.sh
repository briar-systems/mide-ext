#!/bin/sh
# look for a later release of every entry, and open a pull request for each that moves its
# pin. one scope.sh finds needs no person merges once CI passes, one at a time, each from
# main as the last left it, so the main branch's rule that a change be up to date holds.
# the rest wait, with why. a pull request of the poll's own still open is taken up again.
#
# a pull request the workflow's token opens has its CI run held for approval, which the
# token gives, as only the poll's own pull requests are approved here.
# needs gh, with GH_TOKEN, and a clone of the index on main with origin to push to.
# usage: tool/poll.sh
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
pinned=0
waiting=0

# the id of the pull request run CI made on a commit, once it shows, or nothing
# ---
# $1: the branch
# $2: the commit
ci_run() {
    tries=0
    while [ $tries -lt 60 ]; do
        id=$(gh run list --workflow ci.yml --branch "$1" --event pull_request --json databaseId,headSha \
            --jq "map(select(.headSha == \"$2\"))[0].databaseId // empty")
        [ -z "$id" ] || { echo "$id"; return; }
        tries=$((tries + 1))
        sleep 5
    done
}

# wait for a run to end, approving it each time it is held, as a run is not held the moment
# it shows but a while after
# ---
# $1: the run
# ret: 0 when it passed, else 1, having said why
settle() {
    approved=0
    tries=0
    while [ $tries -lt 360 ]; do
        state=$(gh run view "$1" --json status,conclusion --jq '"\(.status) \(.conclusion)"')
        case "$state" in
            "completed success") return 0 ;;
            "completed action_required" | "waiting "*)
                if [ $approved = 0 ]; then
                    gh api --method POST "repos/{owner}/{repo}/actions/runs/$1/approve" > /dev/null || { echo "CI run $1 could not be approved"; return 1; }
                    approved=1
                fi
                ;;
            "completed "*) echo "CI did not pass: run $1 ended ${state#completed }"; return 1 ;;
        esac
        tries=$((tries + 1))
        sleep 10
    done
    echo "CI run $1 did not end within an hour"
    return 1
}

# approve CI on a branch's pull request, wait for it, and merge
# ---
# $1: the branch, checked out as it was pushed
# $2: 1 to run CI again when its last run failed, as for a pull request taken up again
# ret: 0 when it merged, else 1, having said why
land() {
    # the commit here, as the pull request goes on naming the one before for a while after a push
    head=$(git rev-parse HEAD)
    id=$(ci_run "$1" "$head")
    [ -n "$id" ] || { echo "no CI run showed on $1"; return 1; }

    # a failure may have been the network's or the runner's, and is tried once more each poll.
    # the run is waited on only once it has left the failure, so its old outcome is not read
    failed=$(gh run view "$id" --json conclusion --jq '.conclusion == "failure"')
    if [ "$2" = 1 ] && [ "$failed" = true ]; then
        gh run rerun "$id" --failed > /dev/null || { echo "CI on $1 could not be run again"; return 1; }
        tries=0
        while [ $tries -lt 30 ] && [ "$(gh run view "$id" --json status --jq .status)" = completed ]; do
            tries=$((tries + 1))
            sleep 5
        done
    fi

    settle "$id" || return 1
    gh pr merge "$1" --squash --delete-branch --match-head-commit "$head" > /dev/null 2>&1 || { echo "$1 could not be merged"; return 1; }
}

for file in index/*/*.toml; do
    # every entry starts from main as it is now, which a merge before it may have moved
    git fetch -q origin main
    git checkout -q -B main origin/main
    tag=$(sh "$here/update.sh" "$file") || continue
    name=${file#index/}
    name=${name%.toml}
    branch=update/$name/$tag

    # a release offered before is left to its pull request: one a person closed stays closed,
    # and one still open is taken up again. made on a main that has moved since, it is made
    # again on main as it is, so its CI runs with main's checks. on main as it is, a run of
    # its CI that failed is run again
    state=$(gh pr list --head "$branch" --state all --json state --jq '.[0].state // empty')
    again=0
    if [ "$state" = OPEN ]; then
        git fetch -q origin "$branch"
        if [ "$(git rev-parse FETCH_HEAD^)" = "$(git rev-parse origin/main)" ]; then
            git checkout -q -- "$file"
            git checkout -q -B "$branch" FETCH_HEAD
            again=1
        else
            git checkout -q -B "$branch"
            git commit -q -am "chore: $name is pinned to $tag"
            git push -q -f -u origin "$branch"
        fi
    elif [ -n "$state" ]; then
        git checkout -q -- "$file"
        continue
    else
        git checkout -q -b "$branch"
        git commit -q -am "chore: $name is pinned to $tag"
        git push -q -u origin "$branch"
    fi

    scope=$(sh "$here/scope.sh" origin/main)
    if [ -z "$state" ]; then
        gh pr create --head "$branch" --title "chore: $name is pinned to $tag" \
            --body "$name released $tag. This pins it, found by the index's poll. $scope" > /dev/null
    fi
    if [ "$scope" != auto ]; then
        echo "$name $tag waits for a person: ${scope#review: }"
        waiting=$((waiting + 1))
        continue
    fi
    if why=$(land "$branch" "$again"); then
        echo "$name is pinned to $tag"
        pinned=$((pinned + 1))
    else
        [ -n "$state" ] || gh pr comment "$branch" --body "$why, so this waits for a person." > /dev/null
        echo "$name $tag waits for a person: $why"
        waiting=$((waiting + 1))
    fi
done
echo "$pinned pinned, $waiting waiting"
