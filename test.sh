#!/bin/bash
# Acceptance tests for pbsecret. Saves and restores the plain-text clipboard.
set -u
PB=${PB:-$(cd "$(dirname "$0")" && pwd)/pbsecret}
saved=$(pbpaste; printf x)
saved=${saved%x}
trap 'printf "%s" "$saved" | pbcopy' EXIT
tmp=$(mktemp -d)
# A private stash, so the run neither reads nor leaves anything in the real one.
export TMPDIR=$tmp/

# A run with no stash waits for the next copy. Fail fast instead of after 90s.
export PBSECRET_WAIT=5
# Copy $1 once a pbsecret run is waiting, as a person would after the agent asks.
copy_next() {
  (
    q="$TMPDIR"pbsecret-$(id -u)/wait
    for _ in $(seq 60); do
      if ls "$q"/* >/dev/null 2>&1; then sleep 0.3; printf '%s' "$1" | pbcopy; exit; fi
      sleep 0.05
    done
  ) &
}

fails=0
check() { # name expected actual
  if [ "$2" == "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; echo "     want: $2"; echo "     got:  $3"; fails=$((fails+1)); fi
}

# Scenario: Agent uses a copied secret without seeing it
copy_next 'ghp_abc123'
out=$("$PB" TOKEN -- sh -c 'echo got $TOKEN' 2>&1 | grep -v '^pbsecret: copy .* now')
check "masks stdout" "got ***" "$out"
check "clears clipboard" "" "$(pbpaste)"

# stderr is masked too, and stays on stderr
copy_next 'ghp_abc123'
err=$("$PB" TOKEN -- sh -c 'echo "err $TOKEN" >&2' 2>&1 >/dev/null | grep -v '^pbsecret: copy .* now')
check "masks stderr" "err ***" "$err"

# Exit code of the child comes back
copy_next 'x1234'
"$PB" TOKEN -- sh -c 'exit 7' >/dev/null 2>&1
check "propagates exit code" "7" "$?"

# Multi-line secret (PEM-like): every long line is masked
copy_next "$(printf -- '-----BEGIN KEY-----\nAAAABBBBCCCC\n-----END KEY-----\n')"
out=$("$PB" KEY -- sh -c 'printf "%s\n" "$KEY"')
check "masks multi-line" "$(printf '***\n***\n***')" "$out"

# Scenario: A copy made before the run is not taken; the run waits for the next one
printf 'copiedearlier' | pbcopy
copy_next 'copiedafter1'
out=$("$PB" K -- sh -c '[ "$K" = copiedafter1 ] && echo next' 2>/dev/null)
check "takes the next copy, not the earlier one" "next" "$out"

# Nothing copied: the run gives up, and the clipboard is kept
printf 'copiedearlier' | pbcopy
out=$(PBSECRET_WAIT=1 "$PB" TOKEN -- echo should-not-run 2>&1); code=$?
check "timeout exit code" "2" "$code"
check "timeout message" "pbsecret: copy TOKEN now (waiting up to 1s)
pbsecret: nothing copied within 1s; run the command again, then copy TOKEN" "$out"
check "timeout keeps clipboard" "copiedearlier" "$(pbpaste)"
check "timeout leaves no queue entry" "0" "$(ls "$TMPDIR"pbsecret-"$(id -u)"/wait | wc -l | tr -d ' ')"

# Bad variable name is rejected, and the clipboard is kept
printf 'v4lue' | pbcopy
"$PB" 'bad-name' -- true >/dev/null 2>&1
check "rejects bad name" "2" "$?"
check "bad name keeps clipboard" "v4lue" "$(pbpaste)"

# Names that change how commands load are rejected
"$PB" PATH -- true >/dev/null 2>&1
check "rejects PATH" "2" "$?"
"$PB" DYLD_INSERT_LIBRARIES -- true >/dev/null 2>&1
check "rejects DYLD_*" "2" "$?"

# NAME is set only in the child, so it cannot break the masker
copy_next 'ghp_secretvalue'
out=$("$PB" PERL5OPT -- sh -c 'echo "[$PERL5OPT]"' 2>&1 | grep -v '^pbsecret: copy .* now')
check "PERL5OPT stays in child" "[***]" "$out"

# Value too short to mask safely is rejected, and the clipboard is kept
copy_next 'x'
"$PB" K -- echo 'exit max index' >/dev/null 2>&1
check "rejects short value" "2" "$?"
check "short value keeps clipboard" "x" "$(pbpaste)"
copy_next "$(printf '\nab\ncd')"
out=$("$PB" K -- printf 'line1\nab cd\n' 2>/dev/null); code=$?
check "rejects multi-line with no long line" "2" "$code"
check "no output when rejected" "" "$out"

# Missing command stops before the clipboard is cleared
printf 'abcd1234' | pbcopy
"$PB" K -- no-such-cmd-xyz >/dev/null 2>&1
check "missing command exit code" "127" "$?"
check "missing command keeps clipboard" "abcd1234" "$(pbpaste)"

# Background processes that hold the pipes do not block the exit
copy_next 'abcd1234'
start=$(date +%s)
out=$("$PB" K -- sh -c 'sleep 5 & echo done')
elapsed=$(( $(date +%s) - start ))
check "background child output" "done" "$out"
check "does not wait for background child" "yes" "$([ $elapsed -lt 3 ] && echo yes || echo "no (${elapsed}s)")"

# TERM is forwarded to the child
copy_next 'abcd1234'
"$PB" K -- sh -c 'echo $$ > "$0"; exec sleep 30' "$tmp/pid" >/dev/null 2>&1 &
pbpid=$!
sleep 2
kill -TERM $pbpid
wait $pbpid; code=$?
sleep 0.3
check "TERM exit code" "143" "$code"
check "TERM reaches child" "gone" "$(kill -0 "$(cat "$tmp/pid")" 2>/dev/null && echo alive || echo gone)"

# Output without a newline is shown before the command exits
copy_next 'abcd1234'
"$PB" K -- sh -c 'printf "50%%\r"; sleep 2; echo end' > "$tmp/progress" &
p=$!
sleep 2
check "flushes partial line" "50%" "$(tr -d '\r' < "$tmp/progress")"
wait $p

# A secret split across two writes is still masked
copy_next 'ghp_abc123'
out=$("$PB" K -- sh -c 'printf "x ghp_"; sleep 0.5; printf "abc123 y\n"')
check "masks secret split across writes" "x *** y" "$out"

# Scenario: Agent hands a generated secret to the user
out=$(echo s3cr3t | "$PB" --copy)
[[ $out =~ ^copied\ 6\ bytes\ as\ ([0-9a-f]{6})$ ]] && id=${BASH_REMATCH[1]} || id=""
check "copy message has an ID" "yes" "$([ -n "$id" ] && echo yes || echo "no ($out)")"
check "copy clipboard" "s3cr3t" "$(pbpaste)"
types=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); ObjC.deepUnwrap($.NSPasteboard.generalPasteboard.types).join(" ")')
[[ $types == *org.nspasteboard.ConcealedType* ]] && concealed=yes || concealed="no ($types)"
check "copy marks concealed" "yes" "$concealed"

# Stash tests keep their stash under $tmp, not in the real $TMPDIR.
export TMPDIR="$tmp/t/"
mkdir -p "$TMPDIR"
now=$(date +%s)
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
make_jwt() { # exp
  printf '%s.%s.%s' "$(printf '{"alg":"none"}' | b64url)" "$(printf '{"exp":%s}' "$1" | b64url)" "c2lnbmF0dXJlLXh5eg"
}

# Scenario: You stash a secret once and the agent uses it many times
printf 'clipval1' | pbcopy
out=$(printf 'ghp_stashed1\n' | "$PB" --stash TOKEN 2>&1)
[[ $out == "stashed TOKEN: 12 chars, expires "*" (in "[78]h*"m)" ]] && ok=yes || ok="no ($out)"
check "stash prints only metadata" "yes" "$ok"
check "stash from stdin keeps clipboard" "clipval1" "$(pbpaste)"
check "stash file is private" "600" "$(stat -f %Lp "$TMPDIR"pbsecret-"$(id -u)"/TOKEN)"
out=$("$PB" TOKEN -- sh -c 'echo got $TOKEN' 2>&1)
check "run uses stash and masks" "got ***" "$out"
out=$("$PB" TOKEN -- sh -c 'echo again $TOKEN' 2>&1)
check "stash serves a second run" "again ***" "$out"
check "run from stash keeps clipboard" "clipval1" "$(pbpaste)"

# --list shows names and expiry, never values
out=$("$PB" --list 2>&1)
[[ $out == "TOKEN  expires "*" (in "[78]h*"m)" && $out != *ghp_* ]] && ok=yes || ok="no ($out)"
check "list shows name and expiry only" "yes" "$ok"

# --forget removes the stash; the run then falls back to the clipboard
"$PB" --forget TOKEN >/dev/null 2>&1
copy_next 'clipval2'
out=$("$PB" TOKEN -- sh -c 'echo "[$TOKEN]"' 2>&1 | grep -v '^pbsecret: copy .* now')
check "after forget, run uses clipboard" "[***]" "$out"
check "after forget, clipboard is cleared" "" "$(pbpaste)"

# With stdin not a pipe, --stash takes the clipboard and clears it
printf 'fromclip99' | pbcopy
"$PB" --stash CLIP </dev/null >/dev/null 2>&1
check "stash from clipboard clears it" "" "$(pbpaste)"
out=$("$PB" CLIP -- sh -c '[ "$CLIP" = fromclip99 ] && echo same' 2>&1)
check "stash from clipboard holds the value" "same" "$out"

# An expired stash does not fall back to the clipboard, which may hold a secret for something else
printf 'shortlived1' | "$PB" --stash OLD --ttl 1s >/dev/null 2>&1
sleep 2
printf 'otherwork99' | pbcopy
out=$("$PB" OLD -- echo should-not-run 2>&1); code=$?
check "expired stash exit code" "2" "$code"
[[ $out == "pbsecret: stash OLD expired at "* ]] && ok=yes || ok="no ($out)"
check "expired stash message" "yes" "$ok"
check "expired stash keeps clipboard" "otherwork99" "$(pbpaste)"
check "expired stash drops the value" "no" "$(grep -q shortlived1 "$TMPDIR"pbsecret-"$(id -u)"/OLD 2>/dev/null && echo yes || echo no)"
out=$("$PB" OLD -- echo should-not-run 2>&1); code=$?
check "expired stash refuses again" "2" "$code"
"$PB" --forget OLD >/dev/null
copy_next 'otherwork99'
out=$("$PB" OLD -- sh -c 'echo "[$OLD]"' 2>&1 | grep -v '^pbsecret: copy .* now')
check "forget lets the clipboard in" "[***]" "$out"

# --jwt keeps only the JWT and expires at its exp claim
jwt=$(make_jwt $((now + 3600)))
out=$(printf '\xf0\x9f\x93\x8e copied to clipboard\n%s\n' "$jwt" | "$PB" --stash JWT --jwt 2>&1)
[[ $out == "stashed JWT: ${#jwt} chars, expires "*" (in "[01]h*"m)" ]] && ok=yes || ok="no ($out)"
check "jwt stash message" "yes" "$ok"
out=$("$PB" JWT -- sh -c '[ "$JWT" = "$0" ] && echo same' "$jwt" 2>&1)
check "jwt stash holds only the token" "same" "$out"
long=$(make_jwt $((now + 86400)))
out=$(printf '%s' "$long" | "$PB" --stash JWTLONG --jwt 2>&1)
[[ $out == *"(in 2"[34]"h"*"m)" ]] && ok=yes || ok="no ($out)"
check "jwt without --ttl expires at exp" "yes" "$ok"
out=$(printf '%s' "$long" | "$PB" --stash JWTLONG --jwt --ttl 2h 2>&1)
[[ $out == *"(in "[12]"h"*"m)" ]] && ok=yes || ok="no ($out)"
check "jwt with a shorter --ttl uses it" "yes" "$ok"
old=$(make_jwt $((now - 60)))
printf '%s' "$old" | "$PB" --stash JWT2 --jwt >/dev/null 2>&1
check "refuses an expired jwt" "2" "$?"
printf 'no token here' | "$PB" --stash JWT3 --jwt >/dev/null 2>&1
check "refuses --jwt without a jwt" "2" "$?"

# Non-ASCII is refused before the clipboard is cleared
copy_next "$(printf '\xf0\x9f\x93\x8e %s' "$jwt")"
out=$("$PB" K -- echo should-not-run 2>&1); code=$?
check "non-ascii exit code" "2" "$code"
[[ $out == *"non-ASCII"*"--jwt"* ]] && ok=yes || ok="no ($out)"
check "non-ascii message suggests --jwt" "yes" "$ok"
check "non-ascii keeps clipboard" "1" "$(pbpaste | grep -c "$jwt")"

# Surrounding whitespace is stripped
copy_next '  abcd1234 '
out=$("$PB" K -- sh -c 'echo "[$K]"' 2>&1 | grep -v '^pbsecret: copy .* now')
check "strips surrounding whitespace" "[***]" "$out"

# Bad --ttl is refused
printf 'abcd1234' | "$PB" --stash T --ttl soon >/dev/null 2>&1
check "refuses bad ttl" "2" "$?"

# Scenario: another agent replaces a copied secret before the user pastes it
out=$(printf 'gener4ted' | "$PB" --copy); id=${out##* }
printf 'replaced!' | pbcopy
out=$("$PB" --copy "$id")
check "copy ID message" "put copy $id back on the clipboard" "$out"
check "copy ID restores the value" "gener4ted" "$(pbpaste)"
check "list shows the copy" "yes" "$("$PB" --list | grep -q "^copy $id  expires" && echo yes || echo no)"
"$PB" --copy 000000 >/dev/null 2>&1
check "unknown copy ID" "2" "$?"
out=$(printf 'throwaway1' | "$PB" --copy); fid=${out##* }
check "forget a copy" "forgot copy $fid" "$("$PB" --forget "$fid")"
"$PB" --copy "$fid" >/dev/null 2>&1
check "forgotten copy is gone" "2" "$?"

queue_len() { ls "$TMPDIR"pbsecret-"$(id -u)"/wait 2>/dev/null | wc -l | tr -d ' '; }
until_queue() { for _ in $(seq 60); do [ "$(queue_len)" -ge "$1" ] && return; sleep 0.05; done; }

# Scenario: no agent takes a secret another agent handed to the user
(
  until_queue 1; sleep 0.3
  printf 'handedover1' | "$PB" --copy >/dev/null
  sleep 0.6
  printf 'plaincopy1' | pbcopy
) &
out=$("$PB" K -- sh -c '[ "$K" = plaincopy1 ] && echo plain' 2>/dev/null)
check "skips a copy handed to the user, takes the next plain one" "plain" "$out"

# Scenario: two agents wait at once; each copy goes to one of them, oldest first
"$PB" FIRST -- sh -c 'printf %s "$FIRST" > "$0"' "$tmp/first" 2>/dev/null &
p1=$!
until_queue 1; sleep 0.1
"$PB" SECOND -- sh -c 'printf %s "$SECOND" > "$0"' "$tmp/second" 2>/dev/null &
p2=$!
until_queue 2; sleep 0.3
printf 'forfirst01' | pbcopy
sleep 1
printf 'forsecond2' | pbcopy
wait $p1 $p2
check "oldest waiter gets the first copy" "forfirst01" "$(cat "$tmp/first" 2>/dev/null)"
check "next waiter gets the second copy" "forsecond2" "$(cat "$tmp/second" 2>/dev/null)"

# A copy goes to one waiter only, even when that waiter refuses it and leaves it on the clipboard
rm -f "$tmp/first" "$tmp/second"
"$PB" FIRST -- true 2>/dev/null &
p1=$!
until_queue 1; sleep 0.1
"$PB" SECOND -- sh -c 'printf %s "$SECOND" > "$0"' "$tmp/second" 2>/dev/null &
p2=$!
until_queue 2; sleep 0.3
printf 'ab' | pbcopy
wait $p1; code=$?
check "first waiter refuses the short copy" "2" "$code"
sleep 0.6
check "second waiter did not take it" "waiting" "$(kill -0 $p2 2>/dev/null && echo waiting || echo "exited")"
printf 'forsecond2' | pbcopy
wait $p2
check "second waiter gets the next copy" "forsecond2" "$(cat "$tmp/second" 2>/dev/null)"

# Scenario: --install links the script and the skill for each agent that is set up
h="$tmp/home"; mkdir -p "$h/.claude"
repo=$(cd "$(dirname "$PB")" && pwd -P)
inst() { env -u CLAUDE_CONFIG_DIR -u CODEX_HOME HOME="$h" PATH="$h/.local/bin:$PATH" "$PB" --install; }
inst >/dev/null; code=$?
check "install exit code" "0" "$code"
check "install links script" "$repo/pbsecret" "$(readlink "$h/.local/bin/pbsecret")"
check "install links claude skill" "$repo/skills/pbsecret" "$(readlink "$h/.claude/skills/pbsecret")"
check "install skips missing codex" "no" "$([ -e "$h/.codex" ] && echo yes || echo no)"
inst >/dev/null
check "install runs twice" "0" "$?"
rm "$h/.local/bin/pbsecret"; echo keep > "$h/.local/bin/pbsecret"
inst >/dev/null 2>&1
check "install keeps a real file" "2" "$?"
check "install did not overwrite" "keep" "$(cat "$h/.local/bin/pbsecret")"

rm -rf "$tmp"
echo "--- $fails failure(s)"
exit $fails
