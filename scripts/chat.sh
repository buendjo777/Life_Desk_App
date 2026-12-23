#!/bin/bash
# "Ask me", the website's chat. It runs on Cloudflare's free plan; the notes it answers from are private and stay out of this repository.
#   scripts/chat.sh test        check the rules, with invented notes
#   scripts/chat.sh sign-in     let Wrangler use the Cloudflare account (once; it opens the browser)
#   scripts/chat.sh try         the site with the chat, only on this Mac: http://localhost:8789/?chat
#                               its answers come out of the same free day as the live chat's, so ask it little
#   scripts/chat.sh try no-ai   the same without Cloudflare, to check the page itself
#   scripts/chat.sh live        put the ticked answers online. Run it again after changing them; only with Jose's say
set -euo pipefail
cd "$(dirname "$0")/.."
BASE="$HOME/Library/Application Support/AboutJose"
NOTES="${CHAT_NOTES:-$HOME/jose-brain/Career/Portfolio chat}"
WRANGLER="$BASE/tools/wrangler/node_modules/.bin/wrangler"
export PATH="$BASE/tools/node/bin:$PATH" WRANGLER_SEND_METRICS=false

case "${1:-}" in
  test) exec node --test chat/chat.test.js ;;
  sign-in) exec "$WRANGLER" login --scopes account:read user:read workers:write workers_scripts:write d1:write ai:write ;;
  try|prepare)
    # It runs from a folder outside the repository, so neither the notes nor the test questions can be committed.
    RUN="$BASE/chat"
    mkdir -p "$RUN"; rm -rf "$RUN/site"
    cp chat/*.js chat/schema.sql chat/wrangler.jsonc "$RUN/"
    cp -R docs/page "$RUN/site"; cp web/index.html web/*.css web/*.js "$RUN/site/"
    python3 scripts/web-words.py about/story.json "$RUN/site/index.html" "https://buendjo777.github.io/Life_Desk_App/page/"
    node chat/notes.js "$NOTES" "$RUN/notes.json" --all
    cd "$RUN"
    if [ "${2:-}" = no-ai ]; then sed -i '' '/"ai":/d' wrangler.jsonc; fi
    "$WRANGLER" d1 execute DB --local --yes --file schema.sql > /dev/null
    if [ "$1" = prepare ]; then echo "Ready in $RUN"; exit; fi
    exec "$WRANGLER" dev --ip 127.0.0.1 --port 8789 --assets site --var "SITES:http://localhost:8789" ${MODEL:+--var "MODEL:$MODEL"} ;;
  live)
    RUN="$BASE/live"
    mkdir -p "$RUN"
    cp chat/*.js chat/schema.sql chat/wrangler.jsonc "$RUN/"
    node chat/notes.js "$NOTES" "$RUN/notes.json"
    cd "$RUN"
    # The database is made once, in Europe. Its number stays out of the repository.
    find_it() { "$WRANGLER" d1 list --json | python3 -c 'import json, sys; print(next((d["uuid"] for d in json.load(sys.stdin) if d["name"] == "about-jose-chat"), ""))'; }
    ID="$(find_it)"
    if [ -z "$ID" ]; then "$WRANGLER" d1 create about-jose-chat --location weur > /dev/null; ID="$(find_it)"; fi
    sed -i '' "s/\"database_id\": \"about-jose-chat\"/\"database_id\": \"$ID\"/" wrangler.jsonc
    "$WRANGLER" d1 execute DB --remote --yes --file schema.sql > /dev/null
    exec "$WRANGLER" deploy ;;
  *) sed -n '2,8p' "$0" | cut -c3-; exit 1 ;;
esac
