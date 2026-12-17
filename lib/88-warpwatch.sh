# ─────────────────────────────────────────────────────────────
#  Сторож WARP (warp-cli в режиме прокси)
#  Бывает, что Cloudflare перестаёт отвечать на UDP-туннель (MASQUE):
#  warp-svc уходит в «Unable: HappyEyeballsFailed» и сам не возвращается,
#  потому что повторяет попытки с того же UDP-порта источника. Помогает
#  переподключение: новый сокет — новый порт. Сторож раз в минуту смотрит
#  статус и пробует выйти в интернет через SOCKS warp-cli; если плохо дольше
#  WATCH_GRACE секунд — переподключает, каждую третью попытку подряд
#  перезапускает warp-svc. Xray и ноду не трогает.
#  Ночная чистка памяти (--mem, cron раз в час): warp-svc со временем
#  раздувается (сотни МБ за несколько дней). Если в MEM_HOUR по Москве он
#  занимает больше MEM_LIMIT_MB (память + swap), сторож перезапускает его.
#  Настройки: /etc/fixerror-node/warp-watchdog.conf (MEM_LIMIT_MB, MEM_HOUR).
#  Выключить на время: touch /etc/fixerror-node/warp-watchdog.off
# ─────────────────────────────────────────────────────────────

WARPWATCH_BIN="/usr/local/sbin/warp-watchdog"
WARPWATCH_CRON="/etc/cron.d/warp-watchdog"

warpwatch_script() {
    cat <<EOF
#!/bin/bash
# fixerror-node: сторож WARP (cron $WARPWATCH_CRON). Журнал: journalctl -t warp-watchdog
# Выключить на время: touch /etc/fixerror-node/warp-watchdog.off
set -u
WARP_PORT="$WARP_PORT"
EOF
    cat <<'EOF'
GRACE=${WATCH_GRACE:-120}          # сколько секунд терпеть сбой до переподключения
COOLDOWN=${WATCH_COOLDOWN:-240}    # не чаще одного переподключения за столько секунд
STATE_DIR=${WATCH_STATE_DIR:-/run/warp-watchdog}
OFF_FILE=${WATCH_OFF_FILE:-/etc/fixerror-node/warp-watchdog.off}
CONF_FILE=${WATCH_CONF_FILE:-/etc/fixerror-node/warp-watchdog.conf}
MEM_LIMIT_MB=400                   # порог памяти warp-svc (RSS + swap), МБ
MEM_HOUR=04                        # час ночной проверки, по Москве
# shellcheck disable=SC1090
[ -r "$CONF_FILE" ] && . "$CONF_FILE"
URL="https://www.cloudflare.com/cdn-cgi/trace"

log() { logger -t warp-watchdog -- "$*" 2>/dev/null || true; echo "$*"; }

command -v warp-cli >/dev/null 2>&1 || exit 0
[ -e "$OFF_FILE" ] && exit 0
mkdir -p "$STATE_DIR" || exit 0
exec 9>"$STATE_DIR/lock"
if [ "${1:-}" = "--mem" ]; then
    flock -w 90 9 || exit 0        # дождаться минутной проверки, если она идёт
else
    flock -n 9 || exit 0
fi

wc_() { timeout 20 warp-cli --accept-tos "$@" 2>/dev/null; }

# Только режим прокси. В обычном режиме connect заворачивает весь трафик
# сервера в туннель, и сервер пропадает из сети — такое сторож не трогает.
settings=$(wc_ settings) || exit 0
printf '%s\n' "$settings" | grep -qiE 'mode:.*proxy' || exit 0

# Ночная чистка памяти: раз в сутки, только если warp-svc раздулся.
if [ "${1:-}" = "--mem" ]; then
    [ $(( 10#$(TZ=Europe/Moscow date +%H) )) -eq $(( 10#${MEM_HOUR} )) ] || [ -n "${MEM_ANY_HOUR:-}" ] || exit 0
    pid=$(systemctl show -p MainPID --value warp-svc 2>/dev/null)
    [ -n "$pid" ] && [ "$pid" != 0 ] && [ -r "/proc/$pid/status" ] || exit 0
    kb=$(awk '/^(VmRSS|VmSwap):/ {s += $2} END {print s + 0}' "/proc/$pid/status")
    mb=$(( kb / 1024 ))
    if [ "$mb" -le "$MEM_LIMIT_MB" ]; then
        log "память warp-svc ${mb} МБ (порог ${MEM_LIMIT_MB}) — не трогаю"
        exit 0
    fi
    log "память warp-svc ${mb} МБ больше порога ${MEM_LIMIT_MB}: плановый перезапуск warp-svc"
    systemctl restart warp-svc 2>/dev/null
    sleep 5
    wc_ connect >/dev/null
    echo "$(date +%s)" > "$STATE_DIR/last_fix"
    ok=0
    for i in 1 2 3 4 5 6; do
        sleep 5
        if curl -fsS --max-time 10 --socks5-hostname "127.0.0.1:$WARP_PORT" "$URL" 2>/dev/null | grep -qE '^warp=(on|plus)$'; then
            ok=1; break
        fi
    done
    pid=$(systemctl show -p MainPID --value warp-svc 2>/dev/null)
    after=$(awk '/^(VmRSS|VmSwap):/ {s += $2} END {print int(s / 1024)}' "/proc/$pid/status" 2>/dev/null)
    if [ "$ok" = 1 ]; then
        log "после перезапуска WARP работает, память warp-svc ${after:-?} МБ"
    else
        log "после перезапуска WARP пока не работает — дальше чинит минутная проверка"
    fi
    exit 0
fi

status=$(wc_ status | head -1 | sed 's/^Status update: *//')
healthy=0
if [ "$status" = "Connected" ]; then
    for i in 1 2; do
        if curl -fsS --max-time 10 --socks5-hostname "127.0.0.1:$WARP_PORT" "$URL" 2>/dev/null | grep -qE '^warp=(on|plus)$'; then
            healthy=1; break
        fi
        [ "$i" = 1 ] && sleep 3
    done
fi

now=$(date +%s)
if [ "$healthy" = 1 ]; then
    if [ -f "$STATE_DIR/bad_since" ]; then
        log "WARP снова работает (сбой с $(date -d @"$(cat "$STATE_DIR/bad_since")" '+%F %T %Z'))"
        rm -f "$STATE_DIR/bad_since" "$STATE_DIR/attempts"
    fi
    exit 0
fi

[ -f "$STATE_DIR/bad_since" ] || { echo "$now" > "$STATE_DIR/bad_since"; log "WARP не работает (статус: ${status:-нет ответа}), жду ${GRACE} с"; }
since=$(cat "$STATE_DIR/bad_since" 2>/dev/null || echo "$now")
[ $(( now - since )) -ge "$GRACE" ] || exit 0
last=$(cat "$STATE_DIR/last_fix" 2>/dev/null || echo 0)
[ $(( now - last )) -ge "$COOLDOWN" ] || exit 0

attempts=$(( $(cat "$STATE_DIR/attempts" 2>/dev/null || echo 0) + 1 ))
echo "$attempts" > "$STATE_DIR/attempts"
echo "$now" > "$STATE_DIR/last_fix"
if [ $(( attempts % 3 )) -eq 0 ]; then
    log "WARP не работает $(( now - since )) с (статус: ${status:-нет ответа}), попытка $attempts: перезапуск warp-svc"
    systemctl restart warp-svc 2>/dev/null
    sleep 5
    wc_ connect >/dev/null
else
    log "WARP не работает $(( now - since )) с (статус: ${status:-нет ответа}), попытка $attempts: переподключение"
    wc_ disconnect >/dev/null
    sleep 3
    wc_ connect >/dev/null
fi
sleep 10
log "после попытки $attempts статус: $(wc_ status | head -1 | sed 's/^Status update: *//')"
exit 0
EOF
}

comp_warpwatch() {
    echo ">>> Сторож WARP (переподключение warp-cli при сбое, ночная чистка памяти)..."
    if ! command -v warp-cli >/dev/null 2>&1; then
        echo "  warp-cli не установлен — сторожить нечего. Пропускаю."
        return 0
    fi
    warpwatch_script > "$WARPWATCH_BIN.tmp" && chmod 755 "$WARPWATCH_BIN.tmp" && mv "$WARPWATCH_BIN.tmp" "$WARPWATCH_BIN" \
        || { echo "  [СБОЙ] не удалось записать $WARPWATCH_BIN"; return 1; }
    cat > "$WARPWATCH_CRON" <<EOF
# fixerror-node: сторож WARP — переподключает warp-cli, если он не работает дольше 2 минут
* * * * * root $WARPWATCH_BIN >/dev/null 2>&1
# раз в час: в 04 ч по Москве перезапускает warp-svc, если он занял больше 400 МБ (память + swap)
7 * * * * root $WARPWATCH_BIN --mem >/dev/null 2>&1
EOF
    chmod 644 "$WARPWATCH_CRON"
    "$WARPWATCH_BIN" >/dev/null 2>&1 || true
    echo "  стоит: $WARPWATCH_BIN, cron $WARPWATCH_CRON; журнал: journalctl -t warp-watchdog"
    return 0
}
