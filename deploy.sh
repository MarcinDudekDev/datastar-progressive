#!/usr/bin/env bash
# deploy.sh — ship this repo to the homelab `server` (live since 2026-10-07).
#
# anna152 is NOT a target any more: its datastar-demos unit is disabled and
# redeploying there would resurrect it next to the live one. Public traffic for
# datastar.byst.re still enters via anna152 nginx, which proxies over Tailscale
# to server:8084 -> 127.0.0.1:8002.
#
# Shape (homelab RUNBOOK): rsync code to a staging dir, then install-app.sh
# (keeps rsvp_*.json state, rebuilds the venv, fixes perms), then restart.
set -euo pipefail

HOST=${DEPLOY_HOST:-marcin@server}
APP=datastar
STAGE=/home/marcin/stage/$APP
HERE=$(dirname "$(realpath "${BASH_SOURCE[0]}")")

PW=$(credstore get server marcin)

echo ">> rsync -> $HOST:$STAGE"
ssh "$HOST" "mkdir -p '$STAGE'"
rsync -az --delete \
    --exclude='.git/' --exclude='.venv/' --exclude='__pycache__/' --exclude='*.pyc' \
    --exclude='.claude/' --exclude='rsvp_library.json' --exclude='rsvp_state.json' \
    --exclude='datastar-demos.*' \
    "$HERE"/ "$HOST:$STAGE"/

echo ">> install-app.sh + restart"
printf '%s\n' "$PW" | ssh "$HOST" "sudo -S -p '' sh -c '/usr/local/sbin/install-app.sh $APP $STAGE && systemctl restart $APP'"

echo ">> health"
code=000
for _ in 1 2 3 4 5 6 7 8 9 10; do
    code=$(ssh "$HOST" "curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8002/" || true)
    [ "$code" = 200 ] && break
    sleep 2
done
echo "server local: $code"
[ "$code" = 200 ] || { echo "FAIL: app not answering on server"; exit 1; }
pub=$(curl -s -o /dev/null -w '%{http_code}' https://datastar.byst.re/)
echo "public: $pub"
[ "$pub" = 200 ] || { echo "FAIL: public URL"; exit 1; }
echo "deployed $APP"
