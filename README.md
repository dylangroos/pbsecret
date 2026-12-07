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
ln -s "$PWD/pbsecret/pbsecret" ~/.local/bin/pbsecret
```

macOS only.

## Tell your agent

Add to `~/.claude/CLAUDE.md` or `AGENTS.md`:

```markdown
# Secrets
- Never ask me to paste a secret into chat, and never print one. When a command needs a secret, ask me to copy it, then run `pbsecret NAME -- <cmd>`.
- For many commands, ask me to run `! <cmd that prints it> | pbsecret --stash NAME`, then use `pbsecret NAME -- <cmd>`.
- To hand me a secret, run `<cmd> | pbsecret --copy` and tell me it is on my clipboard.
```

## Limits

This stops accidental leaks, not a hostile agent. Anything that can run `pbpaste` or read your files can read the secret. Masking catches exact matches only.
