#!/usr/bin/env bash
# Stops a commit that would contain Battle.net credentials or your guild's
# web data. Install as a hook: cp tools/check-secrets.sh .git/hooks/pre-commit
set -euo pipefail

status=0

# A secret assigned a value anywhere except the placeholder file.
staged_files=$(git diff --cached --name-only --diff-filter=AM)
for f in $staged_files; do
	[ "$f" = "tools/sync/.env.example" ] && continue
	[ -f "$f" ] || continue
	if grep -nE '(BNET_CLIENT_SECRET|clientSecret|client_secret)[[:space:]]*[=:][[:space:]]*["'"'"']?[A-Za-z0-9]{16,}' "$f" >/dev/null 2>&1; then
		echo "Blocked: $f looks like it contains a client secret." >&2
		status=1
	fi
	case "$f" in
	*.env | tools/sync/.env)
		echo "Blocked: $f is an env file." >&2
		status=1
		;;
	esac
done

# Your own web data (a real snapshot has generated above 0).
if git diff --cached --no-color -U0 -- GuildLedger/Data/Import.lua |
	grep -qE '^\+.*generated = [1-9][0-9]*'; then
	echo "Blocked: GuildLedger/Data/Import.lua holds your guild's data. Unstage it." >&2
	status=1
fi

exit $status
