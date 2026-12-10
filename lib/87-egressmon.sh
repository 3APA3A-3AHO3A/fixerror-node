# ─────────────────────────────────────────────────────────────
#  Проверка выходов ноды для мониторинга (remnawave-monitoring)
#  Раз в минуту cron ходит в интернет через каждый локальный выход Xray —
#  интерфейс warp (warp-native), SOCKS warp-cli (WARP_PORT), SOCKS Psiphon
#  (PSIPHON_PORT) — и кладёт результат в текстовый сборщик node_exporter:
#  работает ли, IP и страна выхода, через Cloudflare ли (warp=on), задержка.
#  Мониторинг шлёт алерт «Выход не работает на ноде: warpcli».
#  Выходы, которых на ноде нет, не проверяются и в метриках не появляются.
#  Заодно — память (RSS) и время запуска Xray ноды: алерты «Память на ноде
#  быстро тает» и «Xray на ноде перезапускается».
# ─────────────────────────────────────────────────────────────

EGRESSMON_BIN="/usr/local/sbin/rwmon-egress"
EGRESSMON_CRON="/etc/cron.d/rwmon-egress"

egressmon_script() {
    # Порты подставляются при установке; всё остальное скрипт узнаёт сам на каждом запуске
    cat <<EOF
#!/bin/bash
# fixerror-node: проверка выходов ноды для мониторинга (cron $EGRESSMON_CRON).
# Метрики — в $GEODATA_PROM_DIR/rwmon-egress.prom (текстовый сборщик node_exporter).
# Запуск руками ничего не меняет: rwmon-egress && cat $GEODATA_PROM_DIR/rwmon-egress.prom
set -u
WARP_PORT="$WARP_PORT"
PSIPHON_PORT="$PSIPHON_PORT"
DIR="$GEODATA_PROM_DIR"
EOF
    cat <<'EOF'
URL="https://www.cloudflare.com/cdn-cgi/trace"
TRIES=2                     # одна случайная неудача — ещё не сбой
TIMEOUT=10
[ -d "$DIR" ] || exit 0
TMP=$(mktemp -d) || exit 0
trap 'rm -rf "$TMP"' EXIT

# Адрес, на котором слушает порт: 127.0.0.1, шлюз docker0 и т.п.; пусто — не слушает
listen_addr() {
    local a
    a=$(ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -E ":$1\$" | head -1)
    [ -n "$a" ] || return 1
    a="${a%:*}"; a="${a#[}"; a="${a%]}"
    case "$a" in ''|'*'|0.0.0.0|::) a=127.0.0.1 ;; esac
    echo "$a"
}

# probe <имя> <аргументы curl>: пишет метрики в $TMP/<имя>
probe() {
    local name=$1 i t0 t1 body ip loc warp up=0 lat=0
    shift
    for i in $(seq 1 $TRIES); do
        t0=$(date +%s%N)
        body=$(curl -fsS --max-time $TIMEOUT "$@" "$URL" 2>/dev/null)
        t1=$(date +%s%N)
        ip=$(printf '%s\n' "$body" | sed -n 's/^ip=//p' | head -1)
        if [ -n "$ip" ]; then up=1; break; fi
        [ "$i" -lt $TRIES ] && sleep 3
    done
    {
        echo "rwmon_egress_up{egress=\"$name\"} $up"
        if [ "$up" = 1 ]; then
            loc=$(printf '%s\n' "$body" | sed -n 's/^loc=//p' | head -1 | tr -cd 'A-Za-z')
            warp=$(printf '%s\n' "$body" | sed -n 's/^warp=//p' | head -1)
            lat=$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.3f", (b - a) / 1e9 }')
            ip=$(printf '%s' "$ip" | tr -cd '0-9a-fA-F.:')
            echo "rwmon_egress_latency_seconds{egress=\"$name\"} $lat"
            echo "rwmon_egress_cloudflare_warp{egress=\"$name\"} $([ "$warp" = on ] || [ "$warp" = plus ] && echo 1 || echo 0)"
            echo "rwmon_egress_exit_info{egress=\"$name\",ip=\"$ip\",country=\"$loc\"} 1"
        fi
    } > "$TMP/$name"
}

# Без выхода — напрямую: чтобы отличать «выход сломан» от «у ноды нет интернета»
probe direct &
if ip link show warp >/dev/null 2>&1; then probe warp --interface warp & fi
if a=$(listen_addr "$WARP_PORT"); then probe warpcli --socks5-hostname "$a:$WARP_PORT" & fi
if a=$(listen_addr "$PSIPHON_PORT"); then probe psiphon --socks5-hostname "$a:$PSIPHON_PORT" & fi
wait

# Xray ноды (в контейнере remnanode): самый большой по памяти процесс xray/rw-core в docker.
# Клиентский xray на самом сервере (служба systemd, не docker) не в счёт.
xray_metrics() {
    local d comm rss best=0 pid="" age
    for d in /proc/[0-9]*; do
        read -r comm < "$d/comm" 2>/dev/null || continue
        case "$comm" in xray|rw-core) ;; *) continue ;; esac
        grep -qE 'docker|containerd' "$d/cgroup" 2>/dev/null || continue
        rss=$(awk '/^VmRSS:/ { printf "%d", $2 * 1024 }' "$d/status" 2>/dev/null)
        if [ -n "$rss" ] && [ "$rss" -gt "$best" ]; then best=$rss; pid=${d#/proc/}; fi
    done
    [ -n "$pid" ] || return 0
    age=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
    echo "rwmon_xray_rss_bytes $best"
    [ -n "$age" ] && echo "rwmon_xray_start_time_seconds $(( $(date +%s) - age ))"
    return 0
}

{
    echo "# HELP rwmon_egress_up Выход ноды работает (1) или нет (0) — cron rwmon-egress из fixerror-node"
    echo "# TYPE rwmon_egress_up gauge"
    cat "$TMP"/* 2>/dev/null
    echo "rwmon_egress_timestamp_seconds $(date +%s)"
    xray_metrics
} > "$DIR/.rwmon-egress.prom.tmp" && mv "$DIR/.rwmon-egress.prom.tmp" "$DIR/rwmon-egress.prom"
EOF
}

comp_egressmon() {
    echo ">>> Проверка выходов для мониторинга (WARP, warp-cli, Psiphon) и память Xray..."
    if [[ ! -d "$GEODATA_PROM_DIR" ]]; then
        echo "  Нет $GEODATA_PROM_DIR — node_exporter не установлен, мониторингу нечего отдавать. Пропускаю."
        return 0
    fi
    egressmon_script > "$EGRESSMON_BIN.tmp" && chmod 755 "$EGRESSMON_BIN.tmp" && mv "$EGRESSMON_BIN.tmp" "$EGRESSMON_BIN" \
        || { echo "  [СБОЙ] не удалось записать $EGRESSMON_BIN"; return 1; }
    cat > "$EGRESSMON_CRON" <<EOF
# fixerror-node: выходы ноды для мониторинга (алерт «Выход не работает на ноде»)
* * * * * root $EGRESSMON_BIN >/dev/null 2>&1
EOF
    chmod 644 "$EGRESSMON_CRON"
    "$EGRESSMON_BIN" || true
    local f="$GEODATA_PROM_DIR/rwmon-egress.prom" line
    if [[ -f "$f" ]]; then
        while read -r line; do
            echo "  ${line#rwmon_egress_up}"
        done < <(grep '^rwmon_egress_up' "$f")
        line=$(sed -n 's/^rwmon_xray_rss_bytes //p' "$f")
        if [[ -n "$line" ]]; then
            echo "  память Xray: $(( line / 1048576 )) МБ"
        else
            echo "  память Xray: процесс Xray в контейнере не найден"
        fi
    fi
    return 0
}
