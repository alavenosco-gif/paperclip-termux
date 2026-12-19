# Paperclip on Android through Termux

One command, run in Termux on the phone:

```
curl -fsSL https://raw.githubusercontent.com/alavenosco-gif/paperclip-termux/main/pc-setup.sh -o ~/pc-setup.sh && bash ~/pc-setup.sh
```

If the raw URL serves an older copy (GitHub's raw CDN caches for a few minutes), use:

```
curl -fsSL https://cdn.jsdelivr.net/gh/alavenosco-gif/paperclip-termux@main/pc-setup.sh -o ~/pc-setup.sh && bash ~/pc-setup.sh
```

Check which version you got with `head -2 ~/pc-setup.sh`: it should say `# paperclip-termux v9`. The first line of output reads `== v9 1/4 packages`.

Paperclip is MIT software from github.com/paperclipai/paperclip. It runs at
http://127.0.0.1:3100 on that phone only; nothing is exposed to the network.

## First run, after the installer finishes

1. `bash ~/pc-start.sh`

If that prints `Run: bash ~/pc-setup.sh`, you have an old copy of the start script from
before v9. Replace it with:

```
curl -fsSL https://raw.githubusercontent.com/alavenosco-gif/paperclip-termux/main/pc-start.sh -o ~/pc-start.sh && bash ~/pc-start.sh
```

2. Open http://127.0.0.1:3100 in the phone browser.
3. Finish the first-run wizard: it creates the company and the first agent.
4. Connect one model on that agent (OpenRouter, or a GLM key through a custom gateway,
   or a Gemini key). Free tiers work; agents cannot run without one.
5. Create a task titled `Reply with the single word: ready` and let the agent run it.
   That is Paperclip's own check for a working model backend. If it answers `ready`, the
   UI, database, harness, model and task loop are all alive. If it fails, the run log names
   the reason.

## Why it installs this way

- Termux ships Node 26, which satisfies Paperclip's Node 24.11+ requirement, but that
  binary reports `process.platform = android`. Paperclip's packages declare
  `os: darwin, linux, win32`, so npm refuses them there. The script installs the official
  Node v24.24.0 linux-arm64 build into `/usr/local`, puts it first on PATH, and verifies
  `process.platform` is `linux` before it installs anything.
- Paperclip's embedded database is the `embedded-postgres` npm package: real PostgreSQL
  binaries built for glibc. Android's bionic libc cannot run them. The script uses Termux's
  own `postgresql` package, a native Android build, and points Paperclip at it with
  `DATABASE_URL` on 127.0.0.1:5432.
- `@paperclipai/server` depends on `sharp` 0.35.x for image work, which also ships glibc
  prebuilts only. That is the other reason Paperclip runs inside a Debian `proot-distro`
  container rather than on Termux directly.

## What the script does

1. Installs `postgresql` and `proot-distro`, initialises a cluster in `~/pgdata` owned by
   the Termux user, listens on 127.0.0.1 only, creates the `paperclip` database.
2. Asks proot-distro whether the Debian container exists (`login` probe, then
   `proot-distro list`, read for an installed entry). It never guesses a rootfs path and
   never installs over an existing container. It only installs when proot-distro says the
   container is not there, and it treats "already exists" as success.
3. Inside Debian: apt, a linux Node 24 verified by `process.platform`, a check that the npm
   package names resolve, removal of any earlier global install, then `paperclipai` and
   `opencode-ai`. npm's output is kept at `/root/npm.log` and printed when anything fails.
4. Runs `paperclipai --version` and requires it to exit 0 before it reports success, then
   runs the first-time setup against the Termux database. The last check prints RESULT_OK
   and the script exits 0; nothing writes to `/tmp` in Termux, which has none.

Every step is idempotent: re-running after a failure is safe.

## It will stop

Android kills processes. The wake-lock stops the phone sleeping, but a memory-pressured
device, battery saver, or Termux being swiped away ends the server and nothing restarts it
by itself. Run `bash ~/pc-start.sh` again. The data survives in `~/pgdata`; the process
does not.
