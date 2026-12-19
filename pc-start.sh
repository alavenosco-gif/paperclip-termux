#!/data/data/com.termux/files/usr/bin/bash
PGD="$HOME/pgdata"
if ! pg_ctl -D "$PGD" status >/dev/null 2>&1; then
  pg_ctl -D "$PGD" -o "-c listen_addresses=127.0.0.1 -p 5432" -l "$HOME/pg.log" -w start >/dev/null || {
    echo "postgres did not start. Log: $HOME/pg.log"; exit 1; }
fi
command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
echo "starting paperclip on http://127.0.0.1:3100  (Ctrl-C to stop)"
exec proot-distro login debian --bind "$HOME:/hosthome" -- bash -lc 'export DATABASE_URL="postgres://paperclip@127.0.0.1:5432/paperclip" PAPERCLIP_NO_BROWSER=1; cd /root; paperclipai run'
