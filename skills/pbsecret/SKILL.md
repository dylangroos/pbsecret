---
name: pbsecret
description: Use whenever a command needs a secret (API key, token, password, private key, credentials file), whenever the user offers to paste one, and whenever you generate a secret the user must keep. pbsecret moves the value between the user's clipboard and one command, so it never appears in the conversation.
---

# pbsecret

A secret must never appear in this conversation: not in a message, not on a command line, not in a file you read, not in command output. `pbsecret` keeps it out.

## Use a secret in a command

1. Never ask the user to paste a secret into chat. If they paste one anyway, tell them to rotate it.
2. Ask the user to copy the secret to their clipboard. Say which secret you need.
3. Run the command through pbsecret:

   ```sh
   pbsecret GITHUB_TOKEN -- gh api user
   ```

   pbsecret sets `$GITHUB_TOKEN` for that one command, prints `***` wherever the value appears in its output, and clears the clipboard.

`$NAME` exists only inside the command, not in your shell. Your shell expands `"$NAME"` on the pbsecret line itself to an empty string. When the command needs `$NAME` in its arguments, wrap it in `sh -c` with single quotes:

```sh
pbsecret API_KEY -- sh -c 'curl -s -H "Authorization: Bearer $API_KEY" https://api.example.com/me'
```

A clipboard value works once. Use one secret per call.

## Use one secret for many commands

Ask the user to stash it once. In Claude Code they prefix the command with `!` so it runs in this session:

```sh
! gh auth token | pbsecret --stash GITHUB_TOKEN      # from a command
! pbsecret --stash GITHUB_TOKEN                      # from the clipboard
! <cmd that prints a JWT> | pbsecret --stash API_TOKEN --jwt   # keeps only the JWT, expires at its exp
```

Then run `pbsecret NAME -- <cmd>` as often as you need. A stash expires after 8 hours (`--ttl 30m` changes that).

- `pbsecret --list` shows stashed names and expiry times, never values.
- `pbsecret --forget NAME` deletes a stash.

## Give the user a secret you generated

Pipe it straight into pbsecret. Never print it first.

```sh
openssl rand -hex 32 | pbsecret --copy      # prints "copied 64 bytes as 3b2cb8"
```

Then tell the user it is on their clipboard, and give them the ID. If another agent replaces the clipboard before they paste, `pbsecret --copy 3b2cb8` puts it back. A copy lasts 8 hours. Once the user has pasted it, run `pbsecret --forget 3b2cb8` to delete the copy.

## Rules for the output

- `***` is the mask. Do not try to recover the value.
- Masking catches exact matches only. Never base64-encode, truncate, split or write the secret to a file you or the user then read.
- Do not run commands that dump the environment (`env`, `printenv`, `set`) inside pbsecret.

## When pbsecret refuses

These checks run before pbsecret clears the clipboard, so the user does not need to copy again unless the message says so.

| Message | Do |
|---|---|
| `clipboard is empty` | Ask the user to copy the secret. |
| `too short to mask` | The value has no line of 4+ characters. Ask the user to check what they copied. |
| `non-ASCII or control characters` | The user copied extra text. Ask them to copy only the secret. For a JWT, use `--stash NAME --jwt`. |
| `invalid variable name` / `refusing to set` | Pick another name. `PATH`, `IFS`, `DYLD_*` and `LD_*` are not allowed. |
| `no JWT`, `more than one JWT`, `no exp claim`, `expired` | Ask the user for a fresh token, or drop `--jwt`. |
| `the clipboard holds copy …` | The clipboard still holds a secret handed to the user. Ask them to copy the secret this command needs. |
| `stash NAME expired` | Ask the user to stash it again. Do not run `--forget` yourself to make pbsecret read the clipboard. |
| `command not found` (exit 127) | Fix the command. |
| `pbsecret: command not found` | pbsecret is not installed. Tell the user: `git clone https://github.com/dylangroos/pbsecret.git && ./pbsecret/pbsecret --install`. |
