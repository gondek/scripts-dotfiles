function ga --description "Amend everything into the last commit and force-push, if it's recent and mine"
    set -l author (git log -1 --format='%an <%ae>'); or return 1
    if not string match -qi -- '*gondek*' $author
        echo "ga: the last commit is by $author" >&2
        return 1
    end
    # committer date, which amending resets, so ga can be run again and again
    set -l age (math (date +%s) - (git log -1 --format=%ct))
    if test $age -ge 900
        echo "ga: the last commit is more than 15 minutes old" >&2
        return 1
    end
    git add --all && git commit --amend --no-edit && git push --force-with-lease
end
