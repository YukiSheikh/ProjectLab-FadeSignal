#!/bin/zsh
# Simple line-by-line chat with the FadeSignal Assistant agent.
# Usage: ./scripts/chat.sh      (type a question, press Enter; type "exit" to quit)
export PATH="$HOME/.local/node/bin:$PATH"
AGENT=FadeSignal_Assistant
ORG=${SF_ORG:-fadesignal}

echo "Starting a session with the FadeSignal Assistant..."
SID=$(sf agent preview start --api-name $AGENT -o $ORG --json 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['result']['sessionId'])")
if [[ -z "$SID" ]]; then echo "Could not start a session. Check: sf org list"; exit 1; fi
trap 'sf agent preview end --api-name $AGENT --session-id "$SID" -o $ORG >/dev/null 2>&1; echo; echo "Session ended."; exit 0' INT

echo "Ready. Try: Which accounts should I call this week?"
echo "(type exit to quit)"
while true; do
  echo
  printf "You > "
  IFS= read -r q || break
  [[ "$q" == "exit" || "$q" == "quit" ]] && break
  [[ -z "$q" ]] && continue
  echo "Agent is thinking..."
  sf agent preview send --api-name $AGENT --session-id "$SID" -u "$q" -o $ORG --json 2>/dev/null \
    | python3 -c "import json,sys
try:
    r=json.load(sys.stdin)['result']
    print('\nAgent > ' + '\n'.join(m.get('message','') for m in r.get('messages',[])))
except Exception as e:
    print('Agent > (no reply, try again)')"
done
sf agent preview end --api-name $AGENT --session-id "$SID" -o $ORG >/dev/null 2>&1
echo "Session ended."
