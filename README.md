# pbsecret

Pipe secrets to your coding agent without them ending up in the transcript.

```sh
# You copy a token. The agent runs:
pbsecret GITHUB_TOKEN -- gh api user
# The command gets $GITHUB_TOKEN. The output shows *** instead. The clipboard is cleared.

# The agent hands a secret back to you:
openssl rand -hex 20 | pbsecret --copy

# One secret, many commands: stash it once (expires in 8h).
gh auth token | pbsecret --stash GITHUB_TOKEN
```

`pbsecret --list` shows what is stashed. `pbsecret --forget NAME` deletes it.

## Install

```sh
git clone https://github.com/dylangroos/pbsecret.git
./pbsecret/pbsecret --install
```

This links `pbsecret` into `~/.local/bin` and adds the [pbsecret skill](skills/pbsecret/SKILL.md) to Claude Code and Codex, so your agent knows when and how to use it. `git pull` updates both. macOS only.

Other agents: point them at [`skills/pbsecret/SKILL.md`](skills/pbsecret/SKILL.md).

## Limits

This stops accidental leaks, not a hostile agent. Anything that can run `pbpaste` or read your files can read the secret. Masking catches exact matches only.
