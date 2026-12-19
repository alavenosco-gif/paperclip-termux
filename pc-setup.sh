#!/data/data/com.termux/files/usr/bin/bash
# paperclip-termux v9
set -e
trap 'echo "!! stopped at line $LINENO (exit $?)"' ERR
T="${TMPDIR:-${PREFIX:-$HOME}/tmp}"
[ -d "$T" ] || T="$HOME"
say(){ printf '\n== %s\n' "$*"; }
die(){ printf '\n!! %s\n' "$*"; exit 1; }
say "v9 1/4 packages"
pkg install -y postgresql proot-distro >/dev/null 2>&1 || pkg install -y postgresql proot-distro
command -v initdb >/dev/null 2>&1 || die "postgresql missing: pkg install postgresql"
command -v proot-distro >/dev/null 2>&1 || die "proot-distro missing: pkg install proot-distro"
command -v termux-wake-lock >/dev/null 2>&1 || pkg install -y termux-tools >/dev/null 2>&1 || true
say "2/4 database"
PGD="$HOME/pgdata"
if [ ! -s "$PGD/PG_VERSION" ]; then
  initdb -D "$PGD" -U paperclip --auth=trust --locale=C --encoding=UTF8 >/dev/null || die "initdb failed"
fi
pg_ctl -D "$PGD" status >/dev/null 2>&1 || pg_ctl -D "$PGD" -o "-c listen_addresses=127.0.0.1 -p 5432" -l "$HOME/pg.log" -w start >/dev/null || die "postgres did not start: $HOME/pg.log"
createdb -h 127.0.0.1 -p 5432 -U paperclip paperclip 2>/dev/null || true
say "postgres ready on 127.0.0.1:5432"
say "3/4 debian"
if [ -z "${PREFIX:-}" ]; then
  PREFIX="$(cd "$(dirname "$(command -v proot-distro)")/.." 2>/dev/null && pwd)"
  export PREFIX
fi
echo "PREFIX=$PREFIX"
distro_installed(){
  proot-distro login debian -- true >/dev/null 2>&1 && { echo "debian: login probe succeeded"; return 0; }
  local listout
  listout="$(proot-distro list 2>&1 || true)"
  if printf '%s\n' "$listout" | awk 'tolower($0) ~ /installed/ {f=1; next} f && /^[[:space:]]*$/ {f=0} f' | grep -qiE '(^|[[:space:]*+-])debian([[:space:]]|$)'; then
    echo "debian: listed under installed containers"; return 0
  fi
  if printf '%s\n' "$listout" | grep -qiE '^[[:space:]]*[*+-][[:space:]]*debian[[:space:]]*$'; then
    echo "debian: marked in proot-distro list"; return 0
  fi
  return 1
}
if distro_installed; then
  say "debian already there, skipping the install"
else
  say "installing debian: about 300 MB, 3-10 minutes. do not close termux"
  proot-distro install debian >"$T/pd-install.log" 2>&1 || true
  tail -5 "$T/pd-install.log"
  if ! distro_installed; then
    if grep -qi 'already exists' "$T/pd-install.log"; then
      echo "proot-distro says debian already exists, continuing"
    else
      echo "!! proot-distro install debian did not produce a rootfs; its output above"
      exit 1
    fi
  fi
fi
cat > "$HOME/pc-inner.sh" <<'INNER'
set -e
trap 'echo "!! inner stopped at line $LINENO"' ERR
export DEBIAN_FRONTEND=noninteractive
rm -f /root/pc-inner.ok
echo "== debian packages"
apt-get update -qq || exit 1
apt-get install -y -qq curl ca-certificates xz-utils procps >/dev/null
for b in curl tar xz pgrep; do command -v $b >/dev/null 2>&1 || { echo "missing $b after apt"; exit 1; }; done
echo "== node: must be a linux node, not the Termux one"
node_ok(){
  command -v node >/dev/null 2>&1 || return 1
  [ "$(node -p 'process.platform' 2>/dev/null)" = "linux" ] || return 1
  [ "$(node -v | cut -c2- | cut -d. -f1)" -ge 24 ] || return 1
  return 0
}
if ! node_ok; then
  echo "current node: $(command -v node 2>/dev/null || echo none) platform=$(node -p 'process.platform' 2>/dev/null || echo none) version=$(node -v 2>/dev/null || echo none)"
  echo "installing linux arm64 node into /usr/local"
  cd /root
  curl -fsSLO https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-arm64.tar.xz || { echo "node download failed"; exit 1; }
  tar -xJf node-v24.24.0-linux-arm64.tar.xz -C /usr/local --strip-components=1 || { echo "node extract failed"; exit 1; }
fi
export PATH=/usr/local/bin:$PATH
hash -r
node_ok || { echo "still not a linux node: platform=$(node -p 'process.platform' 2>/dev/null)"; exit 1; }
echo "node $(node -v) at $(command -v node), platform $(node -p 'process.platform'), arch $(node -p 'process.arch')"
command -v npm >/dev/null 2>&1 || { echo "npm missing"; exit 1; }
echo "== package names"
for p in paperclipai opencode-ai; do
  npm view $p version >/root/npm-check.log 2>&1 || { echo "npm cannot see $p"; tail -5 /root/npm-check.log; exit 1; }
done
echo "== clearing any earlier global install"
npm rm -g paperclipai opencode-ai >/dev/null 2>&1 || true
rm -rf /usr/local/lib/node_modules/paperclipai /usr/local/lib/node_modules/opencode-ai /usr/local/lib/node_modules/@paperclipai 2>/dev/null || true
rm -f /usr/local/bin/paperclipai /usr/local/bin/opencode 2>/dev/null || true
echo "== installing paperclip, 5-15 min, log /root/npm.log"
if ! npm i -g paperclipai@latest opencode-ai --no-fund --no-audit >/root/npm.log 2>&1; then
  echo "!! npm install failed, last lines:"; tail -25 /root/npm.log; exit 1
fi
command -v paperclipai >/dev/null 2>&1 || { echo "paperclipai not on PATH"; tail -10 /root/npm.log; exit 1; }
echo "== running paperclipai"
if ! paperclipai --version >/root/pc-version.log 2>&1; then echo "!! paperclipai is installed but will not run:"; tail -15 /root/pc-version.log; exit 1; fi
cat /root/pc-version.log
command -v opencode >/dev/null 2>&1 || echo "note: opencode not on PATH yet"
export PAPERCLIP_NO_BROWSER=1
export DATABASE_URL="postgres://paperclip@127.0.0.1:5432/paperclip"
if [ ! -f /root/.paperclip/instances/default/config.json ]; then
  echo "== first run setup, about a minute"
  ( paperclipai onboard --yes --no-install-service >/root/onboard.log 2>&1 & )
  i=0
  while [ $i -lt 90 ]; do
    curl -sf -m 2 http://127.0.0.1:3100/api/health >/dev/null 2>&1 && break
    sleep 2; i=$((i+1))
  done
  sleep 2
  pgrep -f paperclipai >/dev/null 2>&1 && pkill -f paperclipai || true
  tail -8 /root/onboard.log 2>/dev/null || true
fi
touch /root/pc-inner.ok
echo "== installed"
INNER
cat > "$HOME/pc-start.sh" <<'START'
#!/data/data/com.termux/files/usr/bin/bash
PGD="$HOME/pgdata"
if ! pg_ctl -D "$PGD" status >/dev/null 2>&1; then
  pg_ctl -D "$PGD" -o "-c listen_addresses=127.0.0.1 -p 5432" -l "$HOME/pg.log" -w start >/dev/null || {
    echo "postgres did not start. Log: $HOME/pg.log"; exit 1; }
fi
command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
echo "starting paperclip on http://127.0.0.1:3100  (Ctrl-C to stop)"
exec proot-distro login debian --bind "$HOME:/hosthome" -- bash -lc 'export DATABASE_URL="postgres://paperclip@127.0.0.1:5432/paperclip" PAPERCLIP_NO_BROWSER=1; cd /root; paperclipai run'
START
chmod +x "$HOME/pc-start.sh"
say "4/4 paperclip in debian: 10-20 min, about 2 GB"
proot-distro login debian --bind "$HOME:/hosthome" -- bash /hosthome/pc-inner.sh || true
say "result"
res="$(proot-distro login debian -- bash -lc 'if [ -f /root/pc-inner.ok ]; then echo RESULT_OK; else echo RESULT_FAILED; tail -30 /root/npm.log 2>/dev/null; tail -15 /root/npm-check.log 2>/dev/null; tail -15 /root/onboard.log 2>/dev/null; fi' 2>&1 || true)"
printf '%s\n' "$res"
case "$res" in
  *RESULT_OK*)
    say "installed. start it with: bash ~/pc-start.sh"
    say "then open http://127.0.0.1:3100"
    exit 0;;
  *)
    printf '\n!! the debian step did not finish; its own words are above\n'
    exit 1;;
esac
