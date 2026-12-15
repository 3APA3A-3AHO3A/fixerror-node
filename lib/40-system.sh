# ##########################################################################
#  СИСТЕМА
#  Базовая подготовка: swap, пакеты, ядро, диск, автообновления
# ##########################################################################

SWAP_TARGET_MB=2048

# Создать файл подкачки $1 размером $2 МБ и включить его. Пишет в fstab только сам /swapfile.
swap_make_file() {
    local f=$1 mb=$2
    rm -f "$f"
    if ! fallocate -l "${mb}M" "$f" >>"$SETUP_LOG" 2>&1; then
        rm -f "$f"
        if ! dd if=/dev/zero of="$f" bs=1M count="$mb" >>"$SETUP_LOG" 2>&1; then
            echo "  [СБОЙ] не удалось создать $f (нет места или ФС не поддерживает)"
            rm -f "$f"; return 1
        fi
    fi
    chmod 600 "$f"
    if ! mkswap "$f" >>"$SETUP_LOG" 2>&1 || ! swapon "$f" >>"$SETUP_LOG" 2>&1; then
        echo "  [СБОЙ] mkswap/swapon не отработали для $f (см. $SETUP_LOG)"
        rm -f "$f"; return 1
    fi
    return 0
}

comp_swap() {
    # Ноды должны быть одинаковыми: swap 2 ГБ. Раньше любой уже имеющийся swap
    # (образ хостера часто ставит /swapfile на 512 МБ или 1 ГБ) пропускался как есть.
    local total_mb
    total_mb=$(awk '/^SwapTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo)
    if [[ "${total_mb:-0}" -ge $((SWAP_TARGET_MB - 148)) ]]; then
        echo ">>> Swap уже ${total_mb} МБ, пропускаем."
        return 0
    fi

    if [[ "${total_mb:-0}" -eq 0 ]]; then
        echo ">>> Создание Swap 2GB..."
        swap_make_file /swapfile "$SWAP_TARGET_MB" || return 1
    elif swapon --show=NAME --noheadings 2>/dev/null | grep -qx /swapfile; then
        # Маленький /swapfile от хостера: новый включается раньше, чем выключается старый
        local used_mb avail_mb
        used_mb=$(swapon --show=NAME,USED --bytes --noheadings 2>/dev/null | awk '$1 == "/swapfile" { printf "%d", $2 / 1048576 }')
        avail_mb=$(awk '/^MemAvailable:/ { printf "%d", $2 / 1024 }' /proc/meminfo)
        if [[ "${avail_mb:-0}" -lt $(( ${used_mb:-0} + 512 )) ]]; then
            echo "  [!] swap ${total_mb} МБ, но памяти мало, чтобы безопасно пересоздать /swapfile — оставляю как есть"
            return 0
        fi
        echo ">>> Swap ${total_mb} МБ — увеличиваю /swapfile до 2 ГБ..."
        swap_make_file /swapfile.new "$SWAP_TARGET_MB" || return 1
        if ! swapoff /swapfile >>"$SETUP_LOG" 2>&1; then
            echo "  [СБОЙ] не удалось выключить старый /swapfile (см. $SETUP_LOG); новый остаётся как /swapfile.new до перезагрузки"
            return 1
        fi
        rm -f /swapfile
        swapoff /swapfile.new >>"$SETUP_LOG" 2>&1 && mv /swapfile.new /swapfile && swapon /swapfile >>"$SETUP_LOG" 2>&1 \
            || { echo "  [СБОЙ] не удалось включить новый /swapfile (см. $SETUP_LOG)"; return 1; }
    else
        # Swap хостера в разделе или другом файле не трогаем — добираем до 2 ГБ своим /swapfile
        echo ">>> Swap ${total_mb} МБ (не /swapfile) — добавляю /swapfile на $((SWAP_TARGET_MB - total_mb)) МБ..."
        swap_make_file /swapfile $((SWAP_TARGET_MB - total_mb)) || return 1
    fi
    # В fstab пишем только после того, как swap реально включился
    grep -q '^/swapfile[[:space:]]' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
    echo "  swap: $(awk '/^SwapTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo) МБ"
    return 0
}

# Кто держит apt/dpkg прямо сейчас. Только смотрит.
#
# Смотрим на сами файлы блокировок, а не на имена процессов. Раньше искали
# «unattended-upgrade» по командной строке — а на Ubuntu постоянно висит демон
# unattended-upgrade-shutdown, который ждёт выключения сервера и к apt в данный
# момент отношения не имеет. Поиск считал apt занятым всегда, и установка
# стояла бы по 10 минут на каждом сервере. Так и было, проверено.
RH_APT_LOCKS=(/var/lib/dpkg/lock-frontend /var/lib/dpkg/lock
              /var/lib/apt/lists/lock /var/cache/apt/archives/lock)

apt_lock_pids() {
    if command -v fuser >/dev/null 2>&1; then
        # fuser печатает PID в stdout, имена файлов — в stderr
        fuser "${RH_APT_LOCKS[@]}" 2>/dev/null | tr -s ' \t' '\n' | grep -E '^[0-9]+$' | sort -u
    else
        # Без fuser — по точному имени процесса, и демон ожидания выключения
        # отсеиваем по полной командной строке
        pgrep -a -x 'apt-get|apt|dpkg|aptitude|unattended-upgr' 2>/dev/null \
            | grep -v 'unattended-upgrade-shutdown' | awk '{print $1}'
    fi
    return 0
}

rh_apt_busy() {
    [[ -n "$(apt_lock_pids)" ]] && return 0
    return 1
}

apt_busy_who() {
    local pid
    for pid in $(apt_lock_pids); do
        ps -o pid=,args= -p "$pid" 2>/dev/null | sed 's/^ *//' | cut -c1-70
    done | head -3
    return 0
}

comp_packages() {
    echo ">>> Обновление системы и установка пакетов (в фоне, лог: $SETUP_LOG)..."
    # На свежем сервере cloud-init только что запустил автообновление, и apt
    # занят. Раньше это был мгновенный сбой; теперь ждём, но говорим, чего ждём.
    local who; who=$(apt_busy_who)
    if [[ -n "$who" ]]; then
        echo "  apt сейчас занят другим процессом — подожду до 10 минут:"
        printf '    %s\n' "$who"
        echo "  Обычно это первое после загрузки автообновление, оно закончится само."
    fi
    local rc=0
    ui_step_status "Пакеты: обновляю список"
    { apt-get "${APT_WAIT[@]}" clean && apt-get "${APT_WAIT[@]}" update; } >>"$SETUP_LOG" 2>&1 || rc=$?
    if [[ $rc -eq 0 ]]; then
        ui_step_status "Пакеты: обновляю систему"
        { apt-get "${APT_WAIT[@]}" -y upgrade
          apt-get "${APT_WAIT[@]}" -y dist-upgrade
          apt-get "${APT_WAIT[@]}" -y autoremove --purge; } >>"$SETUP_LOG" 2>&1 || rc=$?
    fi
    if [[ $rc -eq 0 ]]; then
        ui_step_status "Пакеты: ставлю нужное скрипту"
        apt-get "${APT_WAIT[@]}" -y install $APT_PACKAGES >>"$SETUP_LOG" 2>&1 || rc=$?
        # Стоковый сайт default уходит сразу после установки пакета. Если dpkg
        # уже успел на нём упасть (IPv6 выключен, а default слушает [::]:80) —
        # доконфигурируем и ставим недоставленное ещё раз. Две попытки: при самой
        # первой настройке пакет может заново создать ссылку на удалённый файл,
        # и вторая попытка её уберёт.
        if nginx_default_remove && [[ $rc -ne 0 ]]; then
            ui_step_status "Пакеты: чиню nginx без стокового сайта"
            echo "  dpkg упал на стоковом сайте nginx — удалил его, доустанавливаю"
            local attempt
            for attempt in 1 2; do
                rc=0
                { dpkg --configure -a && apt-get "${APT_WAIT[@]}" -y install $APT_PACKAGES; } \
                    >>"$SETUP_LOG" 2>&1 || rc=$?
                [[ $rc -eq 0 ]] && break
                nginx_default_remove >/dev/null || true
            done
        fi
    fi
    systemctl enable --now chrony >/dev/null 2>&1 || systemctl enable --now chronyd >/dev/null 2>&1 || true
    if [[ $rc -ne 0 ]]; then
        echo "  [СБОЙ] apt завершился с ошибкой (см. $SETUP_LOG)."
        who=$(apt_busy_who)
        [[ -n "$who" ]] && printf '         apt всё ещё занят: %s\n' "$who"
        return 1
    fi
    # Проверяем не «apt отработал», а что ключевое реально на месте
    # Проверяем по ИМЕНИ КОМАНДЫ, а оно не всегда совпадает с именем пакета:
    # у fail2ban исполняемый файл называется fail2ban-client.
    local miss=""
    for pkg in nginx ufw fail2ban-client jq openssl ping; do
        command -v "$pkg" >/dev/null 2>&1 || miss+=" $pkg"
    done
    if [[ -n "$miss" ]]; then
        echo "  [СБОЙ] после установки не найдены:$miss"
        return 1
    fi
    return 0
}

# Общий для всех нод шаблон ядра. Отдельной функцией — тесты проверяют текст,
# ничего не применяя. Зарезервированные порты: ядро не отдаст их исходящим
# соединениям (иначе на загруженной ноде исходящий сокет мог занять порт SSH,
# ноды или WARP, и служба не поднялась бы после перезапуска).
sysctl_render() {
    local reserved
    reserved=$(printf '%s\n' "$SSH_PORT" "$NODE_PORT" "$SELFSTEAL_PORT" "$WARP_PORT" | awk '!s[$0]++' | paste -sd, -)
    cat <<EOF
# Общий образец для нод FixError (fixerror-node)
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.ipv4.tcp_rmem = 4096 131072 16777216
net.ipv4.tcp_wmem = 4096 16384 16777216
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_syncookies = 1
net.core.netdev_max_backlog = 16384
net.ipv4.tcp_max_syn_backlog = 8192
net.core.somaxconn = 8192
net.ipv4.ip_local_port_range = 10000 65535
net.ipv4.ip_local_reserved_ports = $reserved
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_max_tw_buckets = 262144
net.ipv4.tcp_fin_timeout = 15
net.ipv4.tcp_keepalive_time = 600
net.ipv4.tcp_keepalive_intvl = 30
net.ipv4.tcp_keepalive_probes = 5
net.netfilter.nf_conntrack_max = 262144
net.netfilter.nf_conntrack_tcp_timeout_established = 86400
fs.file-max = 1048576
vm.swappiness = 10
net.ipv4.icmp_echo_ignore_all = 1
EOF
    # Ключи ipv6 существуют, только пока стек IPv6 в ядре жив
    if [[ -d "$RH_IPV6_PROC" ]]; then
        cat <<EOF
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
EOF
    fi
    return 0
}

comp_sysctl() {
    echo ">>> Тюнинг ядра (sysctl)..."
    echo "tcp_bbr" > /etc/modules-load.d/bbr.conf
    modprobe tcp_bbr || true
    # Ключи nf_conntrack существуют, только пока модуль загружен. При загрузке
    # sysctl применяется раньше, чем ufw подтянет модуль, — поэтому грузим его
    # сами (modules-load срабатывает до sysctl), иначе лимит молча не встанет.
    echo "nf_conntrack" > /etc/modules-load.d/conntrack.conf
    modprobe nf_conntrack || true
    sysctl_render > "$SYSCTL_FILE"
    sysctl --system >>"$SETUP_LOG" 2>&1 || true
    # Проверяем то, ради чего всё делалось
    if [[ "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)" != "bbr" ]]; then
        echo "  [СБОЙ] BBR не включился (ядро без tcp_bbr?)"
        return 1
    fi
    echo "  BBR включён, зарезервированы порты: $(sysctl -n net.ipv4.ip_local_reserved_ports 2>/dev/null)"
    comp_rps || return 1
    return 0
}

# RPS/RFS. У большинства VPS сетевая карта virtio с одной очередью приёма:
# всё прерывание и softirq приёма сети сидят на одном ядре, остальные ядра
# в этом не участвуют. RPS раздаёт обработку принятых пакетов на все ядра,
# RFS старается отдать пакет тому ядру, где соединение читает процесс
# (xray, nginx). Где очередей уже не меньше, чем ядер (multiqueue), или ядро
# одно — скрипт ставит 0, то есть оставляет как есть.
# Настройки живут в sysfs и сбрасываются перезагрузкой, поэтому их ставит
# служба fixerror-rps при каждой загрузке. Откат: "fixerror-rps off" и
# systemctl disable fixerror-rps.
rps_script_render() {
    cat <<'EOF'
#!/bin/bash
# fixerror-node: RPS/RFS для основного интерфейса (служба fixerror-rps).
# Без аргументов включает, с аргументом "off" выключает.
set -u
FLOWS=32768
dev=$(ip -o route show default 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')
if [ -z "$dev" ] || [ ! -d "/sys/class/net/$dev/queues" ]; then
    echo "fixerror-rps: нет основного интерфейса, ничего не делаю"
    exit 0
fi
n=$(nproc)
q=$(find "/sys/class/net/$dev/queues" -maxdepth 1 -name 'rx-*' | wc -l)
[ "$n" -gt 32 ] && n=32
if [ "${1:-}" = "off" ] || [ "$n" -le 1 ] || [ "$q" -ge "$n" ]; then
    mask=0; flows=0; per=0
else
    mask=$(printf '%x' $(( (1 << n) - 1 )))
    flows=$FLOWS
    per=$(( FLOWS / q ))
fi
sysctl -qw net.core.rps_sock_flow_entries="$flows"
for d in "/sys/class/net/$dev/queues"/rx-*; do
    echo "$mask" > "$d/rps_cpus"
    echo "$per" > "$d/rps_flow_cnt"
done
echo "fixerror-rps: $dev, ядер $n, очередей приёма $q, rps_cpus=$mask, rps_sock_flow_entries=$flows"
EOF
    return 0
}

comp_rps() {
    echo ">>> Приём сети на все ядра (RPS/RFS)..."
    rps_script_render > "$RPS_BIN"
    chmod 755 "$RPS_BIN"
    cat > "$RPS_UNIT" <<EOF
[Unit]
Description=fixerror-node: RPS/RFS, приём сети на все ядра
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart=$RPS_BIN
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1 || true
    systemctl enable fixerror-rps.service >>"$SETUP_LOG" 2>&1 || true
    local out
    if ! out=$("$RPS_BIN" 2>&1); then
        echo "  [СБОЙ] $RPS_BIN: $out"
        return 1
    fi
    echo "  $out"
    # Отметить службу запущенной (RemainAfterExit): повторный прогон безвреден
    systemctl restart fixerror-rps.service >>"$SETUP_LOG" 2>&1 || true
    return 0
}

# Время на всех серверах — UTC и синхронизировано: по нему сверяются журналы
# панели и нод, по UTC же расписаны обновления баз.
comp_time() {
    echo ">>> Время: UTC + синхронизация..."
    timedatectl set-timezone Etc/UTC >>"$SETUP_LOG" 2>&1 || ln -sf /usr/share/zoneinfo/Etc/UTC /etc/localtime
    systemctl enable --now chrony >>"$SETUP_LOG" 2>&1 || systemctl enable --now chronyd >>"$SETUP_LOG" 2>&1 || true
    local i
    for i in $(seq 1 10); do
        ui_step_status "Время: жду синхронизации ($i/10)"
        [[ "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)" == "yes" ]] && break
        sleep 2
    done
    echo "  Часовой пояс: $(timedatectl show -p Timezone --value 2>/dev/null), синхронизация: $(timedatectl show -p NTPSynchronized --value 2>/dev/null)"
    return 0
}

# Стоковый сайт default из пакета nginx удаляем целиком, из обоих каталогов:
#  * он слушает [::]:80, и без IPv6 nginx из-за него не стартует вовсе — а dpkg
#    бросает пакет недонастроенным, и встаёт вся установка пакетов (так и было);
#  * он занимает default_server на 80 и отдаёт «Welcome to nginx» по голому IP.
#
# Проверено по пакету nginx-common: sites-available/default — его conffile, и
# удалённый conffile dpkg при обновлениях обратно не кладёт. Ссылку в
# sites-enabled пакет создаёт только при самой первой настройке, не проверяя,
# есть ли файл, — висячую ссылку тоже убираем.
# Копия — в $RH_BACKUP_DIR: вдруг default кто-то переделал под себя.
# Возвращает 0, если что-то удалил, 1 — если удалять было нечего.
nginx_default_remove() {
    local avail="$NGINX_AVAIL/default" enabled="$NGINX_ENABLED/default" stamp
    [[ -e "$avail" || -e "$enabled" || -L "$enabled" ]] || return 1
    stamp=$(date +%Y%m%d%H%M%S)
    mkdir -p "$RH_BACKUP_DIR"
    if [[ -f "$avail" ]]; then
        cp -a "$avail" "$RH_BACKUP_DIR/nginx-default.$stamp"
    fi
    # Отдельный файл (не ссылка) в sites-enabled — сохраняем и его
    if [[ -f "$enabled" && ! -L "$enabled" ]]; then
        cp -a "$enabled" "$RH_BACKUP_DIR/nginx-default-enabled.$stamp"
    fi
    rm -f "$enabled" "$avail"
    echo "  Стоковый сайт nginx default удалён (копия в $RH_BACKUP_DIR)."
    return 0
}

# daemon.json: ротация логов контейнеров и, если путь уже 1500, MTU мостов
# docker. Чужие ключи (data-root, dns, registry-mirrors) сохраняются: правим
# через jq, а не перезаписываем.
docker_daemon_json() {
    local mtu="${1:-}" tmp patch
    mkdir -p /etc/docker
    patch='{"log-driver":"json-file","log-opts":{"max-size":"10m","max-file":"3"}}'
    [[ -n "$mtu" ]] && patch=$(jq -c --argjson m "$mtu" '. + {mtu: $m}' <<< "$patch")
    if [[ -f /etc/docker/daemon.json ]]; then
        if ! command -v jq >/dev/null 2>&1; then
            echo "  [СБОЙ] /etc/docker/daemon.json уже есть, а jq нет — не рискую его перезаписывать"
            return 1
        fi
        tmp=$(mktemp)
        if jq --argjson p "$patch" '. + $p' /etc/docker/daemon.json > "$tmp" 2>/dev/null; then
            cmp -s "$tmp" /etc/docker/daemon.json && { rm -f "$tmp"; return 0; }
            mv "$tmp" /etc/docker/daemon.json
        else
            rm -f "$tmp"
            echo "  [СБОЙ] /etc/docker/daemon.json не разбирается как JSON — не трогаю его"
            return 1
        fi
    else
        jq . <<< "$patch" > /etc/docker/daemon.json
    fi
    # Перезапуск docker перезапускает и ноду — только если docker уже работает
    if systemctl is-active --quiet docker 2>/dev/null; then
        node_planned "перезапуск docker (настройки daemon.json)"
        systemctl restart docker >>"$SETUP_LOG" 2>&1 || true
    fi
    return 0
}

comp_disk() {
    echo ">>> Защита диска: ротация логов Docker + journald..."
    docker_daemon_json "$(mtu_current_pinned)" || return 1
    mkdir -p /etc/systemd/journald.conf.d
    cat <<'EOF' > /etc/systemd/journald.conf.d/99-size.conf
[Journal]
SystemMaxUse=1G
EOF
    journald_foreign_fix
    systemctl restart systemd-journald >>"$SETUP_LOG" 2>&1 || true
    echo "  Журнал systemd: $(journald_max_use)"
    return 0
}

# Действующее значение SystemMaxUse (последнее по порядку чтения файлов)
journald_max_use() {
    systemd-analyze cat-config systemd/journald.conf 2>/dev/null \
        | grep -E '^[[:space:]]*SystemMaxUse=' | tail -1 | cut -d= -f2
}

# Дроп-ины journald читаются по алфавиту, и выигрывает последний: чужой
# size.conf (его кладут другие установщики) идёт после 99-size.conf и молча
# возвращает свой лимит. Его строки лимитов комментируем (бэкап рядом).
journald_foreign_fix() {
    local f
    for f in /etc/systemd/journald.conf.d/*.conf; do
        [[ -f "$f" && "$f" != */99-size.conf ]] || continue
        grep -qE '^[[:space:]]*System(MaxUse|MaxFileSize)=' "$f" || continue
        cp -a "$f" "$f.bak.$(date +%Y%m%d%H%M%S)"
        sed -i -E 's|^([[:space:]]*System(MaxUse\|MaxFileSize)=)|# отключено fixerror-node (лимит в 99-size.conf): \1|' "$f"
        echo "  $(basename "$f") перебивал лимит журнала — строки закомментированы"
    done
    return 0
}

# --- MTU ---------------------------------------------------------------------
# У части хостеров путь до интернета уже 1500 (туннели, PPPoE у провайдера
# хостера). Пакет в 1500 байт с флагом «не фрагментировать» там теряется, и
# крупные ответы Reality/Hysteria застревают — у клиента «всё грузится, но
# через раз». Замеряем путь пингом с DF и закрепляем найденное значение
# службой mtu-<интерфейс>; docker получает то же значение для своих мостов.

# Самый большой проходящий без фрагментации пакет до цели (MTU = payload+28).
# Двоичный поиск 1280..1500; печатает MTU или ничего, если не прошёл и 1280.
mtu_probe_target() {
    local t="$1" lo=1280 hi=1500 mid
    ping -c1 -W2 -M "do" -s $((lo-28)) "$t" >/dev/null 2>&1 || return 0
    if ping -c1 -W2 -M "do" -s $((hi-28)) "$t" >/dev/null 2>&1; then echo "$hi"; return 0; fi
    while (( hi - lo > 1 )); do
        mid=$(( (lo + hi) / 2 ))
        if ping -c1 -W2 -M "do" -s $((mid-28)) "$t" >/dev/null 2>&1; then lo=$mid; else hi=$mid; fi
    done
    echo "$lo"
    return 0
}

# Путь — по нескольким целям: берём наибольшее найденное. Одна цель может
# резать большие ICMP сама, и по ней MTU вышел бы заниженным.
mtu_measure() {
    local t v best=""
    for t in 1.1.1.1 8.8.8.8 9.9.9.9; do
        v=$(mtu_probe_target "$t")
        [[ -n "$v" ]] && { [[ -z "$best" ]] || (( v > best )); } && best="$v"
    done
    echo "$best"
    return 0
}

# MTU, закреплённый нашей службой (если она есть)
mtu_current_pinned() {
    local f
    f=$(ls /etc/systemd/system/mtu-*.service 2>/dev/null | head -1)
    [[ -n "$f" ]] || return 0
    grep -oE 'mtu [0-9]+' "$f" | awk '{print $2; exit}'
    return 0
}

mtu_unit_render() {
    local ifc="$1" mtu="$2" why="$3"
    cat <<EOF
[Unit]
Description=MTU $mtu на $ifc ($why)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/ip link set dev $ifc mtu $mtu

[Install]
WantedBy=multi-user.target
EOF
    return 0
}

# Ожидание сети при загрузке. В образах, где сеть поднимает ifupdown
# (/etc/network/interfaces), systemd-networkd не управляет ни одним
# интерфейсом, а systemd-networkd-wait-online всё равно ждёт его 2 минуты и
# сдаётся по таймауту — каждая перезагрузка длится на 2 минуты дольше
# (проверено на свежем сервере). Выключаем ожидание только в этом случае.
comp_boot_wait() {
    local unit="systemd-networkd-wait-online.service" managed
    if ! systemctl is-enabled --quiet "$unit" 2>/dev/null; then
        echo "  $unit не включён — нечего менять."
        return 0
    fi
    command -v networkctl >/dev/null 2>&1 || { echo "  networkctl нет — не трогаю."; return 0; }
    managed=$(networkctl list --no-legend --no-pager 2>/dev/null \
              | awk '$3 != "loopback" && $NF != "unmanaged"' | wc -l)
    if (( managed > 0 )); then
        echo "  systemd-networkd управляет сетью ($managed) — ожидание оставляю."
        return 0
    fi
    systemctl disable "$unit" >>"$SETUP_LOG" 2>&1 \
        || { echo "  [СБОЙ] не удалось выключить $unit"; return 1; }
    echo "  Сеть поднимает не systemd-networkd — выключил $unit (минус 2 минуты на загрузке)."
    return 0
}

comp_mtu() {
    validate_mtu
    if [[ "$MTU_MODE" == "off" ]]; then
        echo "  MTU_MODE=off — MTU не трогаю."
        return 0
    fi
    local ifc mtu why cur
    ifc=$(default_iface)
    [[ -n "$ifc" ]] || { echo "  [СБОЙ] не нашёл интерфейс с маршрутом по умолчанию"; return 1; }
    cur=$(cat "/sys/class/net/$ifc/mtu" 2>/dev/null)
    if [[ "$MTU_MODE" == "auto" ]]; then
        echo ">>> Замер MTU пути через $ifc (сейчас $cur)..."
        ui_step_status "MTU: замеряю путь"
        mtu=$(mtu_measure)
        if [[ -z "$mtu" ]]; then
            echo "  Замерить не удалось (ICMP режется по пути) — MTU не трогаю."
            return 0
        fi
        why="замер пути $(date +%d.%m.%Y)"
    else
        mtu="$MTU_MODE"; why="задано вручную"
    fi
    if (( mtu >= 1500 )) && [[ "$MTU_MODE" == "auto" ]]; then
        echo "  Путь пропускает 1500 — закреплять нечего."
        return 0
    fi
    echo "  MTU $mtu на $ifc ($why)"
    local unit="/etc/systemd/system/mtu-$ifc.service"
    mtu_unit_render "$ifc" "$mtu" "$why" > "$unit"
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1
    systemctl enable mtu-"$ifc".service >>"$SETUP_LOG" 2>&1 || true
    systemctl restart mtu-"$ifc".service >>"$SETUP_LOG" 2>&1 || true
    if [[ "$(cat "/sys/class/net/$ifc/mtu" 2>/dev/null)" != "$mtu" ]]; then
        echo "  [СБОЙ] MTU на $ifc не применился"
        return 1
    fi
    # docker-мосты — с тем же MTU, иначе контейнеры шлют пакеты больше пути
    if command -v jq >/dev/null 2>&1; then
        docker_daemon_json "$mtu" || return 1
    fi
    return 0
}

comp_autoupdates() {
    echo ">>> Автообновления безопасности..."
    apt-get "${APT_WAIT[@]}" install -y unattended-upgrades >>"$SETUP_LOG" 2>&1 || true
    cat <<'EOF' > /etc/apt/apt.conf.d/20auto-upgrades
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
    cat <<'EOF' > /etc/apt/apt.conf.d/52unattended-upgrades-local
Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}-security";
    "${distro_id}ESMApps:${distro_codename}-apps-security";
    "${distro_id}ESM:${distro_codename}-infra-security";
};
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
EOF
    systemctl enable --now unattended-upgrades >/dev/null 2>&1 || true
    if ! command -v unattended-upgrade >/dev/null 2>&1; then
        echo "  [СБОЙ] unattended-upgrades не установлен — автообновлений безопасности не будет"
        return 1
    fi
    return 0
}

comp_os_update() {
    echo ">>> Полное обновление системы (apt). Вывод — на экран."
    if apt-get "${APT_WAIT[@]}" clean && apt-get "${APT_WAIT[@]}" update \
       && apt-get "${APT_WAIT[@]}" -y upgrade && apt-get "${APT_WAIT[@]}" -y dist-upgrade \
       && apt-get "${APT_WAIT[@]}" -y autoremove --purge; then
        echo "  Обновление завершено успешно."
        notify_telegram "🧰 ОС обновлена, ухожу в перезагрузку ($(date '+%H:%M:%S'))"
        echo "  Перезагрузка через 5 секунд (Ctrl+C — отменить)..."
        sleep 5
        reboot
    else
        echo "  [СБОЙ] apt-обновление завершилось с ошибкой — перезагрузка отменена."
        return 1
    fi
}
