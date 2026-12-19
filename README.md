# Paperclip on Android through Termux

One command, run in Termux on the phone:

```
curl -fsSL https://raw.githubusercontent.com/alavenosco-gif/paperclip-termux/main/pc-setup.sh -o ~/pc-setup.sh && bash ~/pc-setup.sh
```

Run it from Termux, not from a desktop terminal. The first line of output is
`== v5 1/4 packages`; when it gets to Node it prints the node path, platform and version,
and it must say `platform linux`. If it says `platform android`, the Termux node is being
used instead of the Linux one and npm will refuse every package that declares an OS.

Paperclip is MIT software from github.com/paperclipai/paperclip. It runs at
http://127.0.0.1:3100 on that phone only; nothing is exposed to the network.

## Why it installs this way

- Termux ships Node 26, which satisfies Paperclip's Node 24.11+ requirement, but that
  binary reports `process.platform = android`. Paperclip's packages declare
  `os: darwin, linux, win32`, so npm refuses them there. The script therefore installs the
  official Node v24.24.0 linux-arm64 build into `/usr/local` and puts it first on PATH.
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
2. Installs Debian with `proot-distro` if it is not already there (about 300 MB, 3-10
   minutes) and says so before it starts.
3. Inside Debian: apt, a linux Node 24 verified by `process.platform`, a check that the
   npm package names resolve, removal of any earlier global install, then
   `paperclipai` and `opencode-ai`. npm's output is kept at `/root/npm.log` and printed
   when anything fails.
4. Runs `paperclipai --version` and requires it to exit 0 before it reports success, then
   runs the first-time setup against the Termux database.

Every step is idempotent: re-running after a failure is safe.

## Running it

```
bash ~/pc-start.sh
```

That takes the Termux wake-lock, starts PostgreSQL if needed, and runs Paperclip in the
foreground. Then open http://127.0.0.1:3100.

## It will stop

Android kills processes. The wake-lock stops the phone sleeping, but a memory-pressured
device, battery saver, or Termux being swiped away ends the server and nothing restarts it
by itself. Run `bash ~/pc-start.sh` again. The data survives in `~/pgdata`; the process
does not.
