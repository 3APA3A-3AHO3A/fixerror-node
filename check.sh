#!/bin/bash
# ЭТОТ ФАЙЛ СОБРАН АВТОМАТИЧЕСКИ ИЗ lib/*.sh — НЕ РЕДАКТИРУЙТЕ ЕГО ВРУЧНУЮ.
# Правки вносятся в lib/, затем: python3 build.py
# Любое изменение здесь будет затёрто при следующей сборке.
# Собрано из: 00-header.sh (блок настроек), 05-ui.sh, 07-probes.sh, 94-check.sh

# ##########################################################################
#  ДИАГНОСТИКА НОДЫ FixError (fixerror-node)
#
#  Скрипт НИЧЕГО НЕ МЕНЯЕТ. Только читает и рассказывает, что нашёл.
#  Это сознательное ограничение: его безопасно запускать на живой ноде
#  в любой момент, он не трогает ни конфиги, ни сервисы, ни фаервол.
#
#      curl -fsSL .../check.sh -o /tmp/check.sh
#      sudo bash /tmp/check.sh            быстрая проверка
#      sudo bash /tmp/check.sh --deep     + проверка, отдаёт ли панель набор этой ноде
#
#  То же самое есть в самом установщике: меню -> пункт 3. Код один и тот же,
#  этот файл собирается из lib/94-check.sh.
# ##########################################################################

set -o pipefail

# === НАСТРОЙКИ ===
REPO_RAW="https://raw.githubusercontent.com/3APA3A-3AHO3A/fixerror-node/main"
# Откуда скачивать сам установщик. Нужен, когда он запущен через bash <(curl ...):
# такой «файл» — временный канал, и перезапустить себя внутри tmux по нему нельзя.
SETUP_URL="$REPO_RAW/setup.sh"
# Ответы установки и копии того, что скрипт заменяет
INSTALL_STATE="/etc/fixerror-node/install.conf"
RH_BACKUP_DIR="/etc/fixerror-node/backup"
# Уведомления: один скрипт на панели и нодах (remnawave-notify) и его настройки
NOTIFY_ENV="/etc/remnawave-notify.env"
NOTIFY_BIN="/usr/local/sbin/remnawave-notify"
NOTIFY_WATCH_UNIT="/etc/systemd/system/remnawave-notify-watch.service"
NOTIFY_CRON="/etc/cron.d/remnawave-notify"
SETUP_LOG="/var/log/node-setup.log"
REPORT_FILE="/root/node-install-report.txt"
# Учётка и порт SSH не зашиты: их задаёт файл ответов, сохранённая установка
# или ответ на вопрос. Пустой порт — установщик предложит случайный.
SSH_PORT="${SSH_PORT:-}"
ADMIN_USER="${ADMIN_USER:-}"
# Каталоги nginx — переменными, чтобы тесты могли подставить временное дерево
NGINX_AVAIL="/etc/nginx/sites-available"
NGINX_ENABLED="/etc/nginx/sites-enabled"
# Признак живого стека IPv6 (переменной — для тестов)
RH_IPV6_PROC="/proc/sys/net/ipv6"
# Метка «этот файл писал установщик». По ней он отличает свой конфиг nginx от
# чужого сайта: чужой не перезаписывается без копии.
NGINX_MARK="# fixerror-node: конфиг ноды, перезаписывается установщиком"
# Наш дроп-ин с харденингом SSH. Имя 00-: читается первым и побеждает
# (sshd берёт первое встреченное значение). Переменной — для тестов.
SSH_HARDEN_FILE="/etc/ssh/sshd_config.d/00-hardening.conf"
SSHD_MAIN="/etc/ssh/sshd_config"
UFW_BEFORE="/etc/ufw/before.rules"
NODE_PORT="2222"        # порт, на который к ноде ходит панель
WARP_PORT="6000"        # локальный прокси-порт Cloudflare WARP
SELFSTEAL_PORT="9443"   # nginx для Reality self-steal (127.0.0.1, PROXY protocol)
PSIPHON_PORT="1080"     # SOCKS5 Psiphon (vps-psiphon), им пользуется Xray ноды
# Сторонние установщики выходов — прямо из их репозиториев на GitHub
WARP_NATIVE_URL="https://raw.githubusercontent.com/distillium/warp-native/main/install.sh"
PSIPHON_URL="https://raw.githubusercontent.com/Chara-Freedom/vps-psiphon/main/psiphon_install.sh"
# Ядро Xray ноды: своя сборка вместо Xray из образа (см. 61-xrayfork).
# Репозиторий и тег закреплены: смена ядра — осознанный шаг (меню, пункт
# 2 -> 30, там же выбор: официальный Xray-core или форк), а не то, что
# случается само при передеплое.
XRAY_FORK_REPO="${XRAY_FORK_REPO:-Medium1992/Xray-core-fork}"
XRAY_FORK_TAG="${XRAY_FORK_TAG:-v26.11.9-h2Flow-11}"
XRAY_FORK_BIN="/opt/remnanode/xray"
# Geo-базы для Xray внутри ноды (Loyalsoldier): каталог подключается в
# контейнер целиком, обновляет базы само ядро (блок geodata в профиле панели)
GEODATA_DIR="/opt/remnanode/geodata"
GEODATA_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download"
# Список заблокированного в РФ (runetfreedom, geosite-ru-only.dat): в ноде лежит
# как geosite-ru.dat, его читает правило ext:geosite-ru.dat:ru-blocked профилей
GEODATA_RU_URL="https://github.com/runetfreedom/russia-blocked-geosite/releases/latest/download/geosite-ru-only.dat"
# node-pull: нода забирает с панели wildcard-сертификат и сайт утилит
# Защита от проберов РКН: входящие соединения из госсетей и сетей сканеров
# (списки shadow-netlab/traffic-guard-lists) отбрасываются через ipset
RKN_BIN="/usr/local/sbin/rkn-block"
RKN_UNIT="/etc/systemd/system/rkn-block.service"
RKN_TIMER="/etc/systemd/system/rkn-block.timer"
RKN_RESTORE_UNIT="/etc/systemd/system/rkn-block-restore.service"
RKN_UFW_DROPIN="/etc/systemd/system/ufw.service.d/rkn-block.conf"
RKN_SAVE="/etc/fixerror-node/rkn-block.list"      # последние скачанные сети: из них наборы поднимаются при загрузке
RKN_ALLOW_FILE="/etc/fixerror-node/rkn-allow.txt"  # сети, которые не блокировать никогда
RKN_LISTS_URL="https://raw.githubusercontent.com/shadow-netlab/traffic-guard-lists/main/public"
RKN_LISTS="government_networks.list antiscanner.list skipa.list"
# Запасные источники (полные адреса через пробел): берутся, если скачались и
# не пустые; сбой запасного не мешает обновлению. Сейчас — первоисточник skipa
# (tread-lightly), с которого его берёт shadow-netlab: если тот перестанет
# обновляться, свежие сети придут отсюда.
RKN_EXTRA_URLS="https://raw.githubusercontent.com/tread-lightly/CyberOK_Skipa_ips/main/lists/skipa_cidr.txt"
# Журнал отброшенных: ядро пишет не больше RKN_LOG_LIMIT записей (сам DROP не
# ограничен), rsyslog складывает их в отдельный файл, logrotate его режет
RKN_LOG_PREFIX="[RKN-BLOCK] "
RKN_LOG_LIMIT="10/min"
RKN_LOG_BURST="20"
RKN_LOG_FILE="/var/log/rkn-block.log"
RKN_RSYSLOG_CONF="/etc/rsyslog.d/21-rkn-block.conf"
RKN_LOGROTATE_CONF="/etc/logrotate.d/rkn-block"
UFW_BEFORE6="/etc/ufw/before6.rules"
# Сети CDN-провайдера по умолчанию: на CDN-нодах клиенты приходят с них, и
# если списки РКН их когда-нибудь заденут, нода останется без клиентов
CDN_RKN_ALLOW_DEFAULT="${CDN_RKN_ALLOW_DEFAULT:-}"   # задаётся в файле ответов (CDN_RKN_ALLOW_DEFAULT)
# Свой xray-клиент на нодах в РФ: через него ходят Telegram-уведомления ноды
# (api.telegram.org из РФ закрыт). Конфиг — «Автовыбор» из подписки FixErrorVPN,
# обновляется таймером. Слушает только 127.0.0.1.
XRAYC_BIN="/usr/local/bin/xray"
XRAYC_CFG="/usr/local/etc/xray/config.json"
XRAYC_UNIT="/etc/systemd/system/xray.service"
XRAYC_DROPIN="/etc/systemd/system/xray.service.d/20-geodata.conf"
XRAYC_SUB_FILE="/etc/fixerror-node/xray-sub.url"     # ссылка подписки (секрет, 600)
XRAYC_UPDATER="/usr/local/sbin/xray-sub-update"
XRAYC_SUB_UNIT="/etc/systemd/system/xray-sub-update.service"
XRAYC_SUB_TIMER="/etc/systemd/system/xray-sub-update.timer"
XRAYC_REL_URL="https://github.com/XTLS/Xray-core/releases/latest/download"
XRAYC_PROXY="socks5h://127.0.0.1:10808"

NODE_PULL_BIN="/usr/local/sbin/node-pull"
NODE_PULL_DIR="/etc/node-pull"
NODE_PULL_UNIT="/etc/systemd/system/node-pull.service"
NODE_PULL_TIMER="/etc/systemd/system/node-pull.timer"
NODE_PULL_USER="node-pull"
NODE_PULL_BUNDLE="/var/lib/node-pull/bundle.tar.gz"   # путь к набору на панели
NGINX_SSL="/etc/nginx/ssl"
STUB_ROOT="/var/www/stub"
# Сайт на Reality-нодах: имена, на которые отвечает self-steal.
# Своих доменов в скрипте нет: STUB_NAMES задаётся в файле ответов или вопросом.
STUB_NAMES_DEFAULT=""
# CDN-нода: путь и порт XHTTP за CDN
CDN_PATH_DEFAULT=""            # путь XHTTP за CDN — только из файла ответов или вопроса
CDN_XHTTP_PORT_DEFAULT="4443"
# Шаблоны, общие для всех нод
SYSCTL_FILE="/etc/sysctl.d/99-vpn-tune.conf"
# RPS/RFS: раздача приёма сети по ядрам (40-system.sh, comp_rps)
RPS_BIN="/usr/local/sbin/fixerror-rps"
RPS_UNIT="/etc/systemd/system/fixerror-rps.service"
FAIL2BAN_JAIL="/etc/fail2ban/jail.local"
# Группа, по которой скрипт узнаёт учётки ИИ-агентов (Claude и др. через MCP)
AGENT_GROUP="ai-agents"
# apt с версии 2.0 умеет сам ждать освобождения блокировки dpkg. Без этого на
# свежем сервере установщик встречался с первым после загрузки
# unattended-upgrades, падал на первой же команде — и за ним рушилось всё,
# что зависит от пакетов: нода, nginx, fail2ban, docker.
# confdef/confold: если файл настроек пакета менялся (sshd_config, например),
# dpkg не спрашивает «чей оставить», а оставляет наш. Без этого обновление
# без терминала падало на вопросе, на который некому ответить.
APT_WAIT=(-o DPkg::Lock::Timeout=600
          -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)
# Пакеты из apt — один список на установку и на отчёт о версиях
APT_PACKAGES="sudo curl wget unzip git tmux cron ufw fail2ban python3-systemd socat jq nginx openssl dnsutils chrony iproute2 iputils-ping iperf3 btop ncdu etckeeper vnstat mtr-tiny lynis prometheus-node-exporter"
# =================

if locale -a 2>/dev/null | grep -qix 'C\.UTF-*8'; then export LC_ALL=C.UTF-8; fi

# ##########################################################################
#  ОФОРМЛЕНИЕ
#  Палитра, заголовки, строки-состояния и спиннер с таймером.
#
#  Зачем отдельный модуль: до него каждый шаг печатал ANSI-коды прямо в тексте,
#  и вывод выглядел по-разному в установке, диагностике и починке. Здесь один
#  набор примитивов на всё, и он сам решает, можно ли красить.
#
#  Красим только если вывод действительно в терминал. При перенаправлении в
#  файл или в конвейер (`| tee`, `> log`) escape-последовательности превратили
#  бы лог в мусор, поэтому там все C_* пустые, а спиннер печатает одну строку.
#  Уважается общепринятая переменная NO_COLOR.
# ##########################################################################

RH_TTY=""
[[ -t 1 ]] && RH_TTY=1

# UTF-8 нужен для рамок и кадров спиннера. Без него — ASCII, но всё читается.
RH_UTF=""
case "${LC_ALL:-}${LC_CTYPE:-}${LANG:-}" in *[Uu][Tt][Ff]*) RH_UTF=1 ;; esac

if [[ -n "$RH_TTY" && -z "${NO_COLOR:-}" && -z "${RH_NO_COLOR:-}" ]]; then
    # 256 цветов там, где они есть: приглушённые оттенки читаются лучше базовых
    if [[ "$(tput colors 2>/dev/null || echo 8)" -ge 256 ]]; then
        C_ACC=$'\033[38;5;80m'    # бирюзовый — акцент, заголовки, активный шаг
        C_OK=$'\033[38;5;78m'     # зелёный
        C_WARN=$'\033[38;5;179m'  # песочный
        C_ERR=$'\033[38;5;203m'   # коралловый
        C_DIM=$'\033[38;5;245m'   # серый — второстепенное
    else
        C_ACC=$'\033[36m'; C_OK=$'\033[32m'; C_WARN=$'\033[33m'
        C_ERR=$'\033[31m'; C_DIM=$'\033[90m'
    fi
    C_B=$'\033[1m'; C_R=$'\033[0m'
else
    C_ACC=""; C_OK=""; C_WARN=""; C_ERR=""; C_DIM=""; C_B=""; C_R=""
fi

# Символы состояния и рамок
if [[ -n "$RH_UTF" ]]; then
    S_OK="✓"; S_ERR="✗"; S_WARN="!"; S_SKIP="–"; S_DOT="•"; S_H="─"
    RH_FRAMES=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
else
    S_OK="OK"; S_ERR="XX"; S_WARN="!!"; S_SKIP="--"; S_DOT="*"; S_H="-"
    RH_FRAMES=('|' '/' '-' '\')
fi

# Ширина: узкий терминал не растягиваем, широкий не распускаем до края
ui_width() {
    local w="${COLUMNS:-0}"
    [[ "$w" -lt 20 ]] && w=$(tput cols 2>/dev/null || echo 78)
    [[ "$w" -lt 52 ]] && w=52
    [[ "$w" -gt 76 ]] && w=76
    echo "$w"
}

# Подгонка строки под ширину колонки ПО СИМВОЛАМ.
# printf считает точность (%-42.42s) в байтах, а кириллица двухбайтовая —
# метка обрезалась по середине буквы и превращалась в «обновляю списо?».
ui_fit() {
    local s="$1" n="$2" pad
    if [[ "${#s}" -gt "$n" ]]; then
        s="${s:0:n-1}…"
    fi
    pad=$(( n - ${#s} ))
    printf '%s' "$s"
    (( pad > 0 )) && printf '%*s' "$pad" ''
    return 0
}

ui_rule() {
    local w; w=$(ui_width); local line=""
    while [[ "${#line}" -lt "$w" ]]; do line+="$S_H"; done
    printf '%s%s%s\n' "$C_DIM" "$line" "$C_R"
    return 0
}

# Шапка: заголовок между двумя линиями, с необязательным подзаголовком
ui_title() {
    echo
    ui_rule
    printf '%s%s  %s%s\n' "$C_B" "$C_ACC" "$1" "$C_R"
    [[ -n "${2:-}" ]] && printf '%s  %s%s\n' "$C_DIM" "$2" "$C_R"
    ui_rule
    return 0
}

ui_section() { printf '\n%s%s%s %s%s\n' "$C_B" "$C_ACC" "$S_DOT" "$1" "$C_R"; return 0; }

ui_ok()   { printf '  %s%s%s  %s\n' "$C_OK"   "$S_OK"   "$C_R" "$*"; return 0; }
ui_err()  { printf '  %s%s%s  %s\n' "$C_ERR"  "$S_ERR"  "$C_R" "$*"; return 0; }
ui_warn() { printf '  %s%s%s  %s\n' "$C_WARN" "$S_WARN" "$C_R" "$*"; return 0; }
ui_skip() { printf '  %s%s  %s%s\n' "$C_DIM"  "$S_SKIP" "$*" "$C_R"; return 0; }
ui_info() { printf '     %s%s%s\n' "$C_DIM" "$*" "$C_R"; return 0; }
ui_note() { printf '  %s\n' "$*"; return 0; }

# Ключ-значение ровной колонкой. Длина считается в символах, а не байтах —
# при кириллице иначе колонки разъезжаются.
ui_kv() {
    local key="$1"; shift
    local pad=$(( 22 - ${#key} )); (( pad < 1 )) && pad=1
    printf '  %s%s%s%*s%s\n' "$C_DIM" "$key" "$C_R" "$pad" "" "$*"
    return 0
}

# Печать сводки шагов. SUMMARY хранит текстовые метки «[ OK ]» / «[СБОЙ]» /
# «[проп.]» — они же уходят в файл отчёта, а на экран рисуем значками.
ui_summary() {
    local line rest
    for line in "$@"; do
        rest="${line#*]}"
        while [[ "$rest" == " "* ]]; do rest="${rest# }"; done
        case "$line" in
            '[ OK ]'*) printf '  %s%s%s  %s\n' "$C_OK"  "$S_OK"   "$C_R" "$rest" ;;
            '[СБОЙ]'*) printf '  %s%s%s  %s\n' "$C_ERR" "$S_ERR"  "$C_R" "$rest" ;;
            *)         printf '  %s%s  %s%s\n' "$C_DIM" "$S_SKIP" "$rest" "$C_R" ;;
        esac
    done
    return 0
}

# Сколько шагов упало
ui_fail_count() {
    local line n=0
    for line in "$@"; do
        [[ "$line" == '[СБОЙ]'* ]] && n=$(( n + 1 ))
    done
    echo "$n"
    return 0
}

# ##########################################################################
#  ЗОНДЫ
#  Проверки состояния сервера, которые ТОЛЬКО ЧИТАЮТ. Общие для установщика и
#  диагностики: check.sh собирается и из этого модуля, и тест следит, чтобы
#  сюда не просочилось ничего пишущего.
# ##########################################################################

# IPv6 выключен: стека нет в ядре или его выключает наш sysctl-шаблон.
ipv6_off_or_pending() {
    [[ ! -d "$RH_IPV6_PROC" ]] && return 0
    grep -qE '^[[:space:]]*net\.ipv6\.conf\.all\.disable_ipv6[[:space:]]*=[[:space:]]*1' "$SYSCTL_FILE" 2>/dev/null && return 0
    return 1
}

# Включённые сайты nginx, которые слушают [::]. Без IPv6 такой сайт может не
# подняться — стоковый default установщик поэтому удаляет.
nginx_ipv6_listeners() {
    local f
    for f in "$NGINX_ENABLED"/*; do
        [[ -e "$f" ]] || continue
        grep -qE '^[[:space:]]*listen[[:space:]]+\[::\]' "$f" 2>/dev/null && basename "$f"
    done
    return 0
}

# Основной интерфейс — тот, через который идёт маршрут по умолчанию
default_iface() {
    ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}'
    return 0
}

# Сколько сетей в наборе ipset защиты от проберов РКН (0 — набора нет)
rkn_set_count() {
    local n
    n=$(ipset list -t "$1" 2>/dev/null | awk -F': *' '/^Number of entries/{print $2}')
    echo "${n:-0}"
    return 0
}

# Строки правил против торрентов в before.rules ufw (сколько их там)
torrent_rules_count() {
    local n
    n=$(grep -c -- '--algo bm --from 0 --to 300 --string' "$UFW_BEFORE" 2>/dev/null)
    echo "${n:-0}"
    return 0
}

if [[ "$EUID" -ne 0 ]]; then
    # "sudo bash <(curl ...)" не работает: sudo закрывает лишние дескрипторы
    echo "Нужны права root. Запускать так:"
    echo
    echo "  curl -fsSL https://raw.githubusercontent.com/3APA3A-3AHO3A/fixerror-node/main/check.sh -o /tmp/check.sh"
    echo "  sudo bash /tmp/check.sh"
    echo
    exit 1
fi

# ##########################################################################
#  ДИАГНОСТИКА НОДЫ
#
#  Функция rh_check НИЧЕГО НЕ МЕНЯЕТ — только читает и рассказывает, что нашла.
#  Это сознательное ограничение, и оно проверяется тестом, а не обещанием:
#  диагностику запускают на живой ноде посреди рабочего дня.
#
#  Живёт здесь, а не в отдельном файле, чтобы на сервер приезжал ОДИН скрипт:
#  меню -> «Диагностика», и всё. Из этого же модуля сборщик делает
#  самостоятельный check.sh для тех, кому нужна только проверка.
# ##########################################################################

# Значки и цвета — общие с установщиком (lib/05-ui.sh), чтобы диагностика
# не выглядела отдельной программой.
rhc_ok()   { ui_ok "$*"; }
rhc_warn() { ui_warn "$*"; rhc_warnings=$((rhc_warnings+1)); return 0; }
rhc_bad()  { ui_err "$*";  rhc_problems=$((rhc_problems+1)); return 0; }
rhc_info() { ui_info "$*"; }
rhc_sect() { ui_section "$*"; }
# Один и тот же совет («меню, пункт 4») выдают несколько проверок — показываем его один раз
rhc_fix()  { local f; for f in ${rhc_fixes[@]+"${rhc_fixes[@]}"}; do [[ "$f" == "$*" ]] && return 0; done; rhc_fixes+=("$*"); }

# Порты, на которых сейчас слушает SSH. При socket-активации слушателем
# выступает systemd, поэтому его тоже засчитываем.
rhc_ports()     { ss -H -ltnp 2>/dev/null | grep -E 'users:\(\("(sshd|systemd)"' \
                  | awk '{print $4}' | sed 's/.*://' | sort -un; return 0; }
rhc_listening() { ss -H -ltn 2>/dev/null | awk '{print $4}' | sed 's/.*://' | sort -un; return 0; }
rhc_hasport()   { grep -qx "$1" <<< "$(rhc_listening)"; }
rhc_perm()      { stat -c '%a' "$1" 2>/dev/null || echo "?"; }
# grep -c при нуле совпадений печатает "0" И возвращает ненулевой код.
# Из-за этого "|| echo 0" дописывал второй ноль, получалось "0\n0",
# и арифметическое сравнение падало с syntax error.
rhc_num()       { local v; v=$(printf '%s' "${1:-}" | head -1 | tr -cd '0-9'); echo "${v:-0}"; }

# rh_check [--deep]   — вызывать ТОЛЬКО в подоболочке: ( rh_check )
rh_check() {
    # Диагностика перебирает десятки проверок, половина из которых штатно
    # возвращает ненулевой код. Внутри установщика это поймал бы ERR-трап.
    set +e
    trap - ERR

    local rhc_problems=0 rhc_warnings=0
    local rhc_fixes=()
    local rhc_deep="" rhc_compose="/opt/remnanode/docker-compose.yml"
    [[ "${1:-}" == "--deep" ]] && rhc_deep=1

    if [[ "$EUID" -ne 0 ]]; then
        echo "Нужны права root."
        return 1
    fi

    ui_title "Диагностика ноды" "$(date '+%Y-%m-%d %H:%M:%S %Z') · ничего не меняется"

    # ----------------------------------------------------------------------
    rhc_sect "Система"
    # ----------------------------------------------------------------------
    rhc_info "$(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") | ядро $(uname -r)"
    rhc_info "хост $(hostname) | uptime $(uptime -p 2>/dev/null || echo '?')"
    rhc_info "внешний IP: $(curl -fs --max-time 8 https://api.ipify.org 2>/dev/null || echo 'не определился')"

    local rhc_tz rhc_sync
    rhc_tz=$(timedatectl show -p Timezone --value 2>/dev/null)
    rhc_sync=$(timedatectl show -p NTPSynchronized --value 2>/dev/null)
    if [[ "$rhc_tz" == "Etc/UTC" || "$rhc_tz" == "UTC" ]]; then
        rhc_ok "часовой пояс UTC"
    else
        rhc_warn "часовой пояс ${rhc_tz:-?}, а на всех серверах UTC"
        rhc_fix "время: меню, пункт 2 -> 21"
    fi
    if [[ "$rhc_sync" == "yes" ]]; then
        rhc_ok "время синхронизировано"
    else
        rhc_warn "время не синхронизировано (NTP)"
        rhc_fix "время: меню, пункт 2 -> 21"
    fi

    if [[ -f "$INSTALL_STATE" ]]; then
        rhc_ok "install.conf найден — нода ставилась этим скриптом"
        # shellcheck disable=SC1090
        source "$INSTALL_STATE" 2>/dev/null || true
    else
        # Не проблема: установщик умеет вычитывать настройки с самого сервера,
        # а файл создаётся при первой же правке через меню.
        rhc_info "нет $INSTALL_STATE — нода ставилась ранней версией"
        rhc_info "настройки будут вычитаны с сервера; файл появится после первой правки через меню"
    fi
    local rhc_np="${NODE_PORT:-2222}"

    if [[ -z "$(swapon --show 2>/dev/null)" ]]; then
        rhc_warn "swap не подключён"
        rhc_fix "swap: меню, пункт 2 -> 7"
    else
        # Ноды должны быть одинаковыми: установщик делает swap 2 ГБ, а уже имеющийся
        # (от хостера) пропускает — так на части нод оказывался swap 512 МБ или 1 ГБ.
        local rhc_swap_mb
        rhc_swap_mb=$(awk '/^SwapTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo 2>/dev/null)
        if [[ "${rhc_swap_mb:-0}" -lt 1900 ]]; then
            rhc_warn "swap ${rhc_swap_mb} МБ — меньше 2 ГБ, как на остальных нодах"
            rhc_fix "swap: меню, пункт 2 -> 7 (доведёт до 2 ГБ без перезагрузки)"
        else
            rhc_ok "swap: $(swapon --show=SIZE --noheadings 2>/dev/null | tr -d ' \n')"
        fi
    fi
    # Флаги процессора, которые хостер отдаёт VM. Xray (Go) шифрует AES-GCM
    # аппаратно только при aes + pclmulqdq: без них REALITY считается программно
    # и CPU на мегабит в разы выше. ChaCha20 (его Hysteria выбирает без
    # аппаратного AES) быстрый только при avx2 + bmi2. Чинится только у хостера:
    # тип CPU host или проброс флагов (нужна перезагрузка VM).
    if [[ "$(uname -m)" == "x86_64" && -r /proc/cpuinfo ]]; then
        local rhc_cpuflags rhc_f rhc_missing=""
        rhc_cpuflags=" $(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null | cut -d: -f2) "
        for rhc_f in aes pclmulqdq avx2 bmi2; do
            [[ "$rhc_cpuflags" == *" $rhc_f "* ]] || rhc_missing+=" $rhc_f"
        done
        if [[ -n "$rhc_missing" ]]; then
            rhc_warn "у CPU нет флагов:$rhc_missing ($(grep -m1 '^model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2 | sed 's/^ *//'))"
            if [[ "$rhc_missing" == *pclmulqdq* || "$rhc_missing" == *" aes"* ]]; then
                rhc_info "без aes/pclmulqdq xray шифрует AES-GCM программно: REALITY ест в разы больше CPU"
            fi
            if [[ "$rhc_missing" == *avx2* || "$rhc_missing" == *bmi2* ]]; then
                rhc_info "без avx2/bmi2 медленный ChaCha20: дороже Hysteria"
            fi
            rhc_fix "CPU: попросить хостера тип CPU host или проброс флагов$rhc_missing (перезагрузка VM)"
        else
            rhc_ok "CPU: есть aes, pclmulqdq, avx2, bmi2 (аппаратное шифрование)"
        fi
    fi
    local rhc_failed
    rhc_failed=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | tr '\n' ' ')
    if [[ -n "${rhc_failed// /}" ]]; then
        rhc_warn "службы в состоянии failed: $rhc_failed"
        rhc_fix "причина: systemctl status <служба>; после исправления — systemctl reset-failed"
    else
        rhc_ok "служб в состоянии failed нет"
    fi
    local rhc_jmax
    rhc_jmax=$(systemd-analyze cat-config systemd/journald.conf 2>/dev/null \
        | grep -E '^[[:space:]]*SystemMaxUse=' | tail -1 | cut -d= -f2)
    if [[ "$rhc_jmax" == "1G" ]]; then
        rhc_ok "журнал systemd: до 1 ГБ"
    else
        rhc_warn "журнал systemd: лимит ${rhc_jmax:-не задан}, а по образцу 1 ГБ (другой дроп-ин в journald.conf.d перебивает 99-size.conf?)"
        rhc_fix "журнал: меню, пункт 2 -> 14"
    fi
    if systemctl is-active --quiet prometheus-node-exporter 2>/dev/null; then
        rhc_ok "node_exporter работает (графики сервера в Grafana)"
        # Кому открыт 9100. Совпадение с IP панели нормально, только если
        # мониторинг стоит на ней; у ноды резервной панели это ошибка установки.
        local rhc_mon rhc_monfw
        rhc_mon=$(grep -m1 -E '^MONITOR_IP=' "$INSTALL_STATE" 2>/dev/null | cut -d= -f2 | tr -d "'\" ")
        rhc_monfw=$(ufw status 2>/dev/null | grep -E '^9100(/tcp)?[[:space:]]' \
                    | grep -oE '[0-9]{1,3}(\.[0-9]{1,3}){3}' | sort -u | tr '\n' ' ' | sed 's/ $//')
        if [[ -z "$rhc_monfw" ]]; then
            rhc_info "9100 в ufw ни для кого не открыт — мониторинг графики сервера не получит"
        elif [[ -n "$rhc_mon" && " $rhc_monfw " != *" $rhc_mon "* ]]; then
            rhc_warn "9100 открыт для $rhc_monfw, а сервер мониторинга в настройках — $rhc_mon"
            rhc_fix "9100: поправить MONITOR_IP в $INSTALL_STATE, затем меню, пункт 2 -> 5 (UFW)"
        else
            rhc_info "9100 (node_exporter) открыт только для: $rhc_monfw — это должен быть сервер мониторинга"
        fi
    else
        rhc_warn "node_exporter не работает — графиков сервера в Grafana не будет"
        rhc_fix "node_exporter: sudo apt install prometheus-node-exporter"
    fi
    # Выходы ноды (WARP, warp-cli, Psiphon) — для алерта мониторинга «Выход не работает на ноде»
    if [[ -f /etc/cron.d/rwmon-egress ]]; then
        local rhc_eg=/var/lib/prometheus/node-exporter/rwmon-egress.prom rhc_down
        if [[ -f "$rhc_eg" && $(( $(date +%s) - $(stat -c %Y "$rhc_eg") )) -lt 300 ]]; then
            rhc_down=$(sed -n 's/^rwmon_egress_up{egress="\([a-z]*\)"} 0$/\1/p' "$rhc_eg" | tr '\n' ' ')
            if [[ -n "$rhc_down" ]]; then
                rhc_warn "не работают выходы: $rhc_down(файл $rhc_eg)"
            else
                rhc_ok "выходы ноды работают, результат уходит в мониторинг (cron rwmon-egress)"
            fi
        else
            rhc_warn "cron rwmon-egress есть, но результата за 5 минут нет ($rhc_eg)"
            rhc_fix "проверка выходов: меню, пункт 2 -> 31"
        fi
    else
        rhc_warn "нет cron rwmon-egress — мониторинг не узнает, если WARP или Psiphon на ноде перестанут работать"
        rhc_fix "проверка выходов: меню, пункт 2 -> 31"
    fi
    if command -v warp-cli >/dev/null 2>&1; then
        if [[ -f /etc/cron.d/warp-watchdog && -x /usr/local/sbin/warp-watchdog ]]; then
            rhc_ok "сторож WARP стоит (cron warp-watchdog)"
        else
            rhc_warn "нет сторожа WARP — если warp-cli зависнет, сам он не вернётся"
            rhc_fix "сторож WARP: меню, пункт 2 -> 32 или sudo bash setup.sh --warp-watchdog"
        fi
    fi
    if [[ -f /etc/cron.d/finwait-reaper && -x /usr/local/sbin/finwait-reaper ]]; then
        rhc_ok "чистка мёртвых FIN-WAIT-2 стоит (cron finwait-reaper)"
    else
        rhc_warn "нет чистки мёртвых FIN-WAIT-2 — брошенные клиентами сокеты Xray копятся тысячами"
        rhc_fix "чистка FIN-WAIT-2: меню, пункт 2 -> 33 или sudo bash setup.sh --finwait"
    fi

    # ----------------------------------------------------------------------
    rhc_sect "SSH"
    # ----------------------------------------------------------------------
    local rhc_inc rhc_hard="$SSH_HARDEN_FILE" rhc_conflict
    rhc_inc=$(grep -nE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' \
              /etc/ssh/sshd_config 2>/dev/null | head -1 | cut -d: -f1)

    if [[ -z "$rhc_inc" ]]; then
        if [[ -f "$rhc_hard" ]]; then
            rhc_bad "файл харденинга есть, но sshd_config его НЕ ЧИТАЕТ — настройки не применены"
            rhc_fix "SSH: меню, пункт 4 (починка) — вернёт Include и перезальёт харденинг"
        else
            rhc_info "sshd_config.d не подключён, и файла харденинга нет"
        fi
    else
        rhc_ok "sshd_config читает каталог sshd_config.d (строка $rhc_inc)"
        # sshd берёт ПЕРВОЕ встреченное значение. Если Include стоит не в начале,
        # директивы выше него побеждают — и харденинг применяется лишь частично.
        rhc_conflict=$(awk -v n="$rhc_inc" \
            'NR<n && /^[[:space:]]*(PermitRootLogin|PasswordAuthentication)[[:space:]]/ {print "    строка "NR": "$0}' \
            /etc/ssh/sshd_config 2>/dev/null)
        if [[ -n "$rhc_conflict" ]]; then
            rhc_bad "выше Include заданы настройки, которые перебивают харденинг:"
            echo "$rhc_conflict"
            rhc_info "sshd берёт первое встреченное значение, поэтому файл харденинга ниже игнорируется"
            rhc_fix "SSH: меню, пункт 4 (починка) — закомментирует эти строки"
        fi
    fi

    # Дроп-ины читаются по алфавиту, и между ними действует тот же принцип.
    # Хостеры кладут файлы вида 00-*.conf — они сортируются раньше нашего.
    local rhc_f rhc_base rhc_early=""
    for rhc_f in /etc/ssh/sshd_config.d/*.conf; do
        [[ -e "$rhc_f" ]] || continue
        rhc_base=$(basename "$rhc_f")
        [[ "$rhc_base" < "$(basename "$SSH_HARDEN_FILE")" ]] || continue
        grep -qE '^[[:space:]]*(PermitRootLogin|PasswordAuthentication|KbdInteractiveAuthentication|ChallengeResponseAuthentication)[[:space:]]' \
             "$rhc_f" || continue
        rhc_early+=" $rhc_base"
    done
    if [[ -n "$rhc_early" ]]; then
        rhc_bad "чужие дроп-ины читаются раньше нашего и перебивают харденинг:$rhc_early"
        rhc_info "такое оставляет хостер после ремонта сервера — настройки возвращаются к своим"
        rhc_fix "SSH: меню, пункт 4 (починка) — закомментирует эти строки и перезапустит sshd"
    fi

    if [[ -f "$rhc_hard" ]]; then
        rhc_ok "файл харденинга на месте"
    else
        rhc_bad "нет $rhc_hard — харденинг SSH на этой ноде не применялся"
        rhc_fix "SSH: меню, пункт 2 -> 8 (первичный харденинг спросит ключ)"
    fi

    local rhc_cfgport rhc_live
    rhc_cfgport=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')
    rhc_live=$(rhc_ports | tr '\n' ' ')
    rhc_info "порт в конфиге: ${rhc_cfgport:-?} | слушает сейчас: ${rhc_live:-никто}"
    if [[ -n "$rhc_cfgport" ]] && grep -qx "$rhc_cfgport" <<< "$(rhc_ports)"; then
        rhc_ok "sshd слушает тот порт, что указан в конфиге"
    elif [[ -n "$rhc_live" ]]; then
        rhc_warn "порт из конфига не совпадает с рабочим — настройки применятся после перезагрузки"
    else
        rhc_bad "sshd не слушает вообще ничего"
    fi

    local rhc_root rhc_pass
    rhc_root=$(sshd -T 2>/dev/null | awk '/^permitrootlogin /{print $2}')
    rhc_pass=$(sshd -T 2>/dev/null | awk '/^passwordauthentication /{print $2}')
    if [[ -z "$rhc_root$rhc_pass" ]]; then
        if [[ ! -d /run/sshd ]] && systemctl is-active --quiet ssh.socket 2>/dev/null; then
            # Диагностика ничего не меняет, поэтому каталог не создаём, а объясняем
            rhc_warn "настройки sshd не прочитать: SSH запущен по требованию (ssh.socket), а без /run/sshd sshd -T не работает — это не поломка"
        else
            rhc_warn "не удалось прочитать настройки sshd (sshd -T) — sshd не установлен?"
        fi
    else
        if [[ "$rhc_root" == "no" ]]; then
            rhc_ok "вход под root запрещён"
        else
            rhc_bad "вход под root разрешён ($rhc_root)"
            rhc_fix "SSH: меню, пункт 4 (починка)"
        fi
        if [[ "$rhc_pass" == "no" ]]; then
            rhc_ok "вход по паролю запрещён"
        else
            rhc_bad "вход по паролю разрешён ($rhc_pass)"
            rhc_fix "SSH: меню, пункт 4 (починка)"
        fi
    fi

    local rhc_home rhc_keys
    if [[ -n "${ADMIN_USER:-}" ]] && id "$ADMIN_USER" &>/dev/null; then
        rhc_home=$(getent passwd "$ADMIN_USER" | cut -d: -f6)
        rhc_keys=$(rhc_num "$(grep -cvE '^[[:space:]]*(#|$)' "$rhc_home/.ssh/authorized_keys" 2>/dev/null)")
        if [[ "$rhc_keys" -gt 0 ]]; then
            rhc_ok "у $ADMIN_USER ключей: $rhc_keys"
        else
            rhc_bad "у $ADMIN_USER нет ни одного SSH-ключа"
        fi
    fi

    # Учётки ИИ-агентов: узнаются по группе, а не по имени
    local rhc_agents rhc_a
    rhc_agents=$(getent group "$AGENT_GROUP" 2>/dev/null | cut -d: -f4 | tr ',' ' ')
    if [[ -z "$rhc_agents" ]]; then
        rhc_info "учёток ИИ-агентов нет"
    fi
    for rhc_a in $rhc_agents; do
        rhc_home=$(getent passwd "$rhc_a" | cut -d: -f6)
        rhc_keys=$(rhc_num "$(grep -cvE '^[[:space:]]*(#|$)' "$rhc_home/.ssh/authorized_keys" 2>/dev/null)")
        if [[ "$rhc_keys" -eq 0 ]]; then
            rhc_warn "учётка агента $rhc_a без ключей — войти в неё нельзя"
        elif [[ -f "/etc/sudoers.d/91-agent-$rhc_a" ]]; then
            rhc_ok "учётка ИИ-агента $rhc_a: ключей $rhc_keys, sudo есть"
        else
            rhc_warn "учётка ИИ-агента $rhc_a без sudo — чинить и ставить ничего не сможет"
            rhc_fix "агент: меню, пункт 2 -> 24"
        fi
    done

    # Ключи сервера от образа хостера (одинаковые у всех его серверов)
    local rhc_f rhc_c rhc_tpl=""
    for rhc_f in /etc/ssh/ssh_host_*_key.pub; do
        [[ -e "$rhc_f" ]] || continue
        rhc_c=$(awk '{print $3}' "$rhc_f"); rhc_c="${rhc_c#*@}"
        [[ -z "$rhc_c" || "$rhc_c" == "$(hostname)" || "$rhc_c" == "$(hostname -s)" ]] && continue
        rhc_tpl+=" $(basename "$rhc_f" .pub)"
    done
    if [[ -n "$rhc_tpl" && ! -f /etc/fixerror-node/hostkeys.done ]]; then
        rhc_warn "ключи сервера, похоже, от образа хостера (подписаны чужим именем):$rhc_tpl"
        rhc_fix "ключи сервера: полная установка перевыпустит их (шаг «Ключи сервера»)"
    fi

    # ----------------------------------------------------------------------
    rhc_sect "Фаервол"
    # ----------------------------------------------------------------------
    local rhc_p rhc_ipv6
    if ufw status 2>/dev/null | head -1 | grep -q 'active'; then
        rhc_ok "ufw включён"
        for rhc_p in $(rhc_ports); do
            if ufw status 2>/dev/null | grep -qE "(^| )$rhc_p/tcp"; then
                rhc_ok "SSH-порт $rhc_p открыт в ufw"
            else
                rhc_bad "SSH-порт $rhc_p НЕ открыт в ufw — после разрыва сессии не зайти"
                rhc_fix "ufw: ufw limit $rhc_p/tcp"
            fi
        done
        if ufw status 2>/dev/null | grep -q "$rhc_np"; then
            rhc_ok "порт ноды $rhc_np есть в правилах"
        else
            rhc_bad "порт ноды $rhc_np не открыт — панель не достучится"
            rhc_fix "ufw: меню, пункт 2 -> 5"
        fi
        # TCP-порты, которые слушает ядро ноды на всех адресах, но которых нет в
        # ufw: клиенты на них не достучатся. Только TCP: UDP-сокеты ядро держит
        # и для исходящих соединений на случайных портах, и отличить по ним
        # входящий порт (Hysteria2) от исходящего снаружи нельзя.
        local rhc_l rhc_closed=""
        while read -r rhc_l; do
            [[ -z "$rhc_l" ]] && continue
            ufw status 2>/dev/null | grep -qE "^${rhc_l}([[:space:]]|$)" && continue
            # ufw allow 443 (без протокола) открывает и tcp, и udp
            ufw status 2>/dev/null | grep -qE "^${rhc_l%/*}([[:space:]]|$)" && continue
            rhc_closed+=" $rhc_l"
        done < <(ss -H -lntp 2>/dev/null | sed 's/^/tcp /' | grep -E 'users:\(\("(rw-core|xray)"' \
                 | awk '$5 ~ /^(0\.0\.0\.0|\*|\[::\]):/ {split($5,a,":"); print a[length(a)] "/" $1}' | sort -u)
        if [[ -n "$rhc_closed" ]]; then
            rhc_warn "ядро ноды слушает TCP-порты, закрытые фаерволом:$rhc_closed — клиенты на них не подключатся"
            rhc_fix "ufw: sudo ufw allow <порт>/<tcp|udp> (учтите: шаг UFW при переустановке сбросит ручные правила)"
        fi
        # Заполненность таблицы соединений: при переполнении ядро молча
        # отбрасывает новые подключения клиентов
        local rhc_ct rhc_ctmax
        rhc_ct=$(rhc_num "$(cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null)")
        rhc_ctmax=$(rhc_num "$(cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null)")
        if [[ "$rhc_ctmax" -gt 0 ]]; then
            if (( rhc_ct * 100 / rhc_ctmax >= 80 )); then
                rhc_bad "таблица соединений заполнена на $(( rhc_ct * 100 / rhc_ctmax ))% ($rhc_ct из $rhc_ctmax) — скоро начнутся отказы клиентам"
                rhc_fix "conntrack: меню, пункт 2 -> 6 (Sysctl-тюнинг поднимет лимит)"
            elif [[ "$rhc_ctmax" -lt 262144 ]]; then
                rhc_warn "лимит таблицы соединений $rhc_ctmax (занято $rhc_ct) — для VPN-ноды мало"
                rhc_fix "conntrack: меню, пункт 2 -> 6 (Sysctl-тюнинг)"
            else
                rhc_ok "таблица соединений: занято $rhc_ct из $rhc_ctmax"
            fi
            # Лимиты conntrack встают, только если модуль загружен раньше sysctl
            # (modules-load): иначе в файле одно, а в ядре другое.
            local rhc_cte rhc_cte_want
            rhc_cte=$(rhc_num "$(cat /proc/sys/net/netfilter/nf_conntrack_tcp_timeout_established 2>/dev/null)")
            rhc_cte_want=$(rhc_num "$(sed -n 's/^net\.netfilter\.nf_conntrack_tcp_timeout_established[[:space:]]*=[[:space:]]*//p' "$SYSCTL_FILE" 2>/dev/null)")
            if [[ ! -f /etc/modules-load.d/conntrack.conf || ( "$rhc_cte_want" -gt 0 && "$rhc_cte" -ne "$rhc_cte_want" ) ]]; then
                rhc_warn "настройки conntrack из $SYSCTL_FILE не применены ядром (timeout established $rhc_cte, нужно ${rhc_cte_want:-?})"
                rhc_fix "conntrack: меню, пункт 2 -> 6 (Sysctl-тюнинг загрузит модуль и применит лимиты)"
            fi
        fi
        rhc_ipv6=$(grep -E '^IPV6=' /etc/default/ufw 2>/dev/null | cut -d= -f2)
        if [[ -d /proc/sys/net/ipv6 ]]; then
            if [[ "$rhc_ipv6" == "yes" ]]; then
                rhc_ok "IPv6 живой и фильтруется фаерволом"
            else
                rhc_bad "IPv6 активен, но ufw его НЕ фильтрует (IPV6=$rhc_ipv6) — все порты открыты по IPv6"
                rhc_fix "IPv6: меню, пункт 2 -> 5 (перенастроит ufw) либо 6 (sysctl выключит IPv6)"
            fi
        else
            rhc_ok "IPv6 отключён в ядре — фильтровать нечего"
        fi
        local rhc_tor
        rhc_tor=$(rhc_num "$(torrent_rules_count)")
        if [[ "$rhc_tor" -ge 6 ]]; then
            if iptables -S ufw-before-output 2>/dev/null | grep -q 'BitTorrent protocol'; then
                rhc_ok "блокировка торрентов: $rhc_tor правил, действуют"
            else
                rhc_warn "правила против торрентов в before.rules есть, но не загружены (ufw reload)"
            fi
        else
            rhc_warn "правил против торрентов нет (в before.rules: $rhc_tor)"
            rhc_fix "торренты: меню, пункт 2 -> 5 (UFW + торренты)"
        fi
        local rhc_rkn rhc_rkn_age
        rhc_rkn=$(rhc_num "$(rkn_set_count rkn-block)")
        if [[ "$rhc_rkn" -gt 0 ]]; then
            if ! iptables -S ufw-before-input 2>/dev/null | grep -q -- '--match-set rkn-block src'; then
                rhc_warn "наборы защиты от проберов РКН есть ($rhc_rkn сетей), но правила в ufw нет"
                rhc_fix "проберы РКН: меню, пункт 2 -> 28"
            elif ! systemctl is-enabled --quiet rkn-block.timer 2>/dev/null; then
                rhc_warn "защита от проберов РКН работает ($rhc_rkn сетей), но таймер обновления выключен"
                rhc_fix "проберы РКН: меню, пункт 2 -> 28"
            else
                rhc_rkn_age=$(( ( $(date +%s) - $(stat -c %Y "$RKN_SAVE" 2>/dev/null || date +%s) ) / 86400 ))
                if [[ "$rhc_rkn_age" -ge 3 ]]; then
                    rhc_warn "защита от проберов РКН: списки не обновлялись $rhc_rkn_age дн. (journalctl -t rkn-block)"
                else
                    rhc_ok "защита от проберов РКН: $rhc_rkn сетей IPv4, $(rkn_set_count rkn-block6) IPv6, режутся новые входящие"
                    if ! iptables -S ufw-before-input 2>/dev/null | grep -q -- '--match-set rkn-block src .*-j LOG'; then
                        rhc_info "журнала отброшенных нет (обновить защиту: sudo bash setup.sh --rkn-block)"
                    else
                        rhc_info "журнал отброшенных: sudo rkn-block --stats"
                    fi
                fi
            fi
        elif [[ -f "$RKN_BIN" ]]; then
            rhc_bad "защита от проберов РКН ставилась, но наборов ipset нет — проберы проходят"
            rhc_fix "проберы РКН: меню, пункт 2 -> 28"
        else
            rhc_info "защита от проберов РКН не стоит (меню, пункт 2 -> 28)"
        fi
    else
        rhc_bad "ufw выключен"
        rhc_fix "ufw: меню, пункт 2 -> 5"
    fi

    local rhc_banned
    if systemctl is-active --quiet fail2ban 2>/dev/null; then
        if fail2ban-client status sshd >/dev/null 2>&1; then
            rhc_banned=$(fail2ban-client status sshd 2>/dev/null | awk -F: '/Currently banned/{print $2}' | tr -d '[:space:]')
            rhc_ok "fail2ban работает, джейл sshd активен (забанено сейчас: ${rhc_banned:-0})"
        else
            rhc_bad "fail2ban запущен, но джейл sshd НЕ поднялся — брутфорс никто не блокирует"
            dpkg -l python3-systemd 2>/dev/null | grep -q '^ii' \
                || rhc_fix "fail2ban: меню, пункт 2 -> 12 (доставит python3-systemd)"
        fi
    else
        rhc_bad "fail2ban не запущен"
        rhc_fix "fail2ban: меню, пункт 2 -> 12"
    fi

    # ----------------------------------------------------------------------
    rhc_sect "Ядро и сеть"
    # ----------------------------------------------------------------------
    if [[ "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)" == "bbr" ]]; then
        rhc_ok "BBR включён"
    else
        rhc_warn "BBR не включён"
        rhc_fix "sysctl: меню, пункт 2 -> 6"
    fi
    local rhc_dev rhc_n rhc_q rhc_rps
    rhc_dev=$(ip -o route show default 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')
    if [[ -n "$rhc_dev" && -d "/sys/class/net/$rhc_dev/queues" ]]; then
        rhc_n=$(nproc)
        rhc_q=$(find "/sys/class/net/$rhc_dev/queues" -maxdepth 1 -name 'rx-*' | wc -l)
        rhc_rps=$(tr -d ',0\n' < "/sys/class/net/$rhc_dev/queues/rx-0/rps_cpus" 2>/dev/null)
        if (( rhc_n <= 1 || rhc_q >= rhc_n )); then
            rhc_ok "приём сети: ядер $rhc_n, очередей $rhc_q — RPS не нужен"
        elif [[ -n "$rhc_rps" ]]; then
            rhc_ok "приём сети раздаётся на все ядра (RPS, $rhc_dev: ядер $rhc_n, очередей $rhc_q)"
        else
            rhc_warn "приём сети на одном ядре: $rhc_dev, ядер $rhc_n, очередей $rhc_q, RPS выключен"
            rhc_fix "RPS: sudo bash setup.sh --rps (или меню, пункт 2 -> 6)"
        fi
    fi
    if [[ -f "$SYSCTL_FILE" ]] && grep -q 'ip_local_reserved_ports' "$SYSCTL_FILE"; then
        local rhc_res
        rhc_res=$(sysctl -n net.ipv4.ip_local_reserved_ports 2>/dev/null)
        if grep -qw "$rhc_np" <<< "${rhc_res//,/ }"; then
            rhc_ok "порты служб зарезервированы: $rhc_res"
        else
            rhc_warn "в sysctl есть резерв портов, но ядро его не применило ($rhc_res)"
        fi
    else
        rhc_warn "нет общего шаблона sysctl ($SYSCTL_FILE) — нода отличается от остальных"
        rhc_fix "sysctl: меню, пункт 2 -> 6"
    fi
    local rhc_ifc rhc_mtu rhc_unit rhc_want
    rhc_ifc=$(default_iface)
    rhc_mtu=$(cat "/sys/class/net/$rhc_ifc/mtu" 2>/dev/null)
    rhc_unit="/etc/systemd/system/mtu-$rhc_ifc.service"
    if [[ -f "$rhc_unit" ]]; then
        rhc_want=$(grep -oE 'mtu [0-9]+' "$rhc_unit" | awk '{print $2; exit}')
        if [[ "$rhc_mtu" == "$rhc_want" ]]; then
            rhc_ok "MTU $rhc_ifc закреплён: $rhc_mtu"
        else
            rhc_bad "MTU $rhc_ifc сейчас $rhc_mtu, а служба задаёт $rhc_want"
            rhc_fix "MTU: systemctl restart mtu-$rhc_ifc"
        fi
    else
        rhc_info "MTU $rhc_ifc: ${rhc_mtu:-?} (не закреплялся; замер — меню, пункт 2 -> 10)"
    fi

    # ----------------------------------------------------------------------
    rhc_sect "Нода"
    # ----------------------------------------------------------------------
    local rhc_perms rhc_state rhc_restarts rhc_img
    if [[ -f "$rhc_compose" ]]; then
        rhc_perms=$(rhc_perm "$rhc_compose")
        if [[ "$rhc_perms" == "600" ]]; then
            rhc_ok "docker-compose.yml с правами 600"
        else
            rhc_bad "docker-compose.yml с правами $rhc_perms — SECRET_KEY ноды читает любой пользователь"
            rhc_fix "права: меню, пункт 4 (починка)"
        fi
    else
        rhc_bad "нет $rhc_compose — нода не развёрнута"
    fi

    if command -v docker >/dev/null 2>&1; then
        rhc_state=$(docker inspect -f '{{.State.Status}}' remnanode 2>/dev/null | head -1 | tr -d '\n')
        [[ -z "$rhc_state" ]] && rhc_state="контейнера нет"
        rhc_restarts=$(docker inspect -f '{{.RestartCount}}' remnanode 2>/dev/null || echo "?")
        rhc_img=$(docker inspect -f '{{.Config.Image}}' remnanode 2>/dev/null || echo "?")
        if [[ "$rhc_state" == "running" ]]; then
            rhc_ok "контейнер remnanode: running (перезапусков: $rhc_restarts, образ $rhc_img)"
            [[ "${rhc_restarts:-0}" -gt 5 ]] && rhc_warn "много перезапусков — смотри docker logs remnanode"
        else
            rhc_bad "контейнер remnanode: $rhc_state"
            rhc_fix "нода: меню, пункт 2 -> 3 (передеплой)"
        fi
        if rhc_hasport "$rhc_np"; then
            rhc_ok "порт $rhc_np слушает — панель сможет подключиться"
        else
            rhc_bad "порт $rhc_np не слушает — панель ноду не увидит"
        fi
        # На нодах, где Docker стоял раньше установщика, учётка оставалась вне
        # группы docker: команды работали только через sudo.
        if [[ -n "${ADMIN_USER:-}" ]] && id "$ADMIN_USER" &>/dev/null; then
            if id -nG "$ADMIN_USER" 2>/dev/null | tr ' ' '\n' | grep -qx docker; then
                rhc_ok "$ADMIN_USER в группе docker — docker ps работает без sudo"
            else
                rhc_warn "$ADMIN_USER не в группе docker — docker ps ответит permission denied"
                rhc_fix "docker: меню, пункт 4 (починка); применится в новой сессии SSH"
            fi
        fi

        # Geo-базы: свои (Loyalsoldier, обновляет само ядро) или встроенные в образ
        local rhc_age f
        if grep -q "$GEODATA_DIR" "$rhc_compose" 2>/dev/null; then
            for f in geoip.dat geosite.dat; do
                if [[ ! -s "$GEODATA_DIR/$f" ]]; then
                    rhc_bad "в compose подключён $GEODATA_DIR, а $f в нём нет — Xray не стартует"
                    rhc_fix "geo-базы: меню, пункт 2 -> 25"
                    continue
                fi
                rhc_age=$(( ( $(date +%s) - $(stat -c %Y "$GEODATA_DIR/$f") ) / 86400 ))
                if [[ "$rhc_age" -gt 3 ]]; then
                    rhc_warn "$f не обновлялся $rhc_age дн. — есть ли в конфиг-профиле ноды блок geodata? (docker logs remnanode | grep -i geodata)"
                else
                    rhc_ok "$f свежий (обновлён $rhc_age дн. назад)"
                fi
            done
            if grep -q "$GEODATA_DIR/geo" "$rhc_compose" 2>/dev/null; then
                rhc_warn "geo-базы подключены пофайлово (:ro) — ядро не сможет их обновить"
                rhc_fix "geo-базы: меню, пункт 4 (починка)"
            else
                rhc_ok "каталог geo-баз подключён целиком — базы обновляет ядро Xray"
            fi
            if [[ -f /etc/cron.d/rwmon-geodata ]]; then
                rhc_ok "возраст geo-баз уходит в мониторинг (cron rwmon-geodata)"
            else
                rhc_warn "нет cron rwmon-geodata — мониторинг не узнает, если базы перестанут обновляться"
                rhc_fix "geo-базы: меню, пункт 2 -> 25"
            fi
            if systemctl is-enabled --quiet geo-update.timer 2>/dev/null; then
                rhc_warn "включён старый таймер geo-update — он перезапускает ноду, а базы и так обновляет ядро"
                rhc_fix "geo-базы: меню, пункт 4 (починка)"
            fi
        else
            rhc_info "geo-базы: встроенные в образ ноды (свои не подключены)"
        fi

        # Ядро Xray: своя сборка из $XRAY_FORK_BIN или Xray из образа ноды
        local rhc_xv rhc_fv
        rhc_xv=$(docker exec remnanode /usr/local/bin/xray version 2>/dev/null | head -1 | awk '{print $2}')
        if grep -qE "^[[:space:]]*-[[:space:]]*$XRAY_FORK_BIN:/usr/local/bin/xray" "$rhc_compose" 2>/dev/null; then
            if [[ ! -x "$XRAY_FORK_BIN" ]]; then
                rhc_bad "в compose подключено ядро $XRAY_FORK_BIN, а файла нет — Xray не стартует"
                rhc_fix "ядро Xray: меню, пункт 2 -> 30"
            else
                rhc_fv=$("$XRAY_FORK_BIN" version 2>/dev/null | head -1 | awk '{print $2}')
                rhc_ok "ядро Xray — своя сборка ${rhc_fv:-?} (в контейнере: ${rhc_xv:-?})"
                [[ -s "$XRAY_FORK_BIN.src" ]] && rhc_info "источник ядра: $(head -c 200 "$XRAY_FORK_BIN.src")"
                [[ -x "$XRAY_FORK_BIN.prev" ]] && rhc_info "для отката сохранено прежнее ядро ($XRAY_FORK_BIN.prev)"
                if [[ -n "$rhc_fv" && -n "$rhc_xv" && "$rhc_fv" != "$rhc_xv" ]]; then
                    rhc_warn "файл ядра обновлён, а контейнер работает со старым — нужен перезапуск ноды"
                    rhc_fix "ядро Xray: меню, пункт 2 -> 30"
                fi
                [[ "$XRAY_FORK_TAG" == "v${rhc_fv}" ]]                     || rhc_info "закреплённый в установщике тег — $XRAY_FORK_TAG"
            fi
        else
            rhc_warn "ядро Xray из образа ноды (${rhc_xv:-?}), своя сборка не подключена"
            rhc_fix "ядро Xray: меню, пункт 2 -> 30"
        fi

        # Выходы для Xray: warp-native (интерфейс warp) и Psiphon (SOCKS)
        if [[ -d /opt/warp-native ]] || systemctl cat wg-quick@warp >/dev/null 2>&1; then
            if ip link show warp >/dev/null 2>&1 && systemctl is-active --quiet wg-quick@warp; then
                if curl -fsS --max-time 10 --interface warp https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null | grep -q '^warp=on'; then
                    rhc_ok "warp-native: интерфейс warp работает (warp=on)"
                else
                    rhc_warn "warp-native: интерфейс warp поднят, но выход не через Cloudflare"
                fi
            else
                rhc_bad "warp-native установлен, но интерфейс warp не работает"
                rhc_fix "warp-native: меню, пункт 2 -> 26"
            fi
        else
            rhc_info "warp-native не установлен"
        fi
        if [[ -f /etc/default/vps-psiphon ]]; then
            if systemctl is-active --quiet vps-psiphon && rhc_hasport "$PSIPHON_PORT"; then
                rhc_ok "Psiphon работает, SOCKS на порту $PSIPHON_PORT"
            else
                rhc_bad "Psiphon установлен, но служба или порт $PSIPHON_PORT не работают"
                rhc_fix "Psiphon: меню, пункт 2 -> 27; состояние: vps-psiphon"
            fi
        else
            rhc_info "Psiphon не установлен"
        fi
    else
        rhc_bad "docker не установлен"
    fi

    # ----------------------------------------------------------------------
    rhc_sect "Сертификат, сайт и node-pull"
    # ----------------------------------------------------------------------
    local rhc_end rhc_days rhc_subj rhc_ngx
    if [[ -s "$NGINX_SSL/fullchain.pem" ]]; then
        rhc_subj=$(openssl x509 -in "$NGINX_SSL/fullchain.pem" -noout -subject 2>/dev/null)
        rhc_end=$(openssl x509 -enddate -noout -in "$NGINX_SSL/fullchain.pem" 2>/dev/null | cut -d= -f2)
        rhc_days=$(( ( $(date -d "$rhc_end" +%s 2>/dev/null || echo 0) - $(date +%s) ) / 86400 ))
        if grep -q 'placeholder.invalid' <<< "$rhc_subj"; then
            rhc_bad "стоит временный сертификат установщика — с панели набор ещё не приходил"
            rhc_fix "node-pull: добавьте строку ключа на панели (меню, пункт 2 -> 22), потом sudo node-pull"
        elif [[ "$rhc_days" -gt 20 ]]; then
            rhc_ok "сертификат ($(sed 's/.*CN *= *//' <<< "$rhc_subj")): осталось $rhc_days дн."
        elif [[ "$rhc_days" -gt 0 ]]; then
            rhc_bad "сертификат истекает через $rhc_days дн. — node-pull не приносит новый"
            rhc_fix "node-pull: sudo node-pull; журнал: journalctl -t node-pull -n 10"
        else
            rhc_bad "сертификат ПРОСРОЧЕН"
            rhc_fix "node-pull: sudo node-pull; журнал: journalctl -t node-pull -n 10"
        fi
        rhc_perms=$(rhc_perm "$NGINX_SSL/privkey.pem")
        [[ "$rhc_perms" == "600" ]] || { rhc_bad "privkey.pem с правами $rhc_perms"; rhc_fix "права: меню, пункт 4 (починка)"; }
    else
        rhc_bad "нет сертификата в $NGINX_SSL"
        rhc_fix "сайт: меню, пункт 2 -> 4"
    fi

    if [[ -s "$NODE_PULL_DIR/key" && -s "$NODE_PULL_DIR/known_hosts" && -x "$NODE_PULL_BIN" ]]; then
        rhc_ok "node-pull настроен (ключ ноды и ключ панели на месте)"
        if systemctl is-enabled --quiet node-pull.timer 2>/dev/null; then
            rhc_ok "таймер node-pull включён"
        else
            rhc_bad "таймер node-pull.timer не включён — сертификат не будет обновляться"
            rhc_fix "node-pull: меню, пункт 4 (починка)"
        fi
        local rhc_last
        rhc_last=$(journalctl -t node-pull -n 1 --no-pager -o cat 2>/dev/null | tail -1)
        [[ -n "$rhc_last" ]] && rhc_info "последний забор: $rhc_last"
        grep -q '^ОШИБКА' <<< "$rhc_last" && rhc_warn "последний забор с панели закончился ошибкой"
        if [[ -n "$rhc_deep" ]]; then
            local rhc_pp rhc_pport
            rhc_pp=$(grep -m1 '^PANEL=' "$NODE_PULL_BIN" | cut -d= -f2)
            rhc_pport=$(grep -m1 '^PORT=' "$NODE_PULL_BIN" | cut -d= -f2)
            rhc_info "проверяю, пускает ли панель $rhc_pp ключ этой ноды..."
            if ssh -p "${rhc_pport:-22}" -i "$NODE_PULL_DIR/key" -o IdentitiesOnly=yes -o BatchMode=yes \
                   -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$NODE_PULL_DIR/known_hosts" \
                   -o ConnectTimeout=15 -o LogLevel=ERROR "$NODE_PULL_USER@$rhc_pp" 2>/dev/null | head -c 2 | grep -q .; then
                rhc_ok "панель отдаёт набор этой ноде"
            else
                rhc_bad "панель НЕ отдаёт набор: нет строки ключа на панели, сменился IP или ключ панели"
                rhc_fix "node-pull: меню, пункт 2 -> 22 (строка для панели)"
            fi
        fi
    else
        rhc_bad "node-pull не настроен — сертификат и сайт с панели не приходят"
        rhc_fix "node-pull: меню, пункт 2 -> 4"
    fi

    if systemctl is-active --quiet nginx 2>/dev/null; then
        if nginx -t >/dev/null 2>&1; then
            rhc_ok "nginx работает, конфиг валиден"
        else
            rhc_bad "nginx работает, но конфиг невалиден (nginx -t)"
        fi
    else
        rhc_bad "nginx не запущен"
    fi

    local rhc_site rhc_name rhc_ours=""
    for rhc_site in "$NGINX_ENABLED"/*; do
        [[ -e "$rhc_site" ]] || continue
        rhc_name=$(basename "$rhc_site")
        if head -1 "$rhc_site" 2>/dev/null | grep -qF "$NGINX_MARK"; then
            rhc_info "сайт $rhc_name — наш"; rhc_ours=1
        elif [[ "$rhc_name" == "stub.conf" ]] || grep -q 'xhttp_backend' "$rhc_site" 2>/dev/null; then
            rhc_info "сайт $rhc_name — конфиг ноды, поставлен до установщика"; rhc_ours=1
        else
            rhc_info "сайт $rhc_name — не наш, установщик его не трогает"
        fi
    done
    if [[ -z "$rhc_ours" ]]; then
        rhc_bad "конфига сайта ноды в sites-enabled нет — self-steal/CDN отвечать не будут"
        rhc_fix "сайт: меню, пункт 2 -> 4"
    fi
    if [[ "${NODE_ROLE:-reality}" != "cdn" ]]; then
        if rhc_hasport "$SELFSTEAL_PORT"; then
            rhc_ok "self-steal: nginx слушает 127.0.0.1:$SELFSTEAL_PORT"
        else
            rhc_bad "nginx не слушает $SELFSTEAL_PORT — Reality отдаёт self-steal в пустоту"
        fi
    fi
    if [[ ! -f "$STUB_ROOT/index.html" ]]; then
        rhc_bad "нет сайта в $STUB_ROOT"
        rhc_fix "node-pull: sudo node-pull"
    fi
    local rhc_v6=""
    if ipv6_off_or_pending; then
        rhc_v6=$(nginx_ipv6_listeners | tr '\n' ' ')
        if [[ -n "$rhc_v6" ]]; then
            rhc_warn "IPv6 выключен, а listen [::] есть в: $rhc_v6— nginx может не подняться"
            rhc_fix "nginx: меню, пункт 4 (починка) удалит стоковый default; в своих сайтах уберите listen [::]"
        fi
    fi

    # ----------------------------------------------------------------------
    rhc_sect "Уведомления"
    # ----------------------------------------------------------------------
    local rhc_conns
    if [[ -f "$NOTIFY_ENV" ]]; then
        rhc_perms=$(rhc_perm "$NOTIFY_ENV")
        if [[ "$rhc_perms" == "600" ]]; then
            rhc_ok "$(basename "$NOTIFY_ENV") с правами 600"
        else
            rhc_bad "$(basename "$NOTIFY_ENV") с правами $rhc_perms — токен бота читает любой"
            rhc_fix "права: меню, пункт 4 (починка)"
        fi
        if [[ -x "$NOTIFY_BIN" ]]; then
            rhc_ok "remnawave-notify на месте"
        else
            rhc_bad "нет $NOTIFY_BIN — уведомлений нет"
            rhc_fix "уведомления: меню, пункт 4 (починка)"
        fi
        if systemctl is-active --quiet remnawave-notify-watch.service 2>/dev/null; then
            rhc_ok "сторож ноды (remnawave-notify-watch) работает"
        else
            rhc_bad "remnawave-notify-watch не работает — о падении ноды не узнаете"
            rhc_fix "уведомления: меню, пункт 4 (починка)"
        fi
        if grep -q 'remnawave-notify --boot' "$NOTIFY_CRON" 2>/dev/null; then
            rhc_ok "уведомление о загрузке сервера настроено"
        else
            rhc_warn "нет уведомления о загрузке сервера ($NOTIFY_CRON)"
        fi
        if grep -q 'remnawave-notify --ssh-login' /etc/pam.d/sshd 2>/dev/null; then
            rhc_ok "уведомление о входе по SSH подключено"
        else
            rhc_warn "уведомление о входе по SSH не подключено"
        fi
        rhc_conns=$(rhc_num "$(ss -H -tn state established "( sport = :$rhc_np )" 2>/dev/null | grep -c .)")
        if [[ "$rhc_conns" -gt 0 ]]; then
            rhc_ok "панель сейчас держит $rhc_conns соединений с нодой"
        else
            rhc_bad "панель НЕ подключена к этой ноде прямо сейчас"
        fi
    else
        # Уведомления обязательны: нода без них уже однажды прожила незамеченной
        rhc_bad "Telegram-уведомления не настроены — о падении ноды никто не сообщит"
        rhc_fix "уведомления: меню, пункт 2 -> 11"
    fi

    # Свой xray-клиент — если он стоит (ноды в РФ: через него идут уведомления)
    if [[ -s "$XRAYC_SUB_FILE" ]]; then
        local rhc_xl rhc_xlast
        if ! systemctl is-active --quiet xray.service 2>/dev/null; then
            rhc_bad "xray-клиент не работает — уведомления из РФ не дойдут"
            rhc_fix "xray-клиент: меню, пункт 2 -> 29"
        else
            rhc_xl=$(ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -E ':1080[89]$' | sort | paste -sd' ' -)
            if [[ "$rhc_xl" == "127.0.0.1:10808 127.0.0.1:10809" ]]; then
                rhc_ok "xray-клиент работает, слушает только 127.0.0.1:10808/10809"
            else
                rhc_bad "xray-клиент слушает не только localhost: ${rhc_xl:-ничего}"
                rhc_fix "xray-клиент: меню, пункт 2 -> 29"
            fi
            [[ "$(rhc_perm "$XRAYC_SUB_FILE")" == "600" ]] \
                || rhc_bad "$(basename "$XRAYC_SUB_FILE") с правами $(rhc_perm "$XRAYC_SUB_FILE") — ссылку подписки читает любой"
            if systemctl is-enabled --quiet xray-sub-update.timer 2>/dev/null; then
                rhc_xlast=$(journalctl -t xray-sub -n 1 --no-pager -o cat 2>/dev/null | tail -1)
                if [[ "$rhc_xlast" == ОШИБКА* ]]; then
                    rhc_warn "конфиг из подписки не обновился: ${rhc_xlast#ОШИБКА: }"
                else
                    rhc_ok "конфиг клиента обновляется из подписки (xray-sub-update.timer)"
                fi
            else
                rhc_warn "таймер xray-sub-update выключен — конфиг клиента устареет"
                rhc_fix "xray-клиент: меню, пункт 2 -> 29"
            fi
        fi
    fi

    # ----------------------------------------------------------------------
    rhc_sect "Права на файлы с секретами"
    # ----------------------------------------------------------------------
    for rhc_f in "$INSTALL_STATE" "$SETUP_LOG" "$REPORT_FILE"; do
        [[ -f "$rhc_f" ]] || continue
        rhc_perms=$(rhc_perm "$rhc_f")
        if [[ "$rhc_perms" == "600" ]]; then
            rhc_ok "$(basename "$rhc_f"): $rhc_perms"
        else
            rhc_bad "$(basename "$rhc_f"): права $rhc_perms, внутри секреты"
            rhc_fix "права: меню, пункт 4 (починка)"
        fi
    done

    # ----------------------------------------------------------------------
    rhc_sect "Обновления"
    # ----------------------------------------------------------------------
    local rhc_sec
    if command -v unattended-upgrade >/dev/null 2>&1; then
        rhc_ok "автообновления безопасности установлены"
    else
        rhc_warn "unattended-upgrades не установлен"
        rhc_fix "автообновления: меню, пункт 2 -> 13"
    fi
    rhc_sec=$(rhc_num "$(apt-get -s upgrade 2>/dev/null | grep -c '^Inst.*security')")
    if [[ "$rhc_sec" -gt 0 ]]; then
        rhc_warn "ждут установки обновлений безопасности: $rhc_sec"
    else
        rhc_ok "обновления безопасности установлены"
    fi

    # ----------------------------------------------------------------------
    if [[ "$rhc_problems" -eq 0 && "$rhc_warnings" -eq 0 ]]; then
        ui_title "Проблем не найдено"
    else
        ui_title "Проблем: $rhc_problems, предупреждений: $rhc_warnings"
    fi
    if [[ ${#rhc_fixes[@]} -gt 0 ]]; then
        ui_section "Что чинить, по убыванию важности"
        local f
        for f in "${rhc_fixes[@]}"; do printf '  %s%s%s  %s\n' "$C_ACC" "$S_DOT" "$C_R" "$f"; done
        echo
        ui_info "полную установку заново запускать не нужно: она сбрасывает ufw,"
        ui_info "пересоздаёт контейнер и уходит в перезагрузку. Лечите точечно."
    fi

    [[ "$rhc_problems" -eq 0 ]] && return 0
    return 1
}

rh_check "$@"
