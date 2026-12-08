# pbsecret

Pipe secrets to your coding agent without them ending up in the transcript.

```sh
# The agent runs this, then you copy a token:
pbsecret GITHUB_TOKEN -- gh api user
# The command gets $GITHUB_TOKEN. The output shows *** instead. The clipboard is cleared.

# The agent hands a secret back to you:
openssl rand -hex 20 | pbsecret --copy    # "copied 40 bytes as 3b2cb8"

# One secret, many commands: stash it once (expires in 8h).
gh auth token | pbsecret --stash GITHUB_TOKEN
```

`pbsecret --list` shows what is stashed. `pbsecret --forget NAME` deletes it.

Several agents at once? Each one waits its turn for your next copy, and a notification tells you what to copy. If another agent replaces a secret on your clipboard before you paste it, `pbsecret --copy 3b2cb8` puts it back.

## Install

```sh
git clone https://github.com/dylangroos/pbsecret.git
./pbsecret/pbsecret --install
```

This links `pbsecret` into `~/.local/bin` and adds the [pbsecret skill](skills/pbsecret/SKILL.md) to Claude Code and Codex, so your agent knows when and how to use it. `git pull` updates both. macOS only.

Other agents: point them at [`skills/pbsecret/SKILL.md`](skills/pbsecret/SKILL.md).

## Limits

This stops accidental leaks, not a hostile agent. Anything that can run `pbpaste` or read your files can read the secret. Masking catches exact matches only.
