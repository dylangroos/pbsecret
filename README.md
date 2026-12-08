# pbsecret

Pipe secrets to your coding agent without them ending up in the transcript.

```sh
# You copy a token. The agent runs:
pbsecret GITHUB_TOKEN -- gh api user
# The command gets $GITHUB_TOKEN. The output shows *** instead. The clipboard is cleared.

# The agent hands a secret back to you:
openssl rand -hex 20 | pbsecret --copy    # "copied 40 bytes as 3b2cb8"

# One secret, many commands: stash it once (expires in 8h).
gh auth token | pbsecret --stash GITHUB_TOKEN
```

`pbsecret --list` shows what is stashed. `pbsecret --forget NAME` deletes it.

Several agents at once? If another agent replaces a secret on your clipboard before you paste it, `pbsecret --copy 3b2cb8` puts it back. No agent reads a secret that was handed to you, and an expired stash never falls back to whatever is on the clipboard.

## Install

```sh
git clone https://github.com/dylangroos/pbsecret.git
./pbsecret/pbsecret --install
```

This links `pbsecret` into `~/.local/bin` and adds the [pbsecret skill](skills/pbsecret/SKILL.md) to Claude Code and Codex, so your agent knows when and how to use it. `git pull` updates both. macOS only.

Other agents: point them at [`skills/pbsecret/SKILL.md`](skills/pbsecret/SKILL.md).

## Limits

This stops accidental leaks, not a hostile agent. Anything that can run `pbpaste` or read your files can read the secret. Masking catches exact matches only.
