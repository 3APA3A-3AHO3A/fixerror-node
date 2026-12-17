# ─────────────────────────────────────────────────────────────
#  Чистка мёртвых FIN-WAIT-2
#  Когда Xray закрывает соединение со своей стороны (например, Reality
#  отклонил рукопожатие и отдал его заглушке), сокет переходит в FIN-WAIT-2
#  и ждёт, пока клиент закроет свою половину. Если клиент пропал молча
#  (обрыв сети, ТСПУ режет пакеты), этого не случится никогда: ядро чистит
#  FIN-WAIT-2 через tcp_fin_timeout только у сокетов, которые никто не держит,
#  а эти держит Xray. Одно сломанное устройство за пару часов набивает
#  тысячи таких сокетов (было 6400 от одного IP).
#
#  Раз в 10 минут cron сбрасывает только FIN-WAIT-2, по которым больше
#  FINWAIT_IDLE секунд не пришло ни байта. Нода в них уже ничего не шлёт,
#  ESTAB и CLOSE-WAIT не трогаются, так что клиентов это не обрывает.
#  Выключить на время: touch /etc/fixerror-node/finwait-reaper.off
# ─────────────────────────────────────────────────────────────

FINWAIT_BIN="/usr/local/sbin/finwait-reaper"
FINWAIT_CRON="/etc/cron.d/finwait-reaper"

finwait_script() {
    cat <<'EOF'
#!/bin/bash
# fixerror-node: чистка мёртвых FIN-WAIT-2 (cron /etc/cron.d/finwait-reaper).
# Журнал: journalctl -t finwait-reaper
# Выключить на время: touch /etc/fixerror-node/finwait-reaper.off
# Посмотреть, что было бы сброшено, ничего не меняя: finwait-reaper --dry
set -u
IDLE=${FINWAIT_IDLE:-600}          # секунд без входящих данных, после которых сокет считается мёртвым
OFF_FILE=${FINWAIT_OFF_FILE:-/etc/fixerror-node/finwait-reaper.off}
BATCH=100                          # сокетов на один вызов ss -K
DRY=0; [ "${1:-}" = "--dry" ] && DRY=1

log() { logger -t finwait-reaper -- "$*" 2>/dev/null || true; echo "$*"; }

[ -e "$OFF_FILE" ] && [ "$DRY" = 0 ] && exit 0
exec 9>/run/finwait-reaper.lock
flock -n 9 || exit 0

# ss -tin: строка сокета (Recv-Q Send-Q Local Peer), под ней строка с tcp_info.
# Берём пары «локальный адрес / адрес клиента», у которых lastrcv больше IDLE.
# Нет lastrcv — не трогаем.
list=$(ss -Htin state fin-wait-2 2>/dev/null | awk -v idle_ms=$(( IDLE * 1000 )) '
    /^[0-9]/ { l=$3; p=$4; next }
    l != "" {
        if (match($0, /lastrcv:[0-9]+/)) {
            v = substr($0, RSTART + 8, RLENGTH - 8) + 0
            if (v > idle_ms) print l, p
        }
        l = ""
    }')
[ -n "$list" ] || { [ "$DRY" = 1 ] && echo "мёртвых FIN-WAIT-2 нет"; exit 0; }

total=$(printf '%s\n' "$list" | wc -l)
top=$(printf '%s\n' "$list" | awk '{p=$2; sub(/:[0-9]+$/, "", p); c[p]++} END {for (k in c) print c[k], k}' | sort -rn | head -3 | awk '{printf "%s%s×%s", (NR>1?", ":""), $2, $1}')
if [ "$DRY" = 1 ]; then
    echo "сбросил бы $total FIN-WAIT-2 старше ${IDLE} с; больше всего: $top"
    exit 0
fi

killed=0
expr=""; n=0
flush() {
    [ -n "$expr" ] || return 0
    ss -K state fin-wait-2 "$expr" >/dev/null 2>&1 && killed=$(( killed + n ))
    expr=""; n=0
}
while read -r l p; do
    part="( src $l and dst $p )"
    if [ -z "$expr" ]; then expr="$part"; else expr="$expr or $part"; fi
    n=$(( n + 1 ))
    [ "$n" -ge "$BATCH" ] && flush
done <<< "$list"
flush

left=$(ss -Htan state fin-wait-2 2>/dev/null | wc -l)
log "сброшено мёртвых FIN-WAIT-2: $total (без данных от клиента больше ${IDLE} с); больше всего: $top; осталось FIN-WAIT-2: $left"
exit 0
EOF
}

comp_finwait() {
    echo ">>> Чистка мёртвых FIN-WAIT-2 (сокеты, брошенные клиентами)..."
    finwait_script > "$FINWAIT_BIN.tmp" && chmod 755 "$FINWAIT_BIN.tmp" && mv "$FINWAIT_BIN.tmp" "$FINWAIT_BIN" \
        || { echo "  [СБОЙ] не удалось записать $FINWAIT_BIN"; return 1; }
    cat > "$FINWAIT_CRON" <<EOF
# fixerror-node: сброс FIN-WAIT-2, по которым клиент молчит больше 10 минут
*/10 * * * * root $FINWAIT_BIN >/dev/null 2>&1
EOF
    chmod 644 "$FINWAIT_CRON"
    echo "  стоит: $FINWAIT_BIN, cron $FINWAIT_CRON (раз в 10 минут); журнал: journalctl -t finwait-reaper"
    echo "  сейчас: $("$FINWAIT_BIN" --dry 2>/dev/null || echo 'проверить не удалось')"
    return 0
}
