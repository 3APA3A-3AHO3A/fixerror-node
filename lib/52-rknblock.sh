# ##########################################################################
#  ЗАЩИТА ОТ ПРОБЕРОВ РКН
#  Входящие соединения из госсетей и сетей сканеров отбрасываются: набор
#  ipset из списков shadow-netlab/traffic-guard-lists, правило в before.rules
#  ufw, обновление раз в сутки (systemd-таймер rkn-block.timer), журнал
#  отброшенных с лимитом записей и ротацией (/var/log/rkn-block.log)
# ##########################################################################

# Зачем. Проберы ТСПУ и сканеры подключаются к ноде как клиенты и по ответу
# узнают VPN. Если не отвечать им вовсе, узнавать нечего.
#
# Что режется. Только НОВЫЕ входящие соединения из этих сетей. Ответы на
# соединения, которые открыла сама нода, проходят: клиенты на нодах, где весь
# трафик идёт через VPN, по-прежнему открывают госсайты.
#
# Порядок при загрузке. Правило ufw ссылается на набор ipset, и если набора
# нет, ufw не стартует целиком — нода остаётся без фаервола. Поэтому наборы
# поднимаются из сохранённой копии до ufw (rkn-block-restore.service и
# дополнение к ufw.service), а при сбое скачивания остаются прежними.

RKN_MARK="# защита от проберов РКН (fixerror-node)"

rkn_block_enabled() {
    [[ "${RKN_BLOCK:-y}" =~ ^[Yy]$ ]] && return 0
    return 1
}

rkn_log_enabled() {
    [[ "${RKN_LOG:-y}" =~ ^[Yy]$ ]] && return 0
    return 1
}

# Журнал отброшенных: rsyslog уводит записи с нашей меткой в отдельный файл
# (и не пускает дальше — в kern.log и syslog они не двоятся), logrotate режет
# его каждый день и по размеру. Без rsyslog записи остаются только в journald,
# у которого свои лимиты размера; rkn-block --stats читает оттуда.
# Где rsyslog выключен, его не включаем: журнал остаётся в journald.
rkn_write_logging() {
    if ! rkn_log_enabled; then
        rkn_remove_logging
        return 0
    fi
    cat <<CONF > "$RKN_LOGROTATE_CONF"
# fixerror-node: журнал отброшенных защитой от проберов РКН
$RKN_LOG_FILE {
    su root adm
    daily
    rotate 14
    maxsize 50M
    missingok
    notifempty
    compress
    delaycompress
    postrotate
        [ -x /usr/lib/rsyslog/rsyslog-rotate ] && /usr/lib/rsyslog/rsyslog-rotate || true
    endscript
}
CONF
    # Только если rsyslog уже работает: где его выключили, не включаем ради
    # журнала — он начал бы писать и все остальные файлы в /var/log
    if [[ -d "$(dirname "$RKN_RSYSLOG_CONF")" ]] && systemctl is-active --quiet rsyslog 2>/dev/null; then
        cat <<CONF > "$RKN_RSYSLOG_CONF"
# fixerror-node: журнал отброшенных защитой от проберов РКН — в свой файл
:msg, contains, "$RKN_LOG_PREFIX" -$RKN_LOG_FILE
& stop
CONF
        if [[ ! -e "$RKN_LOG_FILE" ]]; then
            install -m 640 /dev/null "$RKN_LOG_FILE"
            getent passwd syslog >/dev/null 2>&1 && chown syslog:adm "$RKN_LOG_FILE" 2>/dev/null
        fi
        systemctl restart rsyslog >>"$SETUP_LOG" 2>&1 || true
    else
        rm -f "$RKN_RSYSLOG_CONF"
    fi
    return 0
}

# Правила rsyslog и logrotate убираются; сам журнал остаётся
rkn_remove_logging() {
    if [[ -f "$RKN_RSYSLOG_CONF" ]]; then
        rm -f "$RKN_RSYSLOG_CONF"
        systemctl is-active --quiet rsyslog 2>/dev/null && { systemctl restart rsyslog >>"$SETUP_LOG" 2>&1 || true; }
    fi
    return 0
}

# Скрипт обновления. Настройки вписываются при установке, тело — общее.
rkn_write_updater() {
    {
        cat <<HEAD
#!/bin/bash
# Наборы ipset rkn-block / rkn-block6 для защиты от проберов РКН (fixerror-node).
# Запуск: rkn-block            скачать списки и обновить наборы
#         rkn-block --restore  при загрузке, до ufw: поднять наборы из сохранённой копии
#         rkn-block --print    скачать и показать, что попадёт в наборы; ничего не менять
#         rkn-block --stats [часов]  кто стучался: счётчики правила и журнал за 24 ч (или за N ч)
set -u
URL=\${RKN_LISTS_URL:-$RKN_LISTS_URL}
LISTS=\${RKN_LISTS:-"$RKN_LISTS"}
EXTRA=\${RKN_EXTRA_URLS-"$RKN_EXTRA_URLS"}
LOG_PREFIX="$RKN_LOG_PREFIX"
LOG_FILE=\${RKN_LOG_FILE:-$RKN_LOG_FILE}
LOG_LIMIT="$RKN_LOG_LIMIT"
SAVE=\${RKN_SAVE:-$RKN_SAVE}
ALLOW=\${RKN_ALLOW_FILE:-$RKN_ALLOW_FILE}
PANEL_IP=$PANEL_IP
NOTIFY=$NOTIFY_BIN
HEAD
        cat <<'BODY'
SET4=rkn-block; SET6=rkn-block6
MIN4=500          # меньше сетей — значит, список сломан; наборы не трогаем
MIN_EXTRA=20      # запасной источник короче — сломан, его не берём
STATE=/var/lib/rkn-block
MODE=${1:-}

# Под systemd вывод и так уходит в журнал — echo только когда вывод идёт не
# туда, иначе каждая строка в журнале двоится
IN_JOURNAL=0
[ -n "${JOURNAL_STREAM:-}" ] && [ "$JOURNAL_STREAM" = "$(stat -Lc '%d:%i' /proc/$$/fd/1 2>/dev/null)" ] && IN_JOURNAL=1
log(){ [ $IN_JOURNAL = 1 ] || echo "$*"; logger -t rkn-block "$*" 2>/dev/null || true; }

# Ошибка: в журнал всегда, в Telegram — не чаще раза в сутки
fail(){
    log "ОШИБКА: $*, наборы не тронуты"
    mkdir -p "$STATE" 2>/dev/null
    if [ -z "$(find "$STATE/notified" -mmin -1440 2>/dev/null)" ] && [ -x "$NOTIFY" ]; then
        "$NOTIFY" "⚠️ <b>Не обновились сети РКН для блокировки</b>: $*" >/dev/null 2>&1 && touch "$STATE/notified"
    fi
    exit 1
}

create_sets(){
    ipset create -exist $SET4 hash:net family inet maxelem 131072
    ipset create -exist $SET6 hash:net family inet6 maxelem 131072
}

# Строки «сеть» или «сеть nomatch» в команды ipset restore для набора $1 / $2
restore_cmds(){
    awk -v s4="$1" -v s6="$2" '{ printf "add %s %s%s\n", (index($1, ":") ? s6 : s4), $1, ($2 == "nomatch" ? " nomatch" : "") }'
}

if [ "$MODE" = --restore ]; then
    # Загрузка не должна сорваться ни при каком исходе: пустой набор лучше,
    # чем ufw, который не поднялся
    create_sets || exit 0
    [ -s "$SAVE" ] && restore_cmds $SET4 $SET6 < "$SAVE" | ipset restore -exist 2>/dev/null
    log "наборы подняты из сохранённой копии: $(cat "$SAVE" 2>/dev/null | grep -c .) сетей"
    exit 0
fi

if [ "$MODE" = --stats ]; then
    HOURS=${2:-24}
    case "$HOURS" in ''|*[!0-9]*) echo "часы — целым числом: rkn-block --stats 24"; exit 1 ;; esac
    # Счётчики правила DROP: все отброшенные пакеты с последней перезагрузки ufw
    c4=$(iptables -nvxL ufw-before-input 2>/dev/null | awk '/match-set rkn-block src/ && $3 == "DROP" { print $1 " пакетов, " $2 " байт"; exit }')
    c6=$(ip6tables -nvxL ufw6-before-input 2>/dev/null | awk '/match-set rkn-block6 src/ && $3 == "DROP" { print $1 " пакетов, " $2 " байт"; exit }')
    echo "Отброшено с последней перезагрузки ufw: IPv4 ${c4:-правила нет}; IPv6 ${c6:-правила нет}"
    # Журнал: ядро пишет не больше $LOG_LIMIT, поэтому это выборка, а не все пакеты.
    # Берём из journald (там есть время, и он переживает перезагрузки), без него — из файла.
    LINES=$(journalctl _TRANSPORT=kernel --since "$HOURS hours ago" -o cat --no-pager 2>/dev/null | grep -F "$LOG_PREFIX")
    [ -z "$LINES" ] && [ -r "$LOG_FILE" ] && LINES=$(tail -n 20000 "$LOG_FILE" | grep -F "$LOG_PREFIX")
    if [ -z "$LINES" ]; then
        echo "В журнале за $HOURS ч записей нет"
        exit 0
    fi
    echo "Записей в журнале за $HOURS ч: $(printf '%s\n' "$LINES" | grep -c .) (пишется не больше $LOG_LIMIT)"
    printf '%s\n' "$LINES" | awk '
        { src = ""; dpt = "-"; proto = "-"
          for (i = 1; i <= NF; i++) {
              if ($i ~ /^SRC=/) src = substr($i, 5)
              else if ($i ~ /^DPT=/) dpt = substr($i, 5)
              else if ($i ~ /^PROTO=/) proto = substr($i, 7)
          }
          if (src == "") next
          s[src]++; p[proto "/" dpt]++ }
        END {
          print "Источники (записей, адрес):"
          for (k in s) printf "  %6d  %s\n", s[k], k | "sort -rn | head -10"
          close("sort -rn | head -10")
          print "Куда стучались (записей, протокол/порт):"
          for (k in p) printf "  %6d  %s\n", p[k], k | "sort -rn | head -10"
          close("sort -rn | head -10")
          printf "Разных адресов: %d\n", length(s)
        }'
    exit 0
fi

TMP=$(mktemp -d /var/tmp/rkn.XXXXXX); trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/src"
for f in $LISTS; do
    curl -fsSL --retry 3 --max-time 120 -o "$TMP/src/$f" "$URL/$f" || fail "не удалось скачать $f"
done

# Запасные источники: сбой или подозрительно короткий список — пропускаем с
# записью в журнал, обновление по основным спискам идёт дальше
extra_ok=0; extra_bad=0; i=0
for u in $EXTRA; do
    i=$((i + 1))
    if ! curl -fsSL --retry 3 --max-time 120 -o "$TMP/extra" "$u"; then
        log "запасной источник пропущен: не скачался $u"; extra_bad=$((extra_bad + 1)); continue
    fi
    k=$(tr -d '\r' < "$TMP/extra" | grep -cE '^[[:space:]]*[0-9a-fA-F]*[.:][0-9a-fA-F.:]*(/[0-9]+)?([[:space:]#]|$)')
    if [ "$k" -lt $MIN_EXTRA ]; then
        log "запасной источник пропущен: в нём $k сетей, похоже, сломан ($u)"; extra_bad=$((extra_bad + 1)); continue
    fi
    mv "$TMP/extra" "$TMP/src/extra-$i"; extra_ok=$((extra_ok + 1))
done
rm -f "$TMP/extra"

# Берём только сети. Слишком широкие (IPv4 шире /16, IPv6 шире /24) не
# берём: в этих списках таких нет, и если появятся, это ошибка списка,
# которая отрезала бы от ноды целые провайдеры.
# Списки склеиваем с переводом строки после каждого: у части файлов его нет в
# конце, и последняя сеть одного списка слиплась бы с первой следующего
for f in "$TMP"/src/*; do cat "$f"; echo; done | tr -d '\r' | awk '
    { sub(/#.*/, "") }            # комментарий бывает и в конце строки с сетью
    /^[[:space:]]*$/ { next }
    { n = $1 }
    n ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(\/[0-9]+)?$/ {
        p = (n ~ /\//) ? substr(n, index(n, "/") + 1) + 0 : 32
        if (p >= 16 && p <= 32) { print n; next }
    }
    n ~ /^[0-9a-fA-F:]+:[0-9a-fA-F:]*(\/[0-9]+)?$/ {
        p = (n ~ /\//) ? substr(n, index(n, "/") + 1) + 0 : 128
        if (p >= 24 && p <= 128) { print n; next }
    }
    { bad++ }
    END { if (bad) printf "пропущено строк: %d\n", bad > "/dev/stderr" }
' 2>"$TMP/skipped" | sort -u > "$TMP/nets"
n4=$(grep -vc ':' "$TMP/nets"); n6=$(grep -c ':' "$TMP/nets")
[ "$n4" -ge $MIN4 ] || fail "в списках всего $n4 сетей IPv4 — похоже, они сломаны"

# Исключения: IP панели и свои сети. nomatch в hash:net перекрывает более
# широкую сеть того же набора — адрес из исключений не блокируется никогда.
{ [ -n "$PANEL_IP" ] && echo "$PANEL_IP"
  [ -f "$ALLOW" ] && tr -d '\r' < "$ALLOW" | awk '!/^[[:space:]]*(#|$)/ { print $1 }'
} | sort -u | awk '{ print $1 " nomatch" }' > "$TMP/allow"

cat "$TMP/nets" "$TMP/allow" > "$TMP/list"
msg="сетей: IPv4 $n4, IPv6 $n6, исключений $(grep -c . "$TMP/allow")"
[ -n "$EXTRA" ] && msg="$msg, запасных источников $extra_ok из $((extra_ok + extra_bad))"
[ -s "$TMP/skipped" ] && msg="$msg, $(cat "$TMP/skipped")"

if [ "$MODE" = --print ]; then
    cat "$TMP/list"; log "проверка: $msg, ничего не менял"; exit 0
fi

# Новые наборы собираем рядом и подменяем разом: блокировка не исчезает
# ни на миг, а при сбое остаётся прежней
create_sets || fail "ipset не создал наборы"
ipset destroy $SET4-new 2>/dev/null; ipset destroy $SET6-new 2>/dev/null
{ echo "create $SET4-new hash:net family inet maxelem 131072"
  echo "create $SET6-new hash:net family inet6 maxelem 131072"
  restore_cmds $SET4-new $SET6-new < "$TMP/list"
} | ipset restore -exist || { ipset destroy $SET4-new 2>/dev/null; ipset destroy $SET6-new 2>/dev/null; fail "ipset не принял список"; }
ipset swap $SET4-new $SET4 && ipset swap $SET6-new $SET6 || fail "ipset не подменил наборы"
ipset destroy $SET4-new; ipset destroy $SET6-new
mkdir -p "$(dirname "$SAVE")"
cp "$TMP/list" "$SAVE.tmp" && mv "$SAVE.tmp" "$SAVE"
rm -f "$STATE/notified"
log "наборы обновлены: $msg"
BODY
    } > "$RKN_BIN"
    chmod 755 "$RKN_BIN"
    return 0
}

rkn_write_units() {
    # Подъём наборов до ufw. Без [Install]: его тянет за собой сам ufw через
    # дополнение ниже — тогда порядок соблюдается при любом способе запуска ufw.
    cat <<UNIT > "$RKN_RESTORE_UNIT"
[Unit]
Description=Наборы ipset для защиты от проберов РКН (до ufw)
DefaultDependencies=no
After=local-fs.target systemd-modules-load.service
Before=ufw.service network-pre.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$RKN_BIN --restore
UNIT
    mkdir -p "$(dirname "$RKN_UFW_DROPIN")"
    cat <<'UNIT' > "$RKN_UFW_DROPIN"
# fixerror-node: правило ufw ссылается на наборы ipset — поднять их раньше
[Unit]
Wants=rkn-block-restore.service
After=rkn-block-restore.service
UNIT
    cat <<UNIT > "$RKN_UNIT"
[Unit]
Description=Обновление сетей РКН для блокировки входящих
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart=$RKN_BIN
UNIT
    # Раз в сутки; разброс в час — чтобы ноды не ходили на GitHub разом
    cat <<'UNIT' > "$RKN_TIMER"
[Unit]
Description=Обновление сетей РКН для блокировки раз в сутки

[Timer]
OnCalendar=*-*-* 02:30:00 UTC
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
UNIT
    return 0
}

# Строки правил для before.rules ($1 = 4) или before6.rules ($1 = 6)
rkn_rules_render() {
    local chain="ufw-before-input" set="rkn-block"
    [[ "$1" == 6 ]] && { chain="ufw6-before-input"; set="rkn-block6"; }
    echo "$RKN_MARK"
    # Журнал: запись о новом входящем из списков, не чаще лимита; сам DROP
    # ниже срабатывает на каждый пакет независимо от лимита
    if rkn_log_enabled; then
        echo "-A $chain -m conntrack --ctstate NEW -m set --match-set $set src -m limit --limit $RKN_LOG_LIMIT --limit-burst $RKN_LOG_BURST -j LOG --log-prefix \"$RKN_LOG_PREFIX\" --log-level 4"
    fi
    echo "-A $chain -m conntrack --ctstate NEW -m set --match-set $set src -j DROP"
    return 0
}

# Вписывает правило в файл ($1) после «# End required lines»; старые строки
# убирает, поэтому повторный запуск ничего не дублирует. Без $2 — только убрать.
rkn_rules_write() {
    local file="$1" blk="${2:-}" tmp
    [[ -f "$file" ]] || return 0
    tmp=$(mktemp)
    if ! grep -v -e '--match-set rkn-block' -e "^$RKN_MARK" "$file" \
        | awk -v blk="$blk" '
            { print }
            blk != "" && /^# End required lines/ && !done { print blk; done=1 }
            END { if (blk != "" && !done) exit 3 }' > "$tmp"; then
        rm -f "$tmp"
        echo "  [СБОЙ] в $file нет строки «# End required lines» — правило не вставлено"
        return 1
    fi
    cat "$tmp" > "$file"
    rm -f "$tmp"
    return 0
}

rkn_rules_apply() {
    rkn_rules_write "$UFW_BEFORE" "$(rkn_rules_render 4)" || return 1
    rkn_rules_write "$UFW_BEFORE6" "$(rkn_rules_render 6)" || return 1
    return 0
}

rkn_rules_remove() {
    rkn_rules_write "$UFW_BEFORE" || return 1
    rkn_rules_write "$UFW_BEFORE6" || return 1
    return 0
}

rkn_sets_exist() {
    ipset list -n rkn-block >/dev/null 2>&1 && ipset list -n rkn-block6 >/dev/null 2>&1 && return 0
    return 1
}

# После сброса ufw (пункт «UFW + торренты») правило пропадает вместе с
# before.rules. Возвращаем его, только если наборы уже есть: правило без
# набора не даст ufw включиться.
rkn_rules_reapply() {
    rkn_block_enabled || return 0
    rkn_sets_exist || return 0
    rkn_rules_apply || return 1
    return 0
}

rkn_write_allow() {
    local n
    mkdir -p "$(dirname "$RKN_ALLOW_FILE")"
    if [[ ! -f "$RKN_ALLOW_FILE" ]]; then
        {
            echo "# Сети и адреса, которые защита от проберов РКН не блокирует никогда,"
            echo "# по одной на строку. IP панели добавляется сам. После правки: sudo rkn-block"
        } > "$RKN_ALLOW_FILE"
    fi
    for n in ${RKN_ALLOW:-}; do
        grep -qxF "$n" "$RKN_ALLOW_FILE" || echo "$n" >> "$RKN_ALLOW_FILE"
    done
    return 0
}

comp_rkn_block() {
    echo ">>> Защита от проберов РКН (ipset)..."
    ufw status 2>/dev/null | head -1 | grep -q 'active' \
        || { echo "  [СБОЙ] ufw не включён — сначала пункт 2 -> 5 (UFW + торренты)"; return 1; }
    apt-get "${APT_WAIT[@]}" install -y ipset >>"$SETUP_LOG" 2>&1 || true
    command -v ipset >/dev/null 2>&1 || { echo "  [СБОЙ] не удалось поставить ipset (см. $SETUP_LOG)"; return 1; }
    rkn_write_allow
    rkn_write_updater
    rkn_write_units
    rkn_write_logging
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1

    # Сначала наборы, потом правило: наоборот ufw не перезагрузится
    if ! "$RKN_BIN"; then
        echo "  [СБОЙ] не удалось скачать списки (журнал: journalctl -t rkn-block)"
        rkn_sets_exist && [[ -s "$RKN_SAVE" ]] || return 1
        echo "  Прежние наборы на месте — продолжаю с ними."
    fi
    rkn_sets_exist || { echo "  [СБОЙ] наборов ipset нет после обновления"; return 1; }
    echo "  В наборах: IPv4 $(rkn_set_count rkn-block), IPv6 $(rkn_set_count rkn-block6)"

    rkn_rules_apply || return 1
    if ! ufw reload >>"$SETUP_LOG" 2>&1; then
        echo "  [СБОЙ] ufw не перезагрузился с правилом — убираю правило"
        rkn_rules_remove; ufw reload >>"$SETUP_LOG" 2>&1 || true
        return 1
    fi
    iptables -S ufw-before-input 2>/dev/null | grep -q -- '--match-set rkn-block src' \
        || { echo "  [СБОЙ] правило не появилось в ufw-before-input"; return 1; }

    systemctl enable --now rkn-block.timer >>"$SETUP_LOG" 2>&1 || true
    systemctl is-enabled --quiet rkn-block.timer 2>/dev/null \
        || { echo "  [СБОЙ] таймер rkn-block.timer не включился"; return 1; }
    echo "  Режутся новые входящие из этих сетей; ответы на исходящие проходят"
    echo "  Обновление: раз в сутки в 02:30 UTC, плюс до часа"
    echo "  Исключения: $RKN_ALLOW_FILE (IP панели — всегда)"
    if rkn_log_enabled; then
        if [[ -f "$RKN_RSYSLOG_CONF" ]]; then
            echo "  Журнал отброшенных: $RKN_LOG_FILE (не больше $RKN_LOG_LIMIT, ротация раз в сутки, 14 дней)"
        else
            echo "  Журнал отброшенных: journalctl -k -g RKN-BLOCK (rsyslog не работает — отдельного файла нет)"
        fi
        echo "  Кто стучался: sudo rkn-block --stats"
    fi
    return 0
}

# Выключение: правило, таймер и наборы убираются, сохранённая копия остаётся
rkn_block_off() {
    echo ">>> Выключаю защиту от проберов РКН..."
    rkn_rules_remove || return 1
    ufw reload >>"$SETUP_LOG" 2>&1 || { echo "  [СБОЙ] ufw не перезагрузился"; return 1; }
    systemctl disable --now rkn-block.timer >>"$SETUP_LOG" 2>&1 || true
    rkn_remove_logging
    rm -f "$RKN_UFW_DROPIN"
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1
    ipset destroy rkn-block 2>/dev/null || true
    ipset destroy rkn-block6 2>/dev/null || true
    RKN_BLOCK="n"; save_state
    echo "  Выключено. Включить снова: меню, пункт 2 -> 28."
    return 0
}

comp_rkn_block_menu() {
    local a=""
    if rkn_sets_exist; then
        echo "  Защита включена: IPv4 $(rkn_set_count rkn-block), IPv6 $(rkn_set_count rkn-block6) сетей."
        read -ep "  1 — обновить и переустановить, 2 — выключить, Enter — назад: " a || a=""
        case "$a" in
            1) ;;
            2) rkn_block_off; return $? ;;
            *) return 0 ;;
        esac
    fi
    RKN_BLOCK="y"
    comp_rkn_block || return 1
    save_state
    return 0
}
