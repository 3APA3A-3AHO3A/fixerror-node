#!/bin/bash
# ЭТОТ ФАЙЛ СОБРАН АВТОМАТИЧЕСКИ ИЗ lib/*.sh — НЕ РЕДАКТИРУЙТЕ ЕГО ВРУЧНУЮ.
# Правки вносятся в lib/, затем: python3 build.py
# Любое изменение здесь будет затёрто при следующей сборке.
# Собрано из: 00-header.sh, 05-ui.sh, 06-spinner.sh, 07-probes.sh, 10-helpers.sh, 20-prompts.sh, 30-state.sh, 40-system.sh, 45-preflight.sh, 50-security.sh, 52-rknblock.sh, 60-node.sh, 61-xrayfork.sh, 62-geodata.sh, 64-xrayclient.sh, 70-web.sh, 80-notify.sh, 85-extras.sh, 86-egress.sh, 87-egressmon.sh, 88-warpwatch.sh, 89-finwait.sh, 90-install.sh, 92-repair.sh, 94-check.sh, 95-menu.sh, 99-main.sh

# ===== lib/00-header.sh ================================================
# ##########################################################################
#  ЗАГОЛОВОК
#  Режимы оболочки, обработчик ошибок и все настройки по умолчанию
# ##########################################################################

# -e  — падать на первой же ошибке, а не идти дальше по сломанному серверу
# -E  — БЕЗ него ERR-трап не наследуется функциями, и падение внутри любой
#       функции обрывает скрипт молча, без единой строки объяснения.
#       Именно поэтому обрыв на Telegram-шаге выглядел как «просто вышел».
set -eE

# Подробный разбор падения: без имени команды такие ошибки ищутся вслепую.
# Классический пример — функция, которая заканчивается проверкой [[ ... ]]:
# при несовпадении она возвращает 1, и set -e молча убивает весь скрипт.
rh_on_error() {
    local code="$1" line="$2"; shift 2
    local cmd="$*"
    {
        echo
        echo "=========================================="
        echo "  ОШИБКА — установка прервана"
        echo "=========================================="
        echo "  команда:      $cmd"
        [[ -n "${FUNCNAME[1]:-}" ]] && echo "  в функции:    ${FUNCNAME[1]}()"
        echo "  строка:       $line"
        echo "  код возврата: $code"
        echo "  полный лог:   ${SETUP_LOG:-(лог ещё не создан)}"
        echo "=========================================="
    } >&2
    exit 1
}
trap 'rh_on_error $? $LINENO "$BASH_COMMAND"' ERR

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

# RH_LIB_ONLY=1 — загрузить только функции, ничего не выполняя (используется тестами)
if [[ -z "${RH_LIB_ONLY:-}" && "$EUID" -ne 0 ]]; then
    # Подсказываем рабочую команду: "sudo bash <(curl ...)" НЕ работает, потому
    # что sudo закрывает лишние файловые дескрипторы, а <(...) — это как раз он.
    echo "Нужны права root. Скрипт сам отключает вход под root, поэтому запускать так:"
    echo
    echo "  curl -fsSL https://raw.githubusercontent.com/3APA3A-3AHO3A/fixerror-node/main/setup.sh -o /tmp/setup.sh"
    echo "  sudo bash /tmp/setup.sh"
    echo
    exit 1
fi

export DEBIAN_FRONTEND=noninteractive
# Без UTF-8 локали bash считает длину строк в байтах — колонки отчёта разъезжаются
if locale -a 2>/dev/null | grep -qix 'C\.UTF-*8'; then export LC_ALL=C.UTF-8; fi

# Диагностика ничего не меняет — значит и лог прошлой установки не затирает
if [[ -z "${RH_LIB_ONLY:-}" && "${1:-}" != "--check" ]]; then
    : > "$SETUP_LOG" 2>/dev/null || SETUP_LOG="/tmp/node-setup.log"
    # В лог попадает итоговый отчёт вместе с паролем учётки — 0644 тут не годится
    chmod 600 "$SETUP_LOG" 2>/dev/null || true
fi

SUMMARY=()

# ===== lib/05-ui.sh ====================================================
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

# ===== lib/06-spinner.sh ===============================================
# ##########################################################################
#  СПИННЕР
#
#  Отдельным модулем от остального оформления по одной причине: он создаёт
#  временный файл для живой подписи, а из lib/05-ui.sh собирается ещё и
#  check.sh, который обязан не писать на диск вообще ничего. Тест это проверяет,
#  и правильный ответ на его замечание — разделить модули, а не ослабить тест.
# ##########################################################################

RH_SPIN_PID=""
RH_SPIN_LABEL=""
RH_SPIN_T0=0
# Метка живёт в файле, а не в переменной: анимация крутится в подоболочке и
# изменения переменных родителя не видит. Через файл шаг может рассказывать,
# что он делает прямо сейчас, — иначе двухминутная проверка выглядит зависанием.
RH_SPIN_FILE=""

ui_mmss() { printf '%d:%02d' $(( $1 / 60 )) $(( $1 % 60 )); return 0; }

ui_spin_start() {
    RH_SPIN_LABEL="$1"
    RH_SPIN_T0=$SECONDS
    RH_SPIN_FILE=$(mktemp 2>/dev/null || echo "")
    [[ -n "$RH_SPIN_FILE" ]] && printf '%s' "$1" > "$RH_SPIN_FILE"
    if [[ -z "$RH_TTY" ]]; then
        printf '  %s  %s\n' "$S_DOT" "$1"
        return 0
    fi
    (
        local i=0 el lbl="$RH_SPIN_LABEL"
        while :; do
            el=$(( SECONDS - RH_SPIN_T0 ))
            [[ -n "$RH_SPIN_FILE" ]] && lbl=$(cat "$RH_SPIN_FILE" 2>/dev/null || printf '%s' "$lbl")
            printf '\r\033[K  %s%s%s  %s %s%5s%s' \
                "$C_ACC" "${RH_FRAMES[i % ${#RH_FRAMES[@]}]}" "$C_R" \
                "$(ui_fit "$lbl" 42)" "$C_DIM" "$(ui_mmss "$el")" "$C_R"
            i=$(( i + 1 ))
            sleep 0.12
        done
    ) &
    RH_SPIN_PID=$!
    return 0
}

# Шаг рассказывает, чем занят сейчас. Без спиннера — тихо, чтобы не сорить
# в лог и не мешать подробному выводу в меню.
ui_step_status() {
    [[ -n "$RH_SPIN_FILE" ]] && printf '%s' "$1" > "$RH_SPIN_FILE" 2>/dev/null
    return 0
}

# ui_spin_stop <код> — снимает анимацию и печатает итог той же строкой
ui_spin_stop() {
    local rc="${1:-0}" el mark col
    el=$(( SECONDS - RH_SPIN_T0 ))
    if [[ -n "$RH_SPIN_PID" ]]; then
        kill "$RH_SPIN_PID" 2>/dev/null || true
        wait "$RH_SPIN_PID" 2>/dev/null || true
        RH_SPIN_PID=""
    fi
    [[ -n "$RH_SPIN_FILE" ]] && { rm -f "$RH_SPIN_FILE"; RH_SPIN_FILE=""; }
    if [[ "$rc" -eq 0 ]]; then mark="$S_OK"; col="$C_OK"; else mark="$S_ERR"; col="$C_ERR"; fi
    if [[ -n "$RH_TTY" ]]; then
        printf '\r\033[K  %s%s%s  %s %s%5s%s\n' \
            "$col" "$mark" "$C_R" "$(ui_fit "$RH_SPIN_LABEL" 42)" "$C_DIM" "$(ui_mmss "$el")" "$C_R"
    else
        printf '  %s  %s  (%s)\n' "$mark" "$RH_SPIN_LABEL" "$(ui_mmss "$el")"
    fi
    return 0
}

# ===== lib/07-probes.sh ================================================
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

# ===== lib/10-helpers.sh ===============================================
# ##########################################################################
#  ХЕЛПЕРЫ
#  Сводка шагов и печать итогового отчёта
# ##########################################################################

# Запуск шага.
#
# На экране — одна живая строка: кадр спиннера, что делается, сколько идёт.
# Весь вывод шага уходит в $SETUP_LOG: смотреть, как apt перечисляет двести
# пакетов, никому не нужно, а при сбое причина всё равно печатается сразу,
# последними строками — потому что итоговый отчёт очищает экран, и искать её
# потом в логе было бы лишним шагом.
#
# Шаг выполняется в ТЕКУЩЕЙ оболочке, в фоне только анимация. Через конвейер
# (`"$@" | tee`) шаг ушёл бы в подоболочку, и выставленные им переменные —
# пароль учётки, домен, признак применённого харденинга — не дошли бы до отчёта.
rh_step_exec() {
    local label="$1"; shift
    local out rc=0
    out=$(mktemp)
    { echo; echo "=== ШАГ: $label — $(date '+%H:%M:%S') ==="; } >>"$SETUP_LOG" 2>/dev/null || true
    ui_spin_start "$label"
    # stdin от /dev/null: если какой-то шаг всё же задаст вопрос, read получит
    # конец ввода и шаг упадёт с понятной ошибкой. Иначе вопрос ушёл бы в лог,
    # а на экране крутился бы спиннер — установка «висела» бы без объяснений.
    "$@" >"$out" 2>&1 </dev/null || rc=$?
    ui_spin_stop "$rc"
    cat "$out" >>"$SETUP_LOG" 2>/dev/null || true
    if [[ "$rc" -ne 0 ]]; then
        grep -v '^[[:space:]]*$' "$out" 2>/dev/null | tail -12 \
            | sed "s/^/   ${C_DIM}/; s/\$/${C_R}/"
        SUMMARY+=("[СБОЙ]    $label  (см. $SETUP_LOG)")
    else
        SUMMARY+=("[ OK ]    $label")
    fi
    rm -f "$out"
    return "$rc"
}

# do_step "Метка" функция...  — обычный шаг: сбой не роняет установку
do_step() {
    rh_step_exec "$@" || true
    return 0
}

# Шаг, без которого остальное бессмысленно: установка на нём останавливается,
# а не плодит ещё шесть сбоев по одной и той же причине.
do_step_required() {
    rh_step_exec "$@"
}

skip_step() { SUMMARY+=("[проп.]   $1"); }

# Строка отчёта ровной колонкой. Длина метки считается в символах, а не в
# байтах: при кириллице иначе колонки разъезжаются.
row() { ui_kv "$@"; }

# Версии всего, что поставили: пакеты apt + то, что ставится мимо apt
collect_versions() {
    local p v
    for p in $APT_PACKAGES; do
        v=$(dpkg-query -W -f='${Version}' "$p" 2>/dev/null || true)
        row "$p" "${v:-НЕ УСТАНОВЛЕН}"
    done
    if command -v docker >/dev/null 2>&1; then
        row "docker" "$(docker --version 2>/dev/null | sed 's/^Docker version //' || echo '?')"
        row "docker compose" "$(docker compose version --short 2>/dev/null || echo '?')"
    else
        row "docker" "НЕ УСТАНОВЛЕН"
    fi
    if command -v speedtest >/dev/null 2>&1; then
        row "speedtest" "$(speedtest --version 2>/dev/null | head -1 || echo '?')"
    fi
    if command -v warp-cli >/dev/null 2>&1; then
        row "warp-cli" "$(warp-cli --version 2>/dev/null | head -1 || echo '?')"
    fi
    return 0
}

# Финальный отчёт.
#
# Экран чистим ТОЛЬКО когда всё прошло: при сбоях на нём остались объяснения
# упавших шагов, и стирать их — значит отправить человека искать причину в логе
# ради того, чтобы отчёт выглядел опрятнее.
print_summary() {
    local out node_state fails elapsed
    node_state=$(docker inspect -f '{{.State.Status}} (перезапусков {{.RestartCount}})' remnanode 2>/dev/null | head -1 | tr -d '\r\n')
    [[ -z "$node_state" ]] && node_state="контейнер не найден"
    fails=$(ui_fail_count "${SUMMARY[@]}")
    elapsed=$(ui_mmss $(( SECONDS - ${RH_T0:-0} )))

    if [[ "$fails" -eq 0 && -t 1 ]]; then clear || true; fi

    if [[ "$fails" -eq 0 ]]; then
        ui_title "Нода ${SERVER_LABEL:-$(hostname)} готова" \
                 "заняло $elapsed · $(date '+%Y-%m-%d %H:%M %Z')"
    else
        ui_title "Установка закончилась с ошибками: $fails" \
                 "заняло $elapsed · подробности выше и в $SETUP_LOG"
    fi

    # Вход — по IP: за оранжевым облаком Cloudflare домен ведёт на Cloudflare,
    # и SSH по нему не пройдёт. Отпечаток — тот, что ssh спросит при первом входе.
    local fp outb pline login_host="${SERVER_IP:-$(hostname)}"
    fp=$(hostkey_fingerprint)
    ui_section "Доступ по SSH"
    ui_kv "команда входа" "ssh -p $SSH_PORT $ADMIN_USER@$login_host"
    ui_kv "учётка" "$ADMIN_USER (sudo без пароля)"
    case "$ADMIN_PASS_SOURCE" in
        manual) ui_kv "пароль учётки" "задан вами вручную (в отчёт не пишу)" ;;
        kept)   ui_kv "пароль учётки" "не менялся — пользователь уже существовал" ;;
        *)      ui_kv "пароль учётки" "${ADMIN_PASS:-—}"
                ui_info "нужен только для аварийной консоли хостера" ;;
    esac
    ui_kv "root и пароли" "вход запрещён"
    [[ -n "$fp" ]] && ui_kv "отпечаток сервера" "$fp (ED25519)"
    if [[ -n "$SSH_PENDING_REBOOT" ]]; then
        ui_warn "порт $SSH_PORT заработает только после перезагрузки"
        ui_info "до неё заходите по старому порту — он открыт в UFW"
    elif [[ -z "$SSH_HARDENED" ]]; then
        ui_err "харденинг SSH не применился — смотрите шаги ниже"
    fi

    ui_section "Нода"
    ui_kv "имя" "${SERVER_LABEL:-—}"
    ui_kv "роль" "${NODE_ROLE:-reality}$([[ "${NODE_ROLE:-}" == cdn ]] && echo " ($CDN_DOMAIN, XHTTP $CDN_PATH -> 127.0.0.1:$CDN_XHTTP_PORT)")"
    ui_kv "IP сервера" "${SERVER_IP:-—}"
    ui_kv "контейнер" "$node_state"
    ui_kv "версия ноды" "remnawave/node:${REMNANODE_VERSION:-latest}"
    ui_kv "порт для панели" "$NODE_PORT (только с ${PANEL_IP:-—})"

    ui_section "Фаервол"
    ui_kv "открыто" "${UFW_SSH_PORTS:-$SSH_PORT/tcp} (SSH, rate limit), 80/tcp, 443/tcp, 443/udp"
    ui_kv "" "$NODE_PORT/tcp только с ${PANEL_IP:-—}"
    ui_kv "" "9100/tcp (node_exporter) только с ${MONITOR_IP:-${PANEL_IP:-—}}"

    ui_section "Шаги"
    ui_summary "${SUMMARY[@]}"

    pline=$(node_pull_panel_line 2>/dev/null || true)
    if [[ -n "$pline" ]]; then
        if [[ -n "${NODE_PULL_PENDING:-}" ]]; then
            ui_section "Добавьте ключ ноды на панели — без него не будет сертификата и сайта"
        else
            ui_section "Строка ключа ноды на панели (уже работает)"
        fi
        ui_info "на панели, в Termius — одна команда:"
        printf "  echo '%s' | sudo tee -a /var/lib/node-pull/.ssh/authorized_keys\n" "$pline"
        ui_info "потом здесь, на ноде: sudo node-pull   (должно быть «обновлено: сертификат сайт»)"
        [[ -n "${PANEL_HOSTKEY_FP:-}" ]] && ui_kv "ключ панели" "$PANEL_HOSTKEY_FP — сверьте на панели"
    fi

    outb=$(egress_outbounds_json)
    if [[ -n "$outb" ]]; then
        ui_section "Outbound'ы Xray для профиля ноды"
        printf '%s\n' "$outb" | sed 's/^/  /'
    fi

    ui_section "Профиль для ssh-mcp (config.toml)"
    ssh_mcp_profile | sed 's/^/  /'
    ui_info "keyRef — путь к ключу агента на вашем компьютере"

    ui_section "Где что лежит"
    ui_kv "этот отчёт" "$REPORT_FILE"
    ui_kv "полный лог" "$SETUP_LOG"
    ui_kv "ответы установки" "$INSTALL_STATE"
    ui_kv "compose ноды" "/opt/remnanode/docker-compose.yml"
    [[ -f "$NOTIFY_ENV" ]] && ui_kv "telegram" "$NOTIFY_ENV"
    ui_kv "сайт ноды" "$(web_site_file)"
    ui_kv "node-pull" "$NODE_PULL_BIN, журнал: journalctl -t node-pull"
    ui_rule

    # В файл — то же самое, но без цвета и с версиями пакетов: его читают
    # глазами через неделю, когда экрана уже нет.
    out=$(
        echo "=== ОТЧЁТ ОБ УСТАНОВКЕ — $(date '+%Y-%m-%d %H:%M:%S %Z') ==="
        echo "Заняло: $elapsed, сбоев: $fails"
        echo
        echo "Вход:            ssh -p $SSH_PORT $ADMIN_USER@$login_host"
        echo "Учётка:          $ADMIN_USER (sudo без пароля)"
        case "$ADMIN_PASS_SOURCE" in
            manual) echo "Пароль учётки:   задан вами вручную" ;;
            kept)   echo "Пароль учётки:   не менялся" ;;
            *)      echo "Пароль учётки:   сгенерирован, показан один раз на экране (в файлы не пишется)" ;;
        esac
        echo "Нода:            ${SERVER_LABEL:-—} (${NODE_ROLE:-reality})"
        echo "IP сервера:      ${SERVER_IP:-—}"
        echo "Порт панели:     $NODE_PORT (только с ${PANEL_IP:-—})"
        echo "UFW:             ${UFW_SSH_PORTS:-$SSH_PORT/tcp}, 80/tcp, 443/tcp, 443/udp"
        echo "Мониторинг:      9100 (node_exporter) только с ${MONITOR_IP:-${PANEL_IP:-—}}"
        [[ -n "$fp" ]] && echo "Отпечаток:       $fp (ED25519)"
        echo
        echo "--- ШАГИ ---"
        printf '%s\n' "${SUMMARY[@]}"
        if [[ -n "$pline" ]]; then
            echo
            echo "--- КЛЮЧ НОДЫ ДЛЯ ПАНЕЛИ (/var/lib/node-pull/.ssh/authorized_keys) ---"
            echo "$pline"
            [[ -n "${PANEL_HOSTKEY_FP:-}" ]] && echo "Ключ сервера панели: $PANEL_HOSTKEY_FP"
        fi
        if [[ -n "$outb" ]]; then
            echo
            echo "--- OUTBOUND'Ы XRAY ДЛЯ ПРОФИЛЯ НОДЫ ---"
            printf '%s\n' "$outb"
        fi
        echo
        echo "--- ПРОФИЛЬ ДЛЯ SSH-MCP (config.toml) ---"
        ssh_mcp_profile
        echo
        echo "--- ПАКЕТЫ И ВЕРСИИ ---"
        collect_versions
    )
    # Без цветовых кодов терминала: отчёт читают cat'ом, копируют и пересылают
    printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g' > "$REPORT_FILE" 2>/dev/null || true
    chmod 600 "$REPORT_FILE" 2>/dev/null || true
    { echo; printf '%s\n' "$out"; } >> "$SETUP_LOG" 2>&1 || true
    return 0
}

# В Ubuntu 22.10+ SSH поднимается по требованию через ssh.socket, и каталог
# /run/sshd существует, только пока служба запущена. Без него sshd -t и sshd -T
# падают с «Missing privilege separation directory», хотя конфиг в порядке, —
# и харденинг откатывался как будто из-за битого конфига. Создаём каталог так
# же, как его создаёт сама служба (RuntimeDirectory=sshd, права 755).
sshd_rundir() {
    [[ -d /run/sshd ]] || install -d -m 755 /run/sshd 2>/dev/null || true
    return 0
}

# ===== lib/20-prompts.sh ===============================================
# ##########################################################################
#  ОПРОС
#  Всё, что спрашивается у пользователя, и проверка введённого
# ##########################################################################

# Можно ли задать вопрос. Без файла ответов — всегда. С файлом ответов — только
# то, чего в нём нет, и только если есть терминал (ASK_MISSING ставит 99-main):
# починка по --repair и запуск без терминала не спрашивают ничего.
can_ask() {
    if [[ -z "$NONINTERACTIVE" || -n "${ASK_MISSING:-}" ]]; then return 0; fi
    return 1
}

ask_panel_ip() {
    PANEL_IP=$(echo "${PANEL_IP:-}" | tr -d '[:space:]')
    while [[ ! "$PANEL_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; do
        can_ask || { echo "  [СБОЙ] PANEL_IP в конфиге не задан или некорректен"; return 1; }
        read -ep "Введите IP-адрес мастер-панели (для UFW): " PANEL_IP
        PANEL_IP=$(echo "$PANEL_IP" | tr -d '[:space:]')
        [[ "$PANEL_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || echo -e "\e[31m[Ошибка]\e[0m Введите корректный IPv4."
    done
    return 0
}

# --- Сервер мониторинга ------------------------------------------------------
# node_exporter (9100) открывается только серверу мониторинга. Он не обязан
# стоять на панели этой ноды: одна Grafana может смотреть ноды нескольких
# панелей (например, резервной). Тогда 9100 с IP панели — мимо: мониторинг
# не достучится и поднимет тревогу. Поэтому спрашиваем отдельно; Enter — тот
# же адрес, что у панели. IP в скрипте не храним: только ответ или конфиг.
ask_monitor_ip() {
    MONITOR_IP=$(echo "${MONITOR_IP:-}" | tr -d '[:space:]')
    if [[ -n "$MONITOR_IP" && ! "$MONITOR_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        can_ask || { echo "  [СБОЙ] MONITOR_IP в конфиге некорректен: $MONITOR_IP"; return 1; }
        echo -e "\e[31m[Ошибка]\e[0m MONITOR_IP «$MONITOR_IP» — не IPv4."
        MONITOR_IP=""
    fi
    if [[ -z "$MONITOR_IP" ]] && can_ask; then
        while :; do
            read -ep "IP сервера мониторинга (ему откроется 9100; Enter — тот же, что у панели, ${PANEL_IP:-—}): " MONITOR_IP
            MONITOR_IP=$(echo "$MONITOR_IP" | tr -d '[:space:]')
            [[ -z "$MONITOR_IP" ]] && { MONITOR_IP="${PANEL_IP:-}"; break; }
            [[ "$MONITOR_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && break
            echo -e "\e[31m[Ошибка]\e[0m Введите корректный IPv4 или Enter."
        done
    fi
    if [[ -z "$MONITOR_IP" ]]; then
        echo "  MONITOR_IP не задан: 9100 (node_exporter) откроется с IP панели ${PANEL_IP:-—}."
        echo "  Если мониторинг на другом сервере (нода резервной панели), задайте MONITOR_IP в файле ответов."
    fi
    return 0
}

ask_secret() {
    REMNA_SECRET=$(echo "${REMNA_SECRET:-}" | tr -d '[:space:]')
    while [[ -z "$REMNA_SECRET" ]]; do
        can_ask || { echo "  [СБОЙ] REMNA_SECRET в конфиге не задан или некорректен"; return 1; }
        read -ep "Введите SECRET_KEY для Remnanode: " REMNA_SECRET
        REMNA_SECRET=$(echo "$REMNA_SECRET" | tr -d '[:space:]')
    done
    return 0
}

# --- Имя ноды ---------------------------------------------------------------
# Как ноду зовут в Telegram и в строке ключа на панели: «Node 1».
# Нужно всегда: по этому имени строка node-pull на панели отличается от других.
validate_node_label() {
    SERVER_LABEL=$(printf '%s' "${SERVER_LABEL:-}" | tr -d '"\\`$\r\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    [[ -n "$SERVER_LABEL" ]] && (( ${#SERVER_LABEL} <= 48 )) && return 0
    return 1
}

ask_node_label() {
    while ! validate_node_label; do
        can_ask || { echo "  [СБОЙ] SERVER_LABEL в конфиге не задан (или длиннее 48 символов)"; return 1; }
        read -ep "Имя ноды для Telegram и панели (например, Node 1): " SERVER_LABEL
    done
    return 0
}

# --- Роль ноды ---------------------------------------------------------------
# reality — обычная нода: Xray на 443, self-steal на сайт утилит (stub.conf).
# cdn     — origin за CDN: nginx на 443 отдаёт сайт и проксирует XHTTP в Xray.
validate_role() {
    NODE_ROLE=$(printf '%s' "${NODE_ROLE:-}" | tr -d '[:space:]' | tr 'A-Z' 'a-z')
    [[ -z "$NODE_ROLE" ]] && NODE_ROLE="reality"
    [[ "$NODE_ROLE" == "reality" || "$NODE_ROLE" == "cdn" ]] || return 1
    STUB_NAMES=$(printf '%s' "${STUB_NAMES:-$STUB_NAMES_DEFAULT}" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')
    # Имена self-steal нужны Reality-ноде; своих доменов в скрипте нет
    if [[ "$NODE_ROLE" == "reality" || -n "$STUB_NAMES" ]]; then
        [[ "$STUB_NAMES" =~ ^[a-zA-Z0-9.\ -]+$ ]] || return 1
    fi
    CDN_PATH="${CDN_PATH:-$CDN_PATH_DEFAULT}"
    CDN_XHTTP_PORT="${CDN_XHTTP_PORT:-$CDN_XHTTP_PORT_DEFAULT}"
    if [[ "$NODE_ROLE" == "cdn" ]]; then
        CDN_DOMAIN=$(printf '%s' "${CDN_DOMAIN:-}" | tr -d '[:space:]')
        [[ "$CDN_DOMAIN" =~ ^[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]] || return 1
        [[ "$CDN_PATH" =~ ^/[A-Za-z0-9/_.-]*/$ ]] || return 1
        [[ "$CDN_XHTTP_PORT" =~ ^[0-9]+$ ]] && (( CDN_XHTTP_PORT > 0 && CDN_XHTTP_PORT < 65536 )) || return 1
    fi
    return 0
}

ask_role() {
    if [[ -n "$NONINTERACTIVE" ]]; then
        validate_role && return 0
        if ! can_ask || [[ "$NODE_ROLE" != "reality" && "$NODE_ROLE" != "cdn" ]]; then
            echo "  [СБОЙ] NODE_ROLE должен быть reality или cdn; для reality нужны STUB_NAMES, для cdn — CDN_DOMAIN, CDN_PATH (/…/), CDN_XHTTP_PORT"
            return 1
        fi
        ROLE_ASKED=1   # роль из файла ответов, спросить только недостающее
    fi
    local r
    if [[ -z "${ROLE_ASKED:-}" ]]; then
        echo "  reality — обычная нода (Xray на 443, сайт утилит через self-steal)"
        echo "  cdn     — origin за CDN (nginx на 443: сайт + XHTTP в Xray)"
        read -ep "Роль ноды [${NODE_ROLE:-reality}]: " r || r=""
        r=$(echo "$r" | tr -d '[:space:]')
        [[ -n "$r" ]] && NODE_ROLE="$r"
    fi
    validate_role || true
    if [[ "$NODE_ROLE" == "cdn" ]]; then
        while ! validate_role; do
            read -ep "Домен origin за CDN (например, origin.example.com) [${CDN_DOMAIN:-}]: " r || r=""
            r=$(echo "$r" | tr -d '[:space:]'); [[ -n "$r" ]] && CDN_DOMAIN="$r"
            read -ep "Путь XHTTP [${CDN_PATH}]: " r || r=""
            r=$(echo "$r" | tr -d '[:space:]'); [[ -n "$r" ]] && CDN_PATH="$r"
            read -ep "Порт XHTTP в Xray (127.0.0.1) [${CDN_XHTTP_PORT}]: " r || r=""
            r=$(echo "$r" | tr -d '[:space:]'); [[ -n "$r" ]] && CDN_XHTTP_PORT="$r"
            validate_role || echo -e "\e[31m[Ошибка]\e[0m Домен вида origin.example.com, путь вида /path/, порт 1–65535."
        done
    elif [[ "$NODE_ROLE" != "reality" ]]; then
        echo "  Неизвестная роль «$NODE_ROLE» — ставлю reality."
        NODE_ROLE="reality"
    fi
    if [[ "$NODE_ROLE" == "reality" ]]; then
        while ! validate_role; do
            read -ep "Имена сайта для self-steal через пробел (например, www.example.com) [${STUB_NAMES:-}]: " r || r=""
            r=$(printf '%s' "$r" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'); [[ -n "$r" ]] && STUB_NAMES="$r"
            validate_role || echo -e "\e[31m[Ошибка]\e[0m Нужно хотя бы одно имя: латиница, цифры, точки и дефисы."
        done
    fi
    ROLE_ASKED=1
    return 0
}

# --- MTU ---------------------------------------------------------------------
# auto — замерить путь и закрепить, если меньше 1500; число — закрепить его;
# off — не трогать. Вопрос не задаётся: значение берётся из файла ответов.
validate_mtu() {
    MTU_MODE=$(printf '%s' "${MTU_MODE:-auto}" | tr -d '[:space:]' | tr 'A-Z' 'a-z')
    if [[ "$MTU_MODE" =~ ^[0-9]+$ ]]; then
        (( MTU_MODE >= 1280 && MTU_MODE <= 1500 )) && return 0
        echo "  [ВНИМАНИЕ] MTU_MODE=$MTU_MODE вне 1280–1500 — замеряю сам."
        MTU_MODE="auto"
    fi
    [[ "$MTU_MODE" == "auto" || "$MTU_MODE" == "off" ]] || MTU_MODE="auto"
    return 0
}

# Проверяет, что строка — действительно публичный SSH-ключ.
# Без этой проверки опечатка или обрезанный при копировании ключ приводит к тому,
# что скрипт отключает вход по паролю и запирает сервер: ключ-то "непустой".
ssh_key_valid() {
    local key="$1"
    [[ -z "$key" ]] && return 1
    command -v ssh-keygen >/dev/null 2>&1 || return 0   # нечем проверить — не мешаем
    local tmp; tmp=$(mktemp)
    printf '%s\n' "$key" > "$tmp"
    if ssh-keygen -l -f "$tmp" >/dev/null 2>&1; then
        rm -f "$tmp"; return 0
    fi
    rm -f "$tmp"; return 1
}

ask_ssh_key() {
    while ! ssh_key_valid "$SSH_PUBLIC_KEY"; do
        if [[ -n "$SSH_PUBLIC_KEY" ]]; then
            echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ."
            echo "  Нужна одна строка целиком, например: ssh-ed25519 AAAAC3Nza... you@host"
            SSH_PUBLIC_KEY=""
        fi
        can_ask || { echo "  [СБОЙ] SSH_PUBLIC_KEY в конфиге некорректен"; return 1; }
        read -ep "Публичный SSH-ключ (ssh-ed25519 AAA...): " SSH_PUBLIC_KEY
    done
    return 0
}

# Дополнительные ключи той же учётке: второй компьютер, коллега, Claude.
# Хранятся в SSH_EXTRA_KEYS по одному на строку. Основной ключ остаётся
# обязательным, эти — по желанию; спрашиваем, только если их ещё нет.
ask_extra_keys() {
    [[ -n "$NONINTERACTIVE" || -n "${SSH_EXTRA_KEYS:-}" ]] && return 0
    local k
    while true; do
        read -ep "Ещё один публичный ключ для этой учётки (Enter — не нужно): " k || k=""
        k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [[ -z "$k" ]] && break
        if ssh_key_valid "$k"; then
            SSH_EXTRA_KEYS+="${SSH_EXTRA_KEYS:+$'\n'}$k"
            echo "  Ключ добавлен."
        else
            echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ — пропускаю."
        fi
    done
    return 0
}

# --- Версия ноды ------------------------------------------------------------
# Тег образа remnawave/node: latest или конкретная версия (3.4.3). Конкретная
# нужна, когда свежая версия что-то ломает и ноду откатывают: с latest любая
# переустановка вернула бы сломанную версию обратно.
validate_node_version() {
    REMNANODE_VERSION=$(echo "${REMNANODE_VERSION:-}" | tr -d '[:space:]')
    if [[ -n "$REMNANODE_VERSION" && ! "$REMNANODE_VERSION" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
        echo "  [ВНИМАНИЕ] REMNANODE_VERSION='$REMNANODE_VERSION' — не похоже на тег образа, ставлю latest."
        REMNANODE_VERSION=""
    fi
    [[ -z "$REMNANODE_VERSION" ]] && REMNANODE_VERSION="latest"
    return 0
}

# Спрашивается при каждой интерактивной установке. Если нода уже стоит на
# закреплённой версии, она предлагается по умолчанию — чтобы Enter не отменил
# откат. На чистом сервере Enter — latest.
ask_node_version() {
    [[ -n "$NONINTERACTIVE" ]] && { validate_node_version; return 0; }
    local v def="${REMNANODE_VERSION:-latest}"
    read -ep "Версия ноды Remnawave, например 3.4.3 (Enter — $def): " v || v=""
    v=$(echo "$v" | tr -d '[:space:]')
    REMNANODE_VERSION="${v:-$def}"
    validate_node_version
    return 0
}

# --- Учётка ИИ-агента -----------------------------------------------------
# Отдельный вход для Claude и других агентов, которые ходят на сервер по MCP.
# Зачем отдельный: в уведомлении о входе видно, кто зашёл — человек или агент,
# а доступ агента можно закрыть, не трогая свою учётку.
validate_agent_params() {
    # Запасное имя не должно совпасть с админ-учёткой, если её саму назвали agent
    local fallback="claude"
    [[ "${ADMIN_USER:-}" == "claude" ]] && fallback="ai-agent"
    AGENT_USER=$(echo "${AGENT_USER:-}" | tr -d '[:space:]')
    [[ -z "$AGENT_USER" ]] && AGENT_USER="$fallback"
    if [[ ! "$AGENT_USER" =~ ^[a-z_][a-z0-9_-]*$ ]] || [[ "$AGENT_USER" == "root" ]] \
       || [[ "$AGENT_USER" == "$ADMIN_USER" ]] || (( ${#AGENT_USER} > 32 )); then
        echo "  [ВНИМАНИЕ] Некорректное AGENT_USER='$AGENT_USER' (или совпадает с админ-учёткой) — использую '$fallback'."
        AGENT_USER="$fallback"
    fi
    return 0
}

ask_agent_key() {
    [[ -n "$NONINTERACTIVE" || -n "${AGENT_SSH_KEYS:-}" ]] && return 0
    local k
    echo "  Учётка для ИИ-агентов (Claude и др. по MCP): свой ключ, sudo, в уведомлениях"
    echo "  вход подписан как вход агента. Не нужна — просто Enter."
    while true; do
        read -ep "Публичный ключ агента (Enter — не создавать): " k || k=""
        k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [[ -z "$k" ]] && break
        if ssh_key_valid "$k"; then
            AGENT_SSH_KEYS="$k"
            # Агент часто ходит с нескольких машин (ПК, ноутбук) — у каждой свой ключ
            while true; do
                read -ep "Ещё один ключ агента, например с другого компьютера (Enter — хватит): " k || k=""
                k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                [[ -z "$k" ]] && break
                if ssh_key_valid "$k"; then
                    AGENT_SSH_KEYS+=$'\n'"$k"
                    echo "  Ключ добавлен."
                else
                    echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ — пропускаю."
                fi
            done
            read -ep "Имя учётки агента [${AGENT_USER:-claude}]: " k || k=""
            k=$(echo "$k" | tr -d '[:space:]')
            [[ -n "$k" ]] && AGENT_USER="$k"
            validate_agent_params
            break
        fi
        echo -e "\e[31m[Ошибка]\e[0m Это не похоже на публичный SSH-ключ."
    done
    return 0
}

# --- Имя админ-учётки и порт SSH -------------------------------------------
# Проверка значений, пришедших из окружения/конфига (неинтерактивный режим).
validate_ssh_params() {
    # Своих имён и портов в скрипте нет: пустое или неверное значение даёт
    # нейтральное — учётку admin и случайный высокий порт (оба видны в итоге).
    ADMIN_USER=$(echo "${ADMIN_USER:-}" | tr -d '[:space:]')
    if [[ ! "$ADMIN_USER" =~ ^[a-z_][a-z0-9_-]*$ ]] || [[ "$ADMIN_USER" == "root" ]] || (( ${#ADMIN_USER} > 32 )); then
        [[ -n "$ADMIN_USER" ]] && echo "  [ВНИМАНИЕ] Некорректное ADMIN_USER='$ADMIN_USER' — использую 'admin'."
        ADMIN_USER="admin"
    fi
    SSH_PORT=$(echo "${SSH_PORT:-}" | tr -d '[:space:]')
    if [[ ! "$SSH_PORT" =~ ^[0-9]+$ ]] || (( SSH_PORT < 1 || SSH_PORT > 65535 )); then
        [[ -n "$SSH_PORT" ]] && echo "  [ВНИМАНИЕ] Некорректный SSH_PORT='$SSH_PORT' — выбираю случайный."
        SSH_PORT=$(random_ssh_port)
    fi
    return 0
}

# Случайный порт SSH из 20000–59999, не совпадающий с портами ноды
random_ssh_port() {
    local p
    while true; do
        p=$(( 20000 + RANDOM % 40000 ))
        [[ " $NODE_PORT $WARP_PORT $SELFSTEAL_PORT $PSIPHON_PORT ${CDN_XHTTP_PORT:-} " == *" $p "* ]] || break
    done
    echo "$p"
    return 0
}

ask_admin_user() {
    local input yn
    while true; do
        read -ep "Имя администраторской учётки [$ADMIN_USER]: " input
        input=$(echo "$input" | tr -d '[:space:]')
        [[ -z "$input" ]] && break                      # Enter — оставить как есть
        if [[ ! "$input" =~ ^[a-z_][a-z0-9_-]*$ ]] || (( ${#input} > 32 )); then
            echo -e "\e[31m[Ошибка]\e[0m Строчные латинские буквы, цифры, _ и -; первым символом буква или _ (до 32 символов)."
            continue
        fi
        if [[ "$input" == "root" ]]; then
            echo -e "\e[31m[Ошибка]\e[0m root не подходит — скрипт как раз закрывает вход под root."
            continue
        fi
        if id "$input" &>/dev/null; then
            read -ep "  Пользователь '$input' в системе уже есть. Использовать его (добавлю ключ и sudo)? [y/N]: " yn
            [[ "$yn" =~ ^[Yy]$ ]] || continue
        fi
        ADMIN_USER="$input"
        break
    done
    return 0
}

ask_ssh_port() {
    local input
    while true; do
        read -ep "Порт SSH [$SSH_PORT]: " input
        input=$(echo "$input" | tr -d '[:space:]')
        [[ -z "$input" ]] && break                      # Enter — оставить как есть
        if [[ ! "$input" =~ ^[0-9]+$ ]] || (( input < 1 || input > 65535 )); then
            echo -e "\e[31m[Ошибка]\e[0m Порт — целое число от 1 до 65535."
            continue
        fi
        if [[ " 80 443 $NODE_PORT $WARP_PORT $SELFSTEAL_PORT " == *" $input "* ]]; then
            echo -e "\e[31m[Ошибка]\e[0m Порт $input уже занят: 80/443 — веб, $NODE_PORT — API ноды, $WARP_PORT — WARP, $SELFSTEAL_PORT — self-steal."
            continue
        fi
        if (( input < 1024 )) && [[ "$input" != "22" ]]; then
            echo -e "\e[33m[Внимание]\e[0m $input — системный порт (<1024), его могут занять другие сервисы."
        fi
        if [[ "$input" != "22" ]] && ss -H -ltn 2>/dev/null | awk '{print $4}' | sed 's/.*://' | grep -qx "$input"; then
            echo -e "\e[33m[Внимание]\e[0m Порт $input уже кто-то слушает. Если это не ваш sshd — SSH не поднимется."
        fi
        SSH_PORT="$input"
        break
    done
    return 0
}

ask_admin_password() {
    local p1 p2 yn
    # Если учётка уже есть, решение про пароль принимаем СЕЙЧАС, а не во время
    # установки: иначе скрипт замрёт с вопросом посреди работ.
    if id "$ADMIN_USER" &>/dev/null; then
        echo "  Пользователь $ADMIN_USER уже существует."
        read -ep "  Сменить ему пароль? [y/N]: " yn
        if [[ ! "$yn" =~ ^[Yy]$ ]]; then
            ADMIN_PASS=""; ADMIN_PASS_SOURCE="kept"
            echo "  Пароль останется прежним."
            return 0
        fi
    fi
    while true; do
        read -s -p "Пароль для учётки $ADMIN_USER (Enter — сгенерировать случайный): " p1; echo
        if [[ -z "$p1" ]]; then
            ADMIN_PASS=""; ADMIN_PASS_SOURCE="generated"
            echo "  Пароль будет сгенерирован и показан в итоговом отчёте."
            return 0
        fi
        if (( ${#p1} < 8 )); then
            echo -e "\e[31m[Ошибка]\e[0m Минимум 8 символов."
            continue
        fi
        read -s -p "Повторите пароль: " p2; echo
        if [[ "$p1" != "$p2" ]]; then
            echo -e "\e[31m[Ошибка]\e[0m Пароли не совпали, ещё раз."
            continue
        fi
        ADMIN_PASS="$p1"; ADMIN_PASS_SOURCE="manual"
        break
    done
}

# Спрашивает параметры один раз за запуск; в неинтерактиве только проверяет.
ask_ssh_params() {
    [[ -n "$SSH_PARAMS_ASKED" ]] && return 0
    if [[ -z "$NONINTERACTIVE" ]]; then
        validate_ssh_params
        echo "Enter — оставить значение, указанное в квадратных скобках."
        ask_admin_user
        ask_admin_password
        ask_ssh_port
    else
        [[ -n "$ADMIN_PASS" ]] && ADMIN_PASS_SOURCE="manual" || ADMIN_PASS_SOURCE="generated"
        # Файл ответов без учётки или порта: спросить их в терминале
        if can_ask && [[ -n "${ASK_ADMIN_USER:-}${ASK_SSH_PORT:-}" ]]; then
            validate_ssh_params
            echo "В файле ответов нет учётки или порта SSH. Enter — значение в квадратных скобках."
            [[ -n "${ASK_ADMIN_USER:-}" ]] && ask_admin_user
            [[ -n "${ASK_SSH_PORT:-}" ]] && ask_ssh_port
        fi
    fi
    validate_ssh_params
    if [[ -z "${PANEL_SSH_PORT:-}" ]] && can_ask; then
        local pp
        read -ep "Порт SSH панели (для node-pull) [$SSH_PORT]: " pp || pp=""
        pp=$(echo "$pp" | tr -d '[:space:]')
        [[ "$pp" =~ ^[0-9]+$ ]] && (( pp >= 1 && pp <= 65535 )) && PANEL_SSH_PORT="$pp"
    fi
    SSH_PARAMS_ASKED=1
}

# ВАЖНО: заканчивается явным "return 0".
# Без него последняя строка ([[ -z ... ]] без совпадения) вернула бы 1,
# и вызов "[[ ... ]] && ask_telegram" убивал бы весь скрипт из-за set -e.
ask_telegram() {
    [[ -n "$TG_ASKED" || -n "$NONINTERACTIVE" ]] && return 0
    # Уведомления обязательны: без них о падении ноды никто не узнает. Пропустить
    # вопрос нельзя — так нода однажды и осталась без уведомлений.
    # Ввода нет (конец stdin) — выходим, а не крутимся в цикле вечно
    while [[ -z "$TG_BOT_TOKEN" ]]; do read -ep "Telegram BOT_TOKEN: " TG_BOT_TOKEN || return 0; done
    while [[ -z "$TG_CHAT_ID" ]];   do read -ep "Telegram CHAT_ID (супергруппа: начинается с -100): " TG_CHAT_ID || return 0; done
    [[ -z "$TG_TOPIC_ID" ]]  && read -ep "Topic ID темы супергруппы (Enter — если без топиков): " TG_TOPIC_ID
    # Прокси нужен, если сервер не достаёт api.telegram.org напрямую (ноды в РФ).
    # Спрашиваем здесь, а не в момент установки: все вопросы должны быть заданы заранее.
    if [[ -z "$TG_PROXY" ]]; then
        echo "  Если сервер не достаёт api.telegram.org напрямую (ноды в РФ), укажите прокси."
        echo "  Формат: socks5h://127.0.0.1:10808 или http://host:port. Enter — без прокси."
        read -ep "Прокси для Telegram: " TG_PROXY
    fi
    TG_ASKED=1
    return 0
}

# Ссылка подписки FixErrorVPN для xray-клиента (ключ сервисного пользователя,
# у которого есть доступ к нужным хостам). Проверяется только вид: https://…
ask_xray_sub() {
    XRAY_SUB_URL=$(printf '%s' "${XRAY_SUB_URL:-}" | tr -d '[:space:]')
    while [[ ! "$XRAY_SUB_URL" =~ ^https://[^/]+/.+ ]]; do
        can_ask || { echo "  [СБОЙ] XRAY_SUB_URL в конфиге не задан или некорректен"; return 1; }
        echo "  Ссылка подписки FixErrorVPN сервисного пользователя:"
        read -ep "  https://…: " XRAY_SUB_URL || return 1
        XRAY_SUB_URL=$(printf '%s' "$XRAY_SUB_URL" | tr -d '[:space:]')
    done
    return 0
}

# CDN-нода: сети CDN-провайдера — в исключения защиты от проберов.
# «-» — не добавлять ничего.
ask_cdn_allow() {
    [[ "${NODE_ROLE:-reality}" == "cdn" ]] && rkn_block_enabled || return 0
    [[ -n "$CDN_RKN_ALLOW_DEFAULT" && " ${RKN_ALLOW:-} " == *" $CDN_RKN_ALLOW_DEFAULT "* ]] && return 0
    local a=""
    if [[ -z "${CDN_ALLOW_ASKED:-}" ]] && { [[ -z "$NONINTERACTIVE" ]] || { can_ask && [[ -z "$CDN_RKN_ALLOW_DEFAULT" ]]; }; }; then
        read -ep "Сети CDN-провайдера, которые защита от проберов не тронет (Enter — ${CDN_RKN_ALLOW_DEFAULT:-никакие}, «-» — никакие): " a || a=""
    fi
    CDN_ALLOW_ASKED=1
    a=$(printf '%s' "$a" | tr -s '[:space:],' ' ' | sed 's/^ //; s/ $//')
    [[ "$a" == "-" ]] && return 0
    [[ -z "$a" ]] && a="$CDN_RKN_ALLOW_DEFAULT"
    [[ -z "$a" ]] && return 0
    RKN_ALLOW=$(printf '%s %s' "${RKN_ALLOW:-}" "$a" | sed 's/^ //')
    return 0
}

# ===== lib/30-state.sh =================================================
# ##########################################################################
#  СОСТОЯНИЕ
#  Сохранение ответов между запусками, IP сервера, отправка в Telegram
# ##########################################################################

get_server_ip() {
    SERVER_IP=$(curl -fs --max-time 10 https://api.ipify.org 2>/dev/null || true)
    [[ -z "$SERVER_IP" ]] && SERVER_IP=$(curl -fs --max-time 10 https://ifconfig.me 2>/dev/null || true)
    [[ -z "$SERVER_IP" ]] && SERVER_IP=$(wget -qO- --timeout=10 https://api.ipify.org 2>/dev/null || true)
    SERVER_IP=$(echo "$SERVER_IP" | tr -d '[:space:]')
    if [[ ! "$SERVER_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "  [ВНИМАНИЕ] Не удалось определить внешний IP сервера."
        SERVER_IP=""
        return 1
    fi
    return 0
}

# Значение VAR="..." из файла настроек (кавычки снимаются). Только чтение.
env_value() {
    grep -m1 "^$2=" "$1" 2>/dev/null | cut -d= -f2- | sed 's/^"//; s/"$//'
    return 0
}

# Восстановление ответов с уже настроенной ноды.
#
# Ноды, поставленные до появления install.conf (руками или старым скриптом),
# при запуске меню спрашивали бы всё заново — и человек по памяти вводил бы
# IP панели и секрет. Одна опечатка на рабочем сервере обходится дорого.
# Поэтому вычитываем то, что уже настроено, и подставляем как значения по
# умолчанию. Только чтение: ничего не меняет.
detect_existing_setup() {
    local v

    # IP панели — из правила ufw, открывающего порт ноды
    if [[ -z "${PANEL_IP:-}" ]]; then
        PANEL_IP=$(ufw status 2>/dev/null | grep -w "$NODE_PORT" \
                   | grep -oE '[0-9]{1,3}(\.[0-9]{1,3}){3}' | head -1)
    fi
    # ...или из скрипта node-pull
    if [[ -z "${PANEL_IP:-}" && -f "$NODE_PULL_BIN" ]]; then
        PANEL_IP=$(grep -m1 -E '^PANEL=' "$NODE_PULL_BIN" | cut -d= -f2 | tr -d '"'"'"' ')
    fi

    # Сервер мониторинга — из правила ufw для 9100 (node_exporter): иначе
    # повторная настройка фаервола на старой ноде молча вернула бы IP панели
    if [[ -z "${MONITOR_IP:-}" ]]; then
        MONITOR_IP=$(ufw status 2>/dev/null | grep -E '^9100(/tcp)?[[:space:]]' \
                     | grep -oE '[0-9]{1,3}(\.[0-9]{1,3}){3}' | head -1)
    fi

    # Версия ноды — тег образа из compose (чтобы не потерять откат на старую)
    if [[ -z "${REMNANODE_VERSION:-}" && -f /opt/remnanode/docker-compose.yml ]]; then
        v=$(grep -m1 -E '^[[:space:]]*image:[[:space:]]*remnawave/node' /opt/remnanode/docker-compose.yml 2>/dev/null \
            | sed -E 's/.*remnawave\/node:?//' | tr -d '"'"'"'" \r\n')
        REMNANODE_VERSION="${v:-latest}"
    fi

    # Секрет ноды — из compose (кавычки вокруг значения снимаем)
    if [[ -z "${REMNA_SECRET:-}" && -f /opt/remnanode/docker-compose.yml ]]; then
        REMNA_SECRET=$(grep -m1 'SECRET_KEY=' /opt/remnanode/docker-compose.yml 2>/dev/null \
                       | sed 's/.*SECRET_KEY=//' | tr -d '"'"'"'" \r\n')
    fi

    # Роль — по опубликованному сайту: stub.conf у Reality, *.conf с XHTTP у CDN
    if [[ -z "${NODE_ROLE:-}" ]]; then
        local f
        for f in "$NGINX_ENABLED"/*; do
            [[ -e "$f" ]] || continue
            if grep -q 'xhttp_backend' "$f" 2>/dev/null; then
                NODE_ROLE="cdn"
                CDN_DOMAIN=$(awk '/server_name/{gsub(/;/,""); print $2; exit}' "$f")
                v=$(grep -oE 'location[[:space:]]+/[^[:space:]]+/' "$f" | awk '$2 != "/assets/" {print $2; exit}')
                [[ -n "$v" ]] && CDN_PATH="$v"
                v=$(grep -m1 -oE 'server 127\.0\.0\.1:[0-9]+' "$f" | cut -d: -f2)
                [[ -n "$v" ]] && CDN_XHTTP_PORT="$v"
                break
            fi
            [[ "$(basename "$f")" == "stub.conf" ]] && NODE_ROLE="reality"
        done
    fi
    # Имена self-steal — из опубликованного stub.conf (ноды без install.conf)
    if [[ -z "${STUB_NAMES:-}" && -f "$NGINX_ENABLED/stub.conf" ]]; then
        STUB_NAMES=$(awk '/^[[:space:]]*server_name[[:space:]]/ && $2 != "_;" {sub(/^[[:space:]]*server_name[[:space:]]+/, ""); sub(/;.*/, ""); print; exit}' \
                     "$NGINX_ENABLED/stub.conf" 2>/dev/null || true)
    fi
    # Порт SSH панели — из уже записанного скрипта node-pull
    if [[ -z "${PANEL_SSH_PORT:-}" && -f "$NODE_PULL_BIN" ]]; then
        v=$(grep -m1 -E '^PORT=[0-9]+$' "$NODE_PULL_BIN" | cut -d= -f2 || true)
        [[ -n "$v" ]] && PANEL_SSH_PORT="$v"
    fi

    # Порт SSH и админ-учётка — из живой конфигурации
    if [[ -z "${SSH_PORT_DETECTED:-}" ]]; then
        # Источник истины — наш файл харденинга, а не sshd -T: чужой дроп-ин,
        # читающийся раньше, перебил бы порт, и починка закрепила бы чужое.
        # Именно через if: без файла awk вернёт 2, и set -e убьёт скрипт до меню.
        v=""
        if [[ -f "$SSH_HARDEN_FILE" ]]; then
            v=$(awk '/^[[:space:]]*Port[[:space:]]/{print $2; exit}' "$SSH_HARDEN_FILE" 2>/dev/null || true)
        fi
        [[ "$v" =~ ^[0-9]+$ ]] || v=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')
        [[ "$v" =~ ^[0-9]+$ ]] && SSH_PORT="$v"
        SSH_PORT_DETECTED=1
    fi
    if [[ -z "${ADMIN_USER_DETECTED:-}" ]]; then
        # Скрипт пишет /etc/sudoers.d/90-<имя>; на нодах, настроенных руками,
        # файл назван просто по имени пользователя. Сначала ищем свой формат,
        # потом файл-по-имени, который действительно даёт этому пользователю sudo.
        # README, служебная учётка агента (91-agent-*) и файлы с точкой/тильдой
        # (sudo их не читает) не в счёт.
        local f name
        v=""
        for f in /etc/sudoers.d/90-* /etc/sudoers.d/*; do
            [[ -f "$f" ]] || continue
            name=$(basename "$f")
            case "$name" in README|91-*|*.*|*~) continue ;; esac
            name="${name#90-}"
            [[ "$name" =~ ^[a-z_][a-z0-9_-]*$ ]] || continue
            id "$name" &>/dev/null || continue
            grep -qE "^[[:space:]]*${name}[[:space:]]" "$f" 2>/dev/null || continue
            v="$name"; break
        done
        [[ -n "$v" ]] && ADMIN_USER="$v"
        ADMIN_USER_DETECTED=1
    fi

    # Telegram и имя ноды — из настроек remnawave-notify
    if [[ -f "$NOTIFY_ENV" ]]; then
        local key
        for key in TG_BOT_TOKEN TG_CHAT_ID TG_TOPIC_ID TG_PROXY SERVER_LABEL; do
            [[ -n "${!key:-}" ]] && continue
            v=$(env_value "$NOTIFY_ENV" "$key")
            [[ -n "$v" ]] && printf -v "$key" '%s' "$v"
        done
        [[ -n "$TG_BOT_TOKEN" && -z "${SETUP_TG:-}" ]] && SETUP_TG="y"
    fi
    # Свой xray-клиент (ноды в РФ): ссылка подписки — из его файла
    if [[ -z "${XRAY_SUB_URL:-}" && -s "$XRAYC_SUB_FILE" ]]; then
        XRAY_SUB_URL=$(tr -d '[:space:]' < "$XRAYC_SUB_FILE")
        INSTALL_XRAY_CLIENT="y"
    fi
    # Имя ноды — ещё и из комментария ключа node-pull
    if [[ -z "${SERVER_LABEL:-}" && -f "$NODE_PULL_DIR/key.pub" ]]; then
        SERVER_LABEL=$(awk '{ $1=""; $2=""; sub(/^  /,""); sub(/^node-pull /,""); print }' "$NODE_PULL_DIR/key.pub")
    fi

    return 0
}

# Сохранение введённых данных для будущих обновлений (chmod 600 — внутри секреты/токены)
save_state() {
    mkdir -p "$(dirname "$INSTALL_STATE")"
    # Значения экранируются через %q: файл потом читается через "source" от root,
    # и секрет вида a$(команда) иначе выполнился бы, а пароль с $ — молча испортился.
    {
        for _v in PANEL_IP MONITOR_IP PANEL_HOSTKEY REMNA_SECRET REMNANODE_VERSION SERVER_LABEL \
                  NODE_ROLE STUB_NAMES CDN_DOMAIN CDN_PATH CDN_XHTTP_PORT MTU_MODE UFW_EXTRA_PORTS \
                  SSH_PUBLIC_KEY SSH_EXTRA_KEYS SSH_PORT ADMIN_USER PANEL_SSH_PORT \
                  AGENT_USER AGENT_SSH_KEYS GEODATA RKN_BLOCK RKN_LOG RKN_ALLOW INSTALL_WARP INSTALL_WARP_NATIVE \
                  INSTALL_PSIPHON PSIPHON_REGION INSTALL_SPEEDTEST SETUP_TG \
                  INSTALL_XRAY_CLIENT XRAY_SUB_URL XRAY_FORK XRAY_FORK_REPO XRAY_FORK_TAG \
                  TG_BOT_TOKEN TG_CHAT_ID TG_TOPIC_ID TG_PROXY; do
            printf '%s=%q\n' "$_v" "${!_v-}"
        done
        unset _v
    } > "$INSTALL_STATE"
    chmod 600 "$INSTALL_STATE"
}

# Сообщение в Telegram через remnawave-notify: шапка с именем ноды, прокси и
# топик — его забота. Нет скрипта или настроек — молча ничего.
notify_telegram() {
    [[ -x "$NOTIFY_BIN" && -f "$NOTIFY_ENV" ]] || return 0
    "$NOTIFY_BIN" "$1" >/dev/null 2>&1 || true
    return 0
}

# Предупредить сторожа ноды: сейчас remnanode перезапустят намеренно —
# «нода упала» в Telegram не нужно, придёт одно спокойное сообщение.
node_planned() {
    [[ -x "$NOTIFY_BIN" ]] && docker inspect remnanode >/dev/null 2>&1 \
        && "$NOTIFY_BIN" --planned "$1" >/dev/null 2>&1
    return 0
}

# ===== lib/40-system.sh ================================================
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

# ===== lib/45-preflight.sh =============================================
# ##########################################################################
#  ПРОВЕРКИ ПЕРЕД СТАРТОМ И УСТОЙЧИВОСТЬ К ОБРЫВУ СВЯЗИ
#
#  Два разных урока, оба с живых нод.
#
#  Первый: на только что созданном сервере cloud-init ещё дорабатывает и держит
#  apt первым автообновлением. Установщик падал на первой же команде, а за ним
#  сыпалось всё, что зависит от пакетов. Лечится ожиданием, а не спешкой.
#
#  Второй: установка идёт минуты, а ssh рвётся. Если процесс висит на терминале,
#  обрыв уносит установку на середине — пакеты доставлены, нода нет, sshd уже
#  перезапущен на новом порту. Поэтому работаем внутри tmux: сессия переживает
#  обрыв, и к ней можно вернуться.
# ##########################################################################

RH_SESSION="fixerror"
RH_LOCK="/run/fixerror-node.lock"


# Ждём чужой apt. Молча ждать нельзя: человек должен понимать, почему пауза.
rh_wait_apt() {
    local max="${1:-600}" waited=0
    rh_apt_busy || return 0
    ui_spin_start "Ждём чужой apt (автообновление сервера)"
    while rh_apt_busy && [[ "$waited" -lt "$max" ]]; do
        ui_step_status "Ждём чужой apt — $(apt_busy_who | head -1 | cut -c1-40)"
        sleep 3
        waited=$(( waited + 3 ))
    done
    if rh_apt_busy; then
        ui_spin_stop 1
        ui_info "apt занят уже $(ui_mmss "$waited") — дальше пойдём с ожиданием блокировки"
        return 1
    fi
    ui_spin_stop 0
    return 0
}

# cloud-init на облачных образах сам ставит обновления при первой загрузке.
# Дождаться его — самый честный способ не драться с ним за dpkg.
rh_wait_cloud_init() {
    command -v cloud-init >/dev/null 2>&1 || return 0
    cloud-init status 2>/dev/null | grep -q 'status: done' && return 0
    ui_spin_start "Ждём cloud-init (первичная настройка сервера)"
    timeout 420 cloud-init status --wait >/dev/null 2>&1 || true
    ui_spin_stop 0
    return 0
}

# Проверки, после которых понятно, можно ли вообще начинать.
# Только читает: ничего не ставит и не правит.
rh_preflight() {
    local rc=0 v
    ui_section "Проверка сервера"

    if ! command -v apt-get >/dev/null 2>&1; then
        ui_err "нет apt-get — скрипт рассчитан на Debian/Ubuntu"
        return 1
    fi
    ui_ok "система: $(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") | ядро $(uname -r)"

    # Диск. Docker с образом ноды и пакеты — это единицы гигабайт.
    v=$(df -BM --output=avail / 2>/dev/null | tail -1 | tr -cd '0-9')
    v="${v:-0}"
    if [[ "$v" -lt 2048 ]]; then
        ui_err "на / свободно ${v} МБ — этого не хватит даже на пакеты"
        rc=1
    elif [[ "$v" -lt 5120 ]]; then
        ui_warn "на / свободно ${v} МБ — впритык, образ ноды и логи могут упереться"
    else
        ui_ok "на / свободно ${v} МБ"
    fi

    v=$(free -m 2>/dev/null | awk '/^Mem:/{print $2}')
    v="${v:-0}"
    if [[ "$v" -lt 700 ]]; then
        ui_warn "памяти ${v} МБ — мало, но swap 2 ГБ скрипт создаст сам"
    else
        ui_ok "памяти ${v} МБ"
    fi

    if getent hosts archive.ubuntu.com >/dev/null 2>&1 \
       || getent hosts deb.debian.org >/dev/null 2>&1; then
        ui_ok "DNS и сеть отвечают"
    else
        ui_err "не резолвятся репозитории — без сети ставить нечего"
        rc=1
    fi

    if command -v sshd >/dev/null 2>&1; then
        ui_ok "sshd на месте"
    else
        ui_warn "sshd не найден — харденинг SSH будет нечего настраивать"
    fi

    # Съехавшие часы — это сертификат «ещё не действует» и отказ TLS у клиентов
    v=$(date +%Y)
    if [[ "$v" -lt 2024 ]]; then
        ui_warn "часы показывают $v год — TLS и сертификат не заработают, поправьте время"
    fi

    rh_wait_cloud_init
    rh_wait_apt 600 || true

    if [[ "$rc" -ne 0 ]]; then
        ui_note ""
        ui_err "Сервер к установке не готов — смотрите строки выше."
        return 1
    fi
    return 0
}

# ##########################################################################
#  Один запуск на сервер и жизнь после обрыва ssh
# ##########################################################################

# Второй установщик на том же сервере — это два apt, два перезапуска sshd и
# гонка за одни и те же файлы. Пускаем ровно один.
rh_take_lock() {
    command -v flock >/dev/null 2>&1 || return 0
    # Фигурные скобки обязательны. «exec 9>файл 2>/dev/null» без них значит не
    # «открой файл, скрыв ошибку», а «отправь stderr всего скрипта в никуда
    # навсегда» — и пропадают все приглашения read (bash пишет их в stderr) и
    # аварийные сообщения. Так и было, проверено.
    { exec 9>"$RH_LOCK"; } 2>/dev/null || return 0
    if ! flock -n 9; then
        echo
        echo "  На этом сервере уже работает другой запуск установщика."
        echo "  Если он идёт в отключённой сессии — подключитесь к ней:"
        echo "      sudo tmux attach -t $RH_SESSION"
        echo "  Если это остаток от оборвавшегося запуска — проверьте: pgrep -a setup.sh"
        echo
        exit 1
    fi
    return 0
}

rh_in_multiplexer() {
    [[ -n "${TMUX:-}" || -n "${STY:-}" ]] && return 0
    return 1
}

# Перезапуск себя внутри tmux. Вопросы при этом работают как обычно — это
# тот же терминал, просто пережимающий обрыв связи.
rh_session_guard() {
    [[ -n "${RH_LIB_ONLY:-}" || -n "${RH_NO_TMUX:-}" ]] && return 0
    [[ -t 0 && -t 1 ]] || return 0
    rh_in_multiplexer && return 0
    # На «тупом» терминале tmux не запустится, а exec уже заменил бы процесс —
    # и установка не началась бы вовсе. Лучше без tmux, чем никак.
    [[ -n "${TERM:-}" && "${TERM:-}" != "dumb" ]] || return 0

    if ! command -v tmux >/dev/null 2>&1; then
        # Короткий таймаут: ждать десять минут ради tmux бессмысленно,
        # без него установка тоже пройдёт — просто менее живучей.
        ui_info "ставлю tmux, чтобы установка пережила обрыв ssh (до минуты)..."
        apt-get -o DPkg::Lock::Timeout=30 install -y tmux >/dev/null 2>&1 \
            || { apt-get -o DPkg::Lock::Timeout=30 update -qq >/dev/null 2>&1 \
                 && apt-get -o DPkg::Lock::Timeout=30 install -y tmux >/dev/null 2>&1; } \
            || true
    fi
    if ! command -v tmux >/dev/null 2>&1; then
        ui_warn "tmux поставить не удалось — установка не переживёт обрыв ssh"
        ui_info "не закрывайте окно до конца установки"
        return 0
    fi

    # bash <(curl ...) — «файл» здесь временный канал /dev/fd/NN. Сервер tmux
    # его не унаследует, и установка внутри tmux не стартовала вовсе (проверено
    # на сервере). Поэтому в таком случае сохраняем установщик в файл.
    local self="$0"
    if [[ ! -f "$self" ]]; then
        self="/root/fixerror-node-setup.sh"
        if ! curl -fsSL --max-time 60 "$SETUP_URL" -o "$self" 2>/dev/null || ! bash -n "$self" 2>/dev/null; then
            rm -f "$self"
            ui_warn "не смог сохранить установщик в файл — работаю без tmux"
            ui_info "не закрывайте окно до конца установки"
            return 0
        fi
        chmod 700 "$self"
    fi

    local cmd a
    cmd="bash $(printf '%q' "$self")"
    for a in "$@"; do cmd+=" $(printf '%q' "$a")"; done
    # После выхода скрипта окно не закрываем: иначе итоговый отчёт с паролем
    # учётки мелькнёт и исчезнет вместе с сессией.
    cmd+='; printf "\n  Готово. Enter — закрыть окно. "; read -r _'

    ui_title "Работаю внутри tmux" "если ssh оборвётся: sudo tmux attach -t $RH_SESSION"
    rh_tmux_hint
    printf '\n  %sEnter — начать.%s ' "$C_B" "$C_R"
    read -r _ || true

    # Сессия уже идёт (второй запуск или возврат после обрыва) — подключаемся.
    if tmux has-session -t "=$RH_SESSION" 2>/dev/null; then
        rh_tmux_session_opts
        exec tmux -u attach-session -t "=$RH_SESSION:"
    fi
    # Длину истории tmux берёт при создании окна, а не потом. Поэтому сессия
    # создаётся с окном-заглушкой, настраивается, и только затем открывается
    # окно с установщиком, а заглушка закрывается. Всё одной командой tmux.
    # Глобальные настройки (/etc/tmux.conf, -g) не трогаем — только эту сессию.
    # Внутри цепочки цель не указываем: текущая сессия — только что созданная.
    if ! tmux -u new-session -d -s "$RH_SESSION" -n wait 'sleep 60' \; \
            set-option history-limit 50000 \; \
            new-window -n setup "$cmd" \; \
            kill-window -t wait 2>/dev/null; then
        ui_warn "не смог открыть сессию tmux — работаю без неё"
        ui_info "не закрывайте окно до конца установки"
        return 0
    fi
    rh_tmux_session_opts
    exec tmux -u attach-session -t "=$RH_SESSION:"
}

# Мышь и подсказка внизу экрана — только для нашей сессии.
rh_tmux_session_opts() {
    # «=имя:» — точное имя сессии; без двоеточия set-option его не находит.
    local t="=$RH_SESSION:"
    # Окно одно, список окон не нужен — так подсказка влезает в 80 колонок.
    tmux set-option -t "$t" mouse on \; \
         set-option -t "$t" status-left '' \; \
         set-option -t "$t" status-right-length 80 \; \
         set-option -w -t "$t" window-status-format '' \; \
         set-option -w -t "$t" window-status-current-format '' \; \
         set-option -t "$t" status-right \
         ' колесо: листать | q: к вводу | Shift+мышь: выделить | Ctrl+B D: свернуть ' \
         >/dev/null 2>&1 || true
    return 0
}

# Что нажимать внутри tmux. Показываем до входа — экран меню потом очищается,
# а короткая версия всё время висит в строке внизу.
rh_tmux_hint() {
    ui_note ""
    ui_note "${C_B}Внутри tmux:${C_R}"
    ui_note "  • колесо мыши — листать вывод вверх и вниз;"
    ui_note "  • пока листаете, ввод не идёт в установщик: q (или долистать вниз) — вернуться;"
    ui_note "  • выделить и скопировать текст — мышью с зажатым Shift;"
    ui_note "  • свернуть, не прерывая установку: Ctrl+B, затем D;"
    ui_note "    вернуться: sudo tmux attach -t $RH_SESSION"
    ui_note "  • в конце установщик сам попросит Enter — и окно закроется."
    return 0
}

# ===== lib/50-security.sh ==============================================
# ##########################################################################
#  БЕЗОПАСНОСТЬ
#  Пользователь, харденинг SSH, фаервол, fail2ban
# ##########################################################################

# ##########################################################################
#  КОМПОНЕНТЫ  (тяжёлый вывод уходит в $SETUP_LOG, на экране — только шаги)
# ##########################################################################
comp_user() {
    if [[ -z "$SSH_PUBLIC_KEY" && -n "$NONINTERACTIVE" ]]; then
        echo "  [СБОЙ] SSH_PUBLIC_KEY не задан в конфиге"; return 1
    fi
    ask_ssh_params
    ask_ssh_key
    echo ">>> Пользователь $ADMIN_USER..."
    if ! id "$ADMIN_USER" &>/dev/null; then
        adduser --disabled-password --gecos "" "$ADMIN_USER"
        if [[ -z "$ADMIN_PASS" ]]; then
            ADMIN_PASS=$(openssl rand -base64 18); ADMIN_PASS_SOURCE="generated"
        fi
        echo "$ADMIN_USER:$ADMIN_PASS" | chpasswd
        # Сам пароль сюда не печатаем: вывод шага целиком уходит в журнал
        # установки. Он показывается один раз — в итоге на экране.
        [[ "$ADMIN_PASS_SOURCE" == "generated" ]] && \
            echo "  Пароль $ADMIN_USER сгенерирован — покажу один раз в итоге на экране."
    else
        # Согласие на смену пароля уже получено в ask_admin_password
        if [[ "$ADMIN_PASS_SOURCE" == "manual" && -n "$ADMIN_PASS" ]]; then
            echo "$ADMIN_USER:$ADMIN_PASS" | chpasswd
            echo "  Пароль пользователя $ADMIN_USER изменён."
        else
            ADMIN_PASS=""; ADMIN_PASS_SOURCE="kept"
            echo "  Пользователь $ADMIN_USER уже существует — пароль не трогаю."
        fi
    fi
    usermod -aG sudo "$ADMIN_USER"

    echo "$ADMIN_USER ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/90-$ADMIN_USER"
    chmod 440 "/etc/sudoers.d/90-$ADMIN_USER"
    if ! visudo -c >/dev/null 2>>"$SETUP_LOG"; then
        # Битый sudoers.d ломает sudo целиком, а следом comp_ssh закроет вход под root
        echo "  [СБОЙ] sudoers не проходит проверку — убираю свой файл"
        rm -f "/etc/sudoers.d/90-$ADMIN_USER"
        return 1
    fi

    local H; H=$(getent passwd "$ADMIN_USER" | cut -d: -f6)
    install -d -m 700 -o "$ADMIN_USER" -g "$ADMIN_USER" "$H/.ssh"
    touch "$H/.ssh/authorized_keys"
    grep -qxF "$SSH_PUBLIC_KEY" "$H/.ssh/authorized_keys" || echo "$SSH_PUBLIC_KEY" >> "$H/.ssh/authorized_keys"
    chmod 600 "$H/.ssh/authorized_keys"
    chown -R "$ADMIN_USER:$ADMIN_USER" "$H/.ssh"
    # Дополнительные ключи. Кривой пропускаем с предупреждением, а не роняем
    # установку: вход уже обеспечен основным ключом.
    [[ -n "${SSH_EXTRA_KEYS:-}" ]] && { add_keys_to_user "$ADMIN_USER" "$SSH_EXTRA_KEYS" || true; }

    [[ -s "$H/.ssh/authorized_keys" ]] || { echo "  [СБОЙ] authorized_keys пуст"; return 1; }
    echo "Пользователь готов."
}

# Порты, на которых СЕЙЧАС слушает именно sshd (а не кто попало).
# ss -ltnp показывает процесс; при socket-активации слушателем выступает systemd,
# поэтому его тоже засчитываем — иначе решим, что SSH мёртв, и зря откатимся.
current_sshd_ports() {
    ss -H -ltnp 2>/dev/null \
        | grep -E 'users:\(\("(sshd|systemd)"' \
        | awk '{print $4}' | sed 's/.*://' | sort -un
    return 0
}

sshd_listens_on() {
    grep -qx "$1" <<< "$(current_sshd_ports)"
}

ssh_daemon_active() {
    systemctl is-active --quiet ssh 2>/dev/null && return 0
    systemctl is-active --quiet sshd 2>/dev/null && return 0
    systemctl is-active --quiet ssh.socket 2>/dev/null && return 0
    return 1
}

# sshd применяет ПЕРВОЕ встреченное значение директивы. Если выше строки
# Include в основном sshd_config уже стоит PermitRootLogin yes (так делают
# образы некоторых хостеров), наш файл харденинга лежит ниже и проигрывает:
# порт меняется, а root и пароли остаются открытыми. Такие строки гасим.
ssh_neutralize_conflicts() {
    local inc_line conflicts n
    inc_line=$(grep -nE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' \
               /etc/ssh/sshd_config 2>/dev/null | head -1 | cut -d: -f1)
    [[ -z "$inc_line" ]] && return 0
    conflicts=$(awk -v n="$inc_line" \
        'NR<n && /^[[:space:]]*(PermitRootLogin|PasswordAuthentication|KbdInteractiveAuthentication|ChallengeResponseAuthentication)[[:space:]]/ {print NR}' \
        "$SSHD_MAIN" 2>/dev/null)
    if [[ -n "$conflicts" ]]; then
        cp -a /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak.$(date +%Y%m%d%H%M%S)"
        for n in $conflicts; do
            sed -i "${n}s|^|# отключено харденингом fixerror-node: |" /etc/ssh/sshd_config
        done
        echo "  Выше Include нашлись строки, перебивавшие харденинг — закомментированы (строки: $(echo $conflicts | tr '\n' ' '))"
    fi

    # Дроп-ины читаются по алфавиту, и тот же принцип «первое значение
    # побеждает» действует между ними. Наш файл называется 01-hardening.conf,
    # значит всё, что сортируется раньше (00-*.conf и подобное), перебивает его.
    local f base
    for f in /etc/ssh/sshd_config.d/*.conf; do
        [[ -e "$f" ]] || continue
        base=$(basename "$f")
        [[ "$base" < "$(basename "$SSH_HARDEN_FILE")" ]] || continue
        grep -qE '^[[:space:]]*(PermitRootLogin|PasswordAuthentication|KbdInteractiveAuthentication|ChallengeResponseAuthentication)[[:space:]]' "$f" || continue
        cp -a "$f" "$f.bak.$(date +%Y%m%d%H%M%S)"
        sed -i -E 's|^([[:space:]]*(PermitRootLogin\|PasswordAuthentication\|KbdInteractiveAuthentication\|ChallengeResponseAuthentication)[[:space:]])|# отключено харденингом fixerror-node: \1|' "$f"
        echo "  $base читается раньше нашего файла и перебивал харденинг — строки закомментированы"
    done
    return 0
}

# Файл харденинга — общий образец нод FixError. Port пишем, только если его
# не задаёт основной sshd_config: Port в sshd не «первый побеждает», а
# накапливается — два одинаковых Port дают «Address already in use», и sshd
# не поднимается. Отдельной функцией, чтобы тесты проверяли текст.
ssh_harden_render() {
    echo "# Общий образец для нод FixError (fixerror-node). Файл 00- читается первым и имеет приоритет"
    if ! grep -qE "^[[:space:]]*Port[[:space:]]+${SSH_PORT}[[:space:]]*$" "$SSHD_MAIN" 2>/dev/null; then
        echo "Port $SSH_PORT"
    fi
    cat <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
X11Forwarding no
LogLevel VERBOSE
AllowAgentForwarding no
AllowTcpForwarding no
EOF
    return 0
}

# Port в основном sshd_config, отличный от нашего, гасим: иначе sshd слушал бы
# и его (Port накапливается), и порт 22 оставался бы открыт для перебора.
# Тот же порт оставляем — тогда его не пишет наш файл.
ssh_main_port_fix() {
    local bad
    bad=$(grep -nE '^[[:space:]]*Port[[:space:]]+[0-9]+' "$SSHD_MAIN" 2>/dev/null \
          | grep -vE "Port[[:space:]]+${SSH_PORT}[[:space:]]*$" | cut -d: -f1)
    [[ -z "$bad" ]] && return 0
    cp -a "$SSHD_MAIN" "$SSHD_MAIN.bak.$(date +%Y%m%d%H%M%S)"
    local n
    for n in $bad; do
        sed -i "${n}s|^|# отключено харденингом fixerror-node: |" "$SSHD_MAIN"
    done
    echo "  В sshd_config был другой Port — закомментирован (бэкап рядом)."
    return 0
}

comp_ssh() {
    ask_ssh_params
    echo ">>> Харденинг SSH: порт $SSH_PORT, root закрыт..."
    local H; H=$(getent passwd "$ADMIN_USER" 2>/dev/null | cut -d: -f6)
    if [[ -z "$H" || ! -s "$H/.ssh/authorized_keys" ]]; then
        echo "  [СБОЙ] У $ADMIN_USER нет SSH-ключа — харденинг отменён, иначе потеряете доступ."
        return 1
    fi
    # Без этой строки основной sshd_config вообще не читает каталог sshd_config.d:
    # наш файл лёг бы «в стол», sshd -t прошёл бы, а порт и root остались бы прежними.
    if ! grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' "$SSHD_MAIN"; then
        echo "  В sshd_config нет Include для sshd_config.d — добавляю первой строкой (бэкап рядом)."
        cp -a "$SSHD_MAIN" "$SSHD_MAIN.bak.$(date +%Y%m%d%H%M%S)"
        sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' "$SSHD_MAIN"
    fi

    mkdir -p /etc/ssh/sshd_config.d
    ssh_main_port_fix
    ssh_harden_render > "$SSH_HARDEN_FILE"
    chmod 644 "$SSH_HARDEN_FILE"
    # Облачные образы включают вход по паролю своими дроп-инами. Наш файл сортируется
    # первым и всё равно выигрывает, но глушим и их — на случай нестандартных имён.
    sed -i 's/^PasswordAuthentication/#PasswordAuthentication/' \
        /etc/ssh/sshd_config.d/*cloudimg*.conf /etc/ssh/sshd_config.d/*cloud-init*.conf 2>/dev/null || true

    ssh_neutralize_conflicts

    sshd_rundir
    sshd -t || {
        echo "  [СБОЙ] sshd -t не прошёл — убираю свой файл, SSH не трогаю"
        rm -f "$SSH_HARDEN_FILE"
        return 1
    }

    # Какой порт sshd возьмёт из конфига при следующем старте (читает файлы, не демон)
    local want_port
    want_port=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}' || true)

    # Socket-активация (Ubuntu 22.10+): порт держит systemd через ssh.socket,
    # sshd его вообще не открывает, и строка Port в конфиге игнорируется.
    if systemctl cat ssh.socket >/dev/null 2>&1; then
        systemctl disable --now ssh.socket >>"$SETUP_LOG" 2>&1 || true
    fi
    systemctl enable ssh >>"$SETUP_LOG" 2>&1 || systemctl enable sshd >>"$SETUP_LOG" 2>&1 || true
    # Именно restart: "enable --now" НЕ перезапускает уже запущенный демон,
    # поэтому старый порт продолжал жить до перезагрузки.
    systemctl restart ssh >>"$SETUP_LOG" 2>&1 || systemctl restart sshd >>"$SETUP_LOG" 2>&1 || true

    # Проверяем фактом, а не надеждой. Важно: «порт кем-то занят» — это НЕ успех.
    # Если на порту сидит чужой сервис, а sshd не поднялся, старый доступ уже закрыт.
    local i ok=""
    for i in $(seq 1 10); do
        ui_step_status "SSH: жду порт $SSH_PORT ($i/10)"
        if sshd_listens_on "$SSH_PORT"; then ok=1; break; fi
        sleep 1
    done

    if [[ -n "$ok" ]] && ssh_daemon_active; then
        # Порт мог быть таким и до нас — это ничего не доказывает. Проверяем
        # то, ради чего всё затевалось: закрыты ли root и вход по паролю.
        local eff_root eff_pass
        eff_root=$(sshd -T 2>/dev/null | awk '/^permitrootlogin /{print $2}')
        eff_pass=$(sshd -T 2>/dev/null | awk '/^passwordauthentication /{print $2}')
        if [[ "$eff_root" != "no" || "$eff_pass" != "no" ]]; then
            echo "  [СБОЙ] порт применился, но харденинг — нет: root=$eff_root, пароли=$eff_pass"
            echo "         кто задаёт эти значения:"
            grep -rniE '^[[:space:]]*(PermitRootLogin|PasswordAuthentication)' \
                /etc/ssh/sshd_config /etc/ssh/sshd_config.d/ 2>/dev/null | head -5 | sed 's/^/           /'
            SSH_HARDENED=""
            return 1
        fi
        SSH_HARDENED=1; SSH_PENDING_REBOOT=""
        echo "  Проверено: sshd слушает порт $SSH_PORT, root и вход по паролю закрыты."
        return 0
    fi

    # Демон не работает вообще — это авария, откатываемся немедленно
    if ! ssh_daemon_active; then
        echo "  [СБОЙ] служба sshd не запущена после перезапуска. Откатываю харденинг."
        rm -f "$SSH_HARDEN_FILE"
        systemctl restart ssh >>"$SETUP_LOG" 2>&1 || systemctl restart sshd >>"$SETUP_LOG" 2>&1 || true
        SSH_HARDENED=""; SSH_PENDING_REBOOT=""
        return 1
    fi

    if [[ "$want_port" == "$SSH_PORT" ]] && [[ -n "$(current_sshd_ports)" ]]; then
        # Конфиг принят, но демон не перебиндился. Не откатываем — применится на ребуте,
        # а UFW ниже оставит открытым и старый порт, чтобы не потерять доступ.
        SSH_HARDENED=1; SSH_PENDING_REBOOT=1
        echo "  [ВНИМАНИЕ] sshd принял конфиг (sshd -T показывает порт $SSH_PORT), но пока слушает старый порт."
        echo "             Новый порт заработает после перезагрузки. Старый порт останется открыт в UFW."
        return 0
    fi

    echo "  [СБОЙ] sshd не видит порт $SSH_PORT в своём конфиге (sshd -T показывает '${want_port:-?}')."
    echo "         Значит файл харденинга не читается. Откатываю, чтобы не потерять доступ."
    rm -f "$SSH_HARDEN_FILE"
    systemctl restart ssh >>"$SETUP_LOG" 2>&1 || systemctl restart sshd >>"$SETUP_LOG" 2>&1 || true
    SSH_HARDENED=""; SSH_PENDING_REBOOT=""
    return 1
}

comp_ufw() {
    ask_panel_ip
    ask_monitor_ip || return 1
    # node_exporter (графики сервера в Grafana) — только для сервера мониторинга
    local mon="${MONITOR_IP:-$PANEL_IP}"
    [[ "$mon" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || mon="$PANEL_IP"
    echo ">>> Настройка UFW..."
    # Открываем целевой порт + все, на которых SSH может быть прямо сейчас.
    # Иначе при отложенном применении порта фаервол запер бы нас снаружи.
    local ssh_ports p
    ssh_ports="$SSH_PORT"                                       # куда переезжаем
    for p in $(sshd -T 2>/dev/null | awk '/^port /{print $2}'); do ssh_ports+=" $p"; done
    for p in $(current_sshd_ports); do ssh_ports+=" $p"; done   # где sshd сидит прямо сейчас
    ssh_ports=$(printf '%s\n' $ssh_ports | sort -un)
    UFW_SSH_PORTS=""
    for p in $ssh_ports; do UFW_SSH_PORTS+="${UFW_SSH_PORTS:+, }$p/tcp"; done
    echo "  SSH-порты в правилах: $UFW_SSH_PORTS"

    # IPV6=no означает, что ufw вообще не трогает ip6tables: политика остаётся
    # ACCEPT и все порты открыты миру по IPv6. Отключаем фильтрацию, только если
    # стека IPv6 уже нет в ядре — иначе пусть ufw его фильтрует.
    if [[ -d /proc/sys/net/ipv6 ]]; then
        sed -i 's/^IPV6=no/IPV6=yes/' /etc/default/ufw
        echo "  IPv6 ещё активен — фаервол будет фильтровать и его."
    else
        sed -i 's/^IPV6=yes/IPV6=no/' /etc/default/ufw
    fi
    sed -i 's|net/ipv4/icmp_echo_ignore_all=0|net/ipv4/icmp_echo_ignore_all=1|' /etc/ufw/sysctl.conf
    # Сброс ufw возвращает before.rules к заводскому — правила против торрентов
    # (и защиты от проберов РКН, если она стоит) вписываем после сброса и до включения.
    {
        ufw --force reset
        ufw default deny incoming
        ufw default allow outgoing
        # allow, а не limit: limit режет седьмое подключение за 30 секунд, и
        # агенты с частыми короткими сессиями упирались в него. Перебор паролей
        # всё равно невозможен (только ключи), а частых гостей банит fail2ban.
        for p in $ssh_ports; do ufw allow "$p/tcp" comment 'SSH'; done
        ufw allow 80/tcp comment 'HTTP'
        ufw allow 443/tcp comment 'HTTPS'
        ufw allow 443/udp comment 'QUIC / Hysteria2'
        ufw allow from "$PANEL_IP" to any port "$NODE_PORT" proto tcp comment 'API panel'
        ufw allow from "$mon" to any port 9100 proto tcp comment 'node_exporter'
        for p in ${UFW_EXTRA_PORTS:-}; do ufw allow "$p" comment 'extra'; done
    } >>"$SETUP_LOG" 2>&1
    torrent_rules_apply || return 1
    rkn_rules_reapply || return 1
    ufw --force enable >>"$SETUP_LOG" 2>&1
    if ! ufw status 2>/dev/null | head -1 | grep -q 'active'; then
        echo "  [СБОЙ] ufw не включился (см. $SETUP_LOG)"
        return 1
    fi
    echo "  Правил против торрентов: $(torrent_rules_count)"
    return 0
}

# Блокировка торрентов: исходящие пакеты с сигнатурами BitTorrent/DHT в
# первых 300 байтах отбрасываются. В before.rules — до правила ESTABLISHED,
# иначе уже открытые соединения шли бы мимо.
TORRENT_MARK="# блокировка торрентов (fixerror-node)"
torrent_rules_render() {
    local sig
    echo "$TORRENT_MARK"
    for sig in "BitTorrent protocol" "announce_peer" "get_peers" "find_node" "info_hash=" "peer_id="; do
        printf -- '-A ufw-before-output -m string --algo bm --from 0 --to 300 --string "%s" -j DROP\n' "$sig"
    done
    return 0
}

torrent_rules_apply() {
    [[ -f "$UFW_BEFORE" ]] || { echo "  [СБОЙ] нет $UFW_BEFORE"; return 1; }
    local tmp; tmp=$(mktemp)
    # Старые строки (свои и прежних ручных правок) убираем, потом вставляем
    # блок сразу после «# End required lines» — до ESTABLISHED
    grep -v -e '--algo bm --from 0 --to 300 --string' -e '^# блокировка торрентов' "$UFW_BEFORE" \
        | awk -v blk="$(torrent_rules_render)" '
            { print }
            /^# End required lines/ && !done { print blk; done=1 }
            END { if (!done) exit 3 }' > "$tmp" || {
        rm -f "$tmp"
        echo "  [СБОЙ] в $UFW_BEFORE нет строки «# End required lines» — правила не вставлены"
        return 1
    }
    cat "$tmp" > "$UFW_BEFORE"
    rm -f "$tmp"
    return 0
}

comp_fail2ban() {
    echo ">>> Настройка fail2ban..."
    # python3-systemd нужен для backend=systemd ниже; без него джейл sshd молча не стартует
    apt-get "${APT_WAIT[@]}" install -y fail2ban python3-systemd >>"$SETUP_LOG" 2>&1 || true
    cat <<EOF > "$FAIL2BAN_JAIL"
# Общий образец для нод FixError (fixerror-node). Баны через nftables (по умолчанию в Ubuntu)
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled  = true
backend  = systemd
port     = $SSH_PORT
maxretry = 4
bantime  = 24h

[recidive]
enabled  = true
backend  = auto
logpath  = /var/log/fail2ban.log
bantime  = 1w
findtime = 1d
maxretry = 5
EOF
    systemctl enable fail2ban >/dev/null 2>&1 || true
    systemctl restart fail2ban >>"$SETUP_LOG" 2>&1
    # С backend=systemd fail2ban при старте вычитывает журнал за findtime/bantime,
    # на сервере с большим журналом это заметно дольше двух секунд.
    local i
    for i in $(seq 1 15); do
        ui_step_status "fail2ban: жду джейл sshd ($i/15)"
        if fail2ban-client status sshd >>"$SETUP_LOG" 2>&1; then
            return 0
        fi
        sleep 2
    done
    echo "  [СБОЙ] джейл sshd в fail2ban не поднялся за 30 сек (см. $SETUP_LOG)"
    return 1
}

# Добавляет в authorized_keys учётки ключи из многострочной переменной: по
# одному на строку, пустые и закомментированные строки пропускаются, кривые —
# с предупреждением. Возвращает 0, если в файле есть хотя бы один ключ.
add_keys_to_user() {
    local user="$1" keys="$2" H k
    H=$(getent passwd "$user" | cut -d: -f6)
    [[ -n "$H" ]] || return 1
    install -d -m 700 -o "$user" -g "$user" "$H/.ssh"
    touch "$H/.ssh/authorized_keys"
    while IFS= read -r k; do
        k=$(echo "$k" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [[ -z "$k" || "$k" == \#* ]] && continue
        if ssh_key_valid "$k"; then
            grep -qxF "$k" "$H/.ssh/authorized_keys" || echo "$k" >> "$H/.ssh/authorized_keys"
        else
            echo "  [!] Строка не похожа на SSH-ключ, пропущена: ${k:0:40}..."
        fi
    done <<< "$keys"
    chmod 600 "$H/.ssh/authorized_keys"
    chown -R "$user:$user" "$H/.ssh"
    [[ -s "$H/.ssh/authorized_keys" ]] && return 0
    return 1
}

# Учётка ИИ-агента. Без пароля (вход только по ключу), sudo без пароля — агент
# ставит и чинит то же, что и человек. Узнаётся по группе $AGENT_GROUP: по ней
# уведомление о входе пишет «ИИ-агент», а не обычный вход. Файл sudoers назван
# 91-agent-*, а не 90-*: по 90-* установщик находит админ-учётку человека.
comp_agent() {
    validate_agent_params
    if [[ -z "${AGENT_SSH_KEYS:-}" ]]; then
        echo "  Ключ агента не задан (AGENT_SSH_KEYS) — учётку не создаю."
        return 0
    fi
    echo ">>> Учётка ИИ-агента $AGENT_USER..."
    getent group "$AGENT_GROUP" >/dev/null 2>&1 || groupadd "$AGENT_GROUP"
    if ! id "$AGENT_USER" &>/dev/null; then
        adduser --disabled-password --gecos "AI agent (fixerror-node)" "$AGENT_USER" >>"$SETUP_LOG" 2>&1
    fi
    usermod -aG "$AGENT_GROUP" "$AGENT_USER"
    getent group docker >/dev/null 2>&1 && usermod -aG docker "$AGENT_USER"

    local sf="/etc/sudoers.d/91-agent-$AGENT_USER"
    echo "$AGENT_USER ALL=(ALL) NOPASSWD:ALL" > "$sf"
    chmod 440 "$sf"
    if ! visudo -c >/dev/null 2>>"$SETUP_LOG"; then
        echo "  [СБОЙ] sudoers не проходит проверку — убираю файл агента"
        rm -f "$sf"
        return 1
    fi
    if ! add_keys_to_user "$AGENT_USER" "$AGENT_SSH_KEYS"; then
        echo "  [СБОЙ] у $AGENT_USER не оказалось ни одного рабочего ключа"
        return 1
    fi
    echo "  Готово: вход ssh -p $SSH_PORT $AGENT_USER@сервер, sudo без пароля."
    return 0
}

# Ключи сервера, доставшиеся от образа хостера.
#
# Пример с живого сервера: ключи RSA и DSA были подписаны root@ns31561980 —
# именем машины, на которой собирали образ. Значит, у всех серверов из этого
# образа они одинаковые, и любой такой сервер может выдать себя за ваш.
# Признак — имя хоста в подписи ключа не совпадает с именем этого сервера.
# Делается один раз за жизнь сервера (метка в /etc/fixerror-node): иначе после
# смены hostname ключи перевыпускались бы при каждом запуске.
comp_hostkeys() {
    local marker="/etc/fixerror-node/hostkeys.done" f c bad="" stamp hn
    if [[ -f "$marker" ]]; then
        echo "  Ключи сервера уже проверялись — не трогаю."
        return 0
    fi
    mkdir -p "$(dirname "$marker")"
    hn=$(hostname)
    for f in /etc/ssh/ssh_host_*_key.pub; do
        [[ -e "$f" ]] || continue
        c=$(awk '{print $3}' "$f"); c="${c#*@}"
        [[ -z "$c" || "$c" == "$hn" || "$c" == "${hn%%.*}" ]] && continue
        bad+=" $(basename "$f" .pub)(${c})"
    done
    # Образ без ED25519, зато с DSA и ключом SSHv1 (ssh_host_key) — так пришёл
    # сервер у одного из хостеров: подпись совпадала с именем, а набор устарел
    # и, скорее всего, тоже общий для всех серверов из образа
    [[ -s /etc/ssh/ssh_host_ed25519_key ]] || bad+=" ed25519(нет)"
    for f in /etc/ssh/ssh_host_dsa_key /etc/ssh/ssh_host_key; do
        [[ -e "$f" ]] && bad+=" $(basename "$f")(устаревший)"
    done
    if [[ -z "$bad" ]]; then
        echo "  Ключи сервера выпущены на этом сервере — менять не нужно."
        touch "$marker"
        return 0
    fi
    echo ">>> Ключи сервера достались от образа хостера:$bad"
    echo "    У всех серверов из этого образа они одинаковые — выпускаю свои."
    stamp=$(date +%Y%m%d%H%M%S)
    mkdir -p "$RH_BACKUP_DIR/ssh-hostkeys.$stamp"
    cp -a /etc/ssh/ssh_host_* "$RH_BACKUP_DIR/ssh-hostkeys.$stamp/"
    chmod 700 "$RH_BACKUP_DIR/ssh-hostkeys.$stamp"
    rm -f /etc/ssh/ssh_host_*
    ssh-keygen -A >>"$SETUP_LOG" 2>&1 || true
    if [[ ! -s /etc/ssh/ssh_host_ed25519_key ]]; then
        echo "  [СБОЙ] новые ключи не создались — возвращаю прежние"
        cp -a "$RH_BACKUP_DIR/ssh-hostkeys.$stamp/"ssh_host_* /etc/ssh/
        return 1
    fi
    touch "$marker"
    # Уже открытые сессии не рвутся; новые подключения видят новые ключи
    systemctl try-restart ssh >>"$SETUP_LOG" 2>&1 || true
    echo "  Готово, прежние ключи — в $RH_BACKUP_DIR/ssh-hostkeys.$stamp"
    echo "  Новые отпечатки (при первом входе ssh спросит подтверждение):"
    for f in /etc/ssh/ssh_host_*_key.pub; do
        ssh-keygen -lf "$f" 2>/dev/null | awk '{print "    " $2 "  " $NF}'
    done
    return 0
}

# Отпечаток ключа сервера ED25519 — тот, что ssh покажет при первом входе
hostkey_fingerprint() {
    ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub 2>/dev/null | awk '{print $2}'
    return 0
}

# Готовый профиль для ssh-mcp (config.toml) — входить агентом, а если учётки
# агента нет, то админ-учёткой. Хост — IP, а не домен: за оранжевым облаком
# Cloudflare домен ведёт на Cloudflare, и SSH по нему не пройдёт.
ssh_mcp_profile() {
    local user="$ADMIN_USER" fp name
    if [[ -n "${AGENT_USER:-}" ]] && id "$AGENT_USER" &>/dev/null \
       && id -nG "$AGENT_USER" 2>/dev/null | tr ' ' '\n' | grep -qx "$AGENT_GROUP"; then
        user="$AGENT_USER"
    fi
    fp=$(hostkey_fingerprint)
    name="node-$(printf '%s' "${SERVER_LABEL:-$(hostname -s)}" | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9-')"
    cat <<EOF
[[profiles]]
name = "$name"
host = "${SERVER_IP:-IP_СЕРВЕРА}"
port = $SSH_PORT
user = "$user"
auth = "key"
keyRef = 'C:\Users\ВАШ_ПОЛЬЗОВАТЕЛЬ\.ssh\КЛЮЧ_АГЕНТА'
role = "admin"
approvalPolicy = "client-tool"
group = "sudo"
trustedHostKey = "${fp:-неизвестен}"
EOF
    return 0
}

# ===== lib/52-rknblock.sh ==============================================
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

# ===== lib/60-node.sh ==================================================
# ##########################################################################
#  НОДА
#  Docker и контейнер Remnanode
# ##########################################################################

# Точное совпадение порта. Раньше было grep ":$NODE_PORT" — подстрока,
# из-за неё слушатель на 22220 засчитывался за 2222 и нода считалась живой.
port_is_listening() {
    ss -H -ltn 2>/dev/null | awk '{print $4}' | sed 's/.*://' | grep -qx "$1"
}

# Без группы docker обычный пользователь получает "permission denied" на
# /var/run/docker.sock и вынужден писать sudo перед каждой командой. Прав это
# не добавляет: у админ-учётки и так sudo без пароля — только удобство.
# Вынесено отдельно, потому что на старых нодах Docker уже стоит, и раньше
# comp_docker в этом случае выходил сразу, не дойдя до usermod.
docker_group_member() {
    if [[ -z "${ADMIN_USER:-}" ]] || ! id "$ADMIN_USER" &>/dev/null; then
        return 0
    fi
    if ! getent group docker >/dev/null 2>&1; then
        echo "  Группы docker нет — пропускаю."
        return 0
    fi
    if id -nG "$ADMIN_USER" 2>/dev/null | tr ' ' '\n' | grep -qx docker; then
        echo "  $ADMIN_USER уже в группе docker."
        return 0
    fi
    usermod -aG docker "$ADMIN_USER"
    echo "  $ADMIN_USER добавлен в группу docker — подхватится в НОВОЙ сессии SSH."
    return 0
}

# Каталог ноды — владельцу-человеку ($ADMIN_USER): он правит compose без sudo.
# compose — 600 (внутри SECRET_KEY). Каталог баз — 775: в него пишет ядро
# (в контейнере root), а смотреть и подкладывать файлы может владелец.
node_dir_perms() {
    [[ -d /opt/remnanode ]] || return 0
    local o="${ADMIN_USER:-}"
    if [[ -n "$o" ]] && id "$o" &>/dev/null; then
        chown "$o:$o" /opt/remnanode
        [[ -f /opt/remnanode/docker-compose.yml ]] && chown "$o:$o" /opt/remnanode/docker-compose.yml
        [[ -d "$GEODATA_DIR" ]] && chown -R "$o:$o" "$GEODATA_DIR"
    fi
    chmod 755 /opt/remnanode
    [[ -f /opt/remnanode/docker-compose.yml ]] && chmod 600 /opt/remnanode/docker-compose.yml
    [[ -d "$GEODATA_DIR" ]] && chmod 775 "$GEODATA_DIR"
    return 0
}

comp_docker() {
    echo ">>> Установка Docker..."
    if command -v docker >/dev/null 2>&1; then
        echo "  Docker уже установлен."
    else
        ui_step_status "Docker: ставлю с get.docker.com"
        curl -fsSL https://get.docker.com | sh >>"$SETUP_LOG" 2>&1 || true
    fi
    # Проверяем фактом. Скрипт get.docker.com ставит пакеты через apt и при
    # занятой блокировке возвращает успех, ничего не установив: шаг светился
    # зелёным, а следом «docker: command not found» и нода не разворачивалась.
    if ! command -v docker >/dev/null 2>&1; then
        echo "  [СБОЙ] docker не установился (см. $SETUP_LOG)"
        return 1
    fi
    systemctl enable --now docker >>"$SETUP_LOG" 2>&1 || true
    if ! docker info >/dev/null 2>&1; then
        echo "  [СБОЙ] docker установлен, но демон не отвечает (см. $SETUP_LOG)"
        return 1
    fi
    docker_group_member
    local a
    for a in $(getent group "$AGENT_GROUP" 2>/dev/null | cut -d: -f4 | tr ',' ' '); do
        id -nG "$a" | tr ' ' '\n' | grep -qx docker || usermod -aG docker "$a"
    done
    return 0
}

node_status() {
    echo "----- Статус ноды -----"
    docker inspect -f 'Контейнер: {{.State.Status}} (running={{.State.Running}}, restarts={{.RestartCount}}, oom={{.State.OOMKilled}})' remnanode 2>/dev/null || echo "Контейнер remnanode не найден."
    if port_is_listening "$NODE_PORT"; then
        echo "Порт $NODE_PORT (API, к нему подключается панель): СЛУШАЕТ — связь с панелью возможна"
    else
        echo "Порт $NODE_PORT (API, к нему подключается панель): НЕ слушает — панель НЕ подключится к ноде"
    fi
    echo "----- Последние 30 строк логов -----"
    docker logs --tail=30 remnanode 2>&1 || echo "Логи недоступны."
}

comp_node() {
    ask_secret
    validate_node_version
    echo ">>> Разворачивание Remnanode..."
    mkdir -p /opt/remnanode
    cat <<EOF > /opt/remnanode/docker-compose.yml
services:
  remnanode:
    container_name: remnanode
    hostname: remnanode
    image: remnawave/node:$REMNANODE_VERSION
    network_mode: host
    restart: always
    cap_add:
      - NET_ADMIN
    ulimits:
      nofile:
        soft: 1048576
        hard: 1048576
    environment:
      - NODE_PORT=$NODE_PORT
      - SECRET_KEY="${REMNA_SECRET}"
EOF
    # Свои geo-базы подключаем, только если они уже скачаны: пустой каталог
    # закрыл бы встроенные в образ базы, и Xray не стартовал бы. Каталог —
    # целиком и с записью: базы в нём обновляет само ядро (см. 62-geodata).
    # Ядро-форк — тоже только если файл на месте: том на несуществующий путь
    # docker создал бы каталогом, и контейнер не запустился бы.
    local vols=() v
    if geodata_present; then
        vols+=("$GEODATA_DIR:/usr/local/share/xray")
        echo "  Подключены geo-базы из $GEODATA_DIR"
    fi
    if xray_fork_wanted && [[ -x "$XRAY_FORK_BIN" ]]; then
        vols+=("$XRAY_FORK_BIN:/usr/local/bin/xray:ro")
        echo "  Подключено ядро Xray из $XRAY_FORK_BIN"
    elif xray_fork_wanted; then
        echo "  [ВНИМАНИЕ] ядра-форка нет в $XRAY_FORK_BIN — нода пойдёт на Xray из образа"
    fi
    if (( ${#vols[@]} )); then
        echo "    volumes:" >> /opt/remnanode/docker-compose.yml
        for v in "${vols[@]}"; do
            echo "      - $v" >> /opt/remnanode/docker-compose.yml
        done
    fi
    node_dir_perms   # compose — 600 (внутри SECRET_KEY), владелец — $ADMIN_USER
    node_planned "передеплой ноды установщиком"
    # --force-recreate: подменили бинарник ядра, а compose тот же — без
    # пересоздания контейнер так и работал бы со старым файлом
    local up_args=(up -d)
    [[ -n "${RH_NODE_RECREATE:-}" ]] && up_args+=(--force-recreate)
    if ! ( cd /opt/remnanode && docker compose "${up_args[@]}" ) >>"$SETUP_LOG" 2>&1; then
        echo "  [СБОЙ] docker compose up не отработал (см. $SETUP_LOG)"
        node_status
        return 1
    fi
    echo "  Ожидание запуска ноды (порт $NODE_PORT, до 30 сек)..."
    local i up=""
    for i in $(seq 1 30); do
        ui_step_status "Нода: жду порт $NODE_PORT ($i/30)"
        if port_is_listening "$NODE_PORT"; then up=1; break; fi
        sleep 1
    done
    node_status
    if [[ -z "$up" ]]; then
        echo "  [СБОЙ] нода не начала слушать порт $NODE_PORT — панель её не увидит"
        return 1
    fi
    return 0
}

comp_node_update() {
    echo ">>> Обновление ноды Remnanode..."
    if [[ -f /opt/remnanode/docker-compose.yml ]]; then
        # Обновляется ровно тот тег, что записан в compose: закреплённая версия
        # так и останется, сменить её — пункт «Нода (передеплой)»
        grep -m1 -E '^[[:space:]]*image:' /opt/remnanode/docker-compose.yml | sed 's/^[[:space:]]*/  Образ: /' 
        node_planned "обновление образа ноды"
        if ! ( cd /opt/remnanode && docker compose pull && docker compose up -d ) >>"$SETUP_LOG" 2>&1; then
            echo "  [СБОЙ] обновление не прошло (см. $SETUP_LOG)"
            node_status
            notify_telegram "❌ Обновление ноды НЕ удалось ($(date '+%H:%M:%S'))"
            return 1
        fi
        node_status
        notify_telegram "⬆️ Нода обновлена: $(docker inspect -f '{{.Config.Image}}' remnanode 2>/dev/null) ($(date '+%H:%M:%S'))"
    else
        echo "  Нода не установлена (/opt/remnanode/docker-compose.yml не найден)."
        return 1
    fi
}

# ===== lib/61-xrayfork.sh ==============================================
# ##########################################################################
#  ЯДРО XRAY НОДЫ
#  Своя сборка Xray вместо встроенной в образ ноды: официальная или форк
# ##########################################################################
#
# Бинарник лежит рядом с compose ($XRAY_FORK_BIN) и подключается в контейнер
# вместо /usr/local/bin/xray. Откуда он взят, решает пара XRAY_FORK_REPO +
# XRAY_FORK_TAG (запоминается в install.conf). Выбрать можно один из
# известных источников (XRAY_CORE_SOURCES) и любой его релиз — список релизов
# меню берёт из GitHub API в момент запуска. Клиентам ничего менять не нужно.
#
# Перед заменой прежний бинарник сохраняется в $XRAY_FORK_BIN.prev, и пункт
# меню умеет на него откатиться (откат обратим: файлы просто меняются местами).

# Известные источники: «репозиторий|подпись в меню»
XRAY_CORE_SOURCES=(
    "XTLS/Xray-core|официальный Xray-core (XTLS)"
    "Medium1992/Xray-core-fork|форк Medium (h2Flow: окна HTTP/2 для XHTTP, Mux поверх XHTTP)"
    "Jolymmiles/Xray-core|форк Jolymmiles"
)
XRAY_CORE_API="https://api.github.com/repos"
XRAY_CORE_TAG_RE='^v[0-9A-Za-z._-]+$'

xray_fork_wanted() {
    [[ "${XRAY_FORK:-y}" =~ ^[Yy]$ ]] && return 0
    return 1
}

xray_fork_arch() {
    case "$(uname -m)" in
        x86_64|amd64)  echo amd64 ;;
        aarch64|arm64) echo arm64 ;;
        *) return 1 ;;
    esac
    return 0
}

# Как выложены сборки в релизах репозитория:
#   sums — голый бинарник xray-linux-<arch> + sha256sums.txt (форк Medium);
#   dgst — архив Xray-linux-64.zip + .dgst с SHA2-256, как у XTLS (и Jolymmiles).
xray_core_scheme() {
    case "$1" in
        Medium1992/*) echo sums ;;
        *)            echo dgst ;;
    esac
    return 0
}

# Имена файлов сборки и контрольной суммы для репозитория $1 на этой машине:
# печатает «сборка<TAB>сумма»
xray_core_assets() {
    local arch
    arch=$(xray_fork_arch) || return 1
    if [[ "$(xray_core_scheme "$1")" == sums ]]; then
        printf 'xray-linux-%s\tsha256sums.txt\n' "$arch"
    else
        case "$arch" in
            amd64) printf 'Xray-linux-64.zip\tXray-linux-64.zip.dgst\n' ;;
            arm64) printf 'Xray-linux-arm64-v8a.zip\tXray-linux-arm64-v8a.zip.dgst\n' ;;
        esac
    fi
    return 0
}

# Подпись источника для меню; для неизвестного репозитория — сам репозиторий
xray_core_label() {
    local s
    for s in "${XRAY_CORE_SOURCES[@]}"; do
        [[ "${s%%|*}" == "$1" ]] && { echo "${s#*|}"; return 0; }
    done
    echo "$1"
    return 0
}

# Строка тома в compose — по ней проверяем, подключено ли своё ядро
xray_fork_mounted() {
    grep -qE "^[[:space:]]*-[[:space:]]*$XRAY_FORK_BIN:/usr/local/bin/xray(:ro)?[[:space:]]*$" \
        /opt/remnanode/docker-compose.yml 2>/dev/null && return 0
    return 1
}

# Версия ядра, которую сейчас выполняет контейнер ноды
xray_fork_running_version() {
    docker exec remnanode /usr/local/bin/xray version 2>/dev/null | head -1 | awk '{print $2}'
    return 0
}

# Откуда взят файл ядра $1 (запись «репозиторий тег» рядом с ним)
xray_core_src() {
    local f="$1" v
    if [[ -s "$f.src" ]]; then
        cat "$f.src"
    elif [[ -x "$f" ]]; then
        v=$("$f" version 2>/dev/null | head -1 | awk '{print $2}')
        echo "версия ${v:-?}, источник не записан"
    fi
    return 0
}

# Скачать сборку $1 (репозиторий) $2 (тег), сверить sha256, убедиться, что
# она запускается, и только тогда подменить файл. Прежний файл уходит в
# $XRAY_FORK_BIN.prev. Сбой на любом шаге оставляет всё как было.
xray_fork_fetch() {
    local repo="$1" tag="$2" assets bin sums url tmp want got ver
    if ! assets=$(xray_core_assets "$repo"); then
        echo "  [СБОЙ] архитектура $(uname -m): сборок Xray под неё нет"
        return 1
    fi
    if [[ ! "$tag" =~ $XRAY_CORE_TAG_RE ]]; then
        echo "  [СБОЙ] тег '$tag' — не похоже на тег релиза"
        return 1
    fi
    bin=${assets%%$'\t'*}; sums=${assets#*$'\t'}
    url="https://github.com/$repo/releases/download/$tag"
    tmp=$(mktemp -d)
    ui_step_status "Ядро Xray: качаю $repo $tag ($bin)"
    if ! curl -fsSL --retry 2 --max-time 180 "$url/$bin" -o "$tmp/dl" \
       || ! curl -fsSL --retry 2 --max-time 30 "$url/$sums" -o "$tmp/sums"; then
        rm -rf "$tmp"
        echo "  [СБОЙ] не скачалась сборка $tag (см. $url/$bin)"
        return 1
    fi
    if [[ "$(xray_core_scheme "$repo")" == sums ]]; then
        want=$(awk -v f="$bin" '$2 == f || $2 == "*" f { print $1; exit }' "$tmp/sums")
    else
        # строки .dgst вида «SHA2-256= <hex>» (старый openssl пишет «SHA256= <hex>»)
        want=$(awk -F'= *' 'toupper($1) ~ /^SHA(2-)?256/ {print $2; exit}' "$tmp/sums")
    fi
    want=$(printf '%s' "$want" | tr -d '[:space:]' | tr 'A-F' 'a-f')
    got=$(sha256sum "$tmp/dl" | awk '{print $1}')
    if [[ -z "$want" || "$want" != "$got" ]]; then
        rm -rf "$tmp"
        echo "  [СБОЙ] контрольная сумма не сошлась (ждал ${want:-нет в $sums}, получил $got)"
        return 1
    fi
    if [[ "$bin" == *.zip ]]; then
        if ! unzip -o -q "$tmp/dl" xray -d "$tmp/x"; then
            rm -rf "$tmp"
            echo "  [СБОЙ] архив $bin не распаковался (нет в нём xray?)"
            return 1
        fi
        mv -f "$tmp/x/xray" "$tmp/xray"
    else
        mv -f "$tmp/dl" "$tmp/xray"
    fi
    chmod 755 "$tmp/xray"
    if ! ver=$("$tmp/xray" version 2>/dev/null | head -1 | awk '{print $2}') || [[ -z "$ver" ]]; then
        rm -rf "$tmp"
        echo "  [СБОЙ] скачанный бинарник не запускается"
        return 1
    fi
    mkdir -p "$(dirname "$XRAY_FORK_BIN")"
    if [[ -x "$XRAY_FORK_BIN" ]] && cmp -s "$tmp/xray" "$XRAY_FORK_BIN"; then
        echo "  Это ядро уже стоит — прежнюю копию для отката не трогаю"
    elif [[ -x "$XRAY_FORK_BIN" ]]; then
        cp -a "$XRAY_FORK_BIN" "$XRAY_FORK_BIN.prev"
        if [[ -s "$XRAY_FORK_BIN.src" ]]; then
            cp -a "$XRAY_FORK_BIN.src" "$XRAY_FORK_BIN.prev.src"
        else
            rm -f "$XRAY_FORK_BIN.prev.src"
        fi
        echo "  Прежнее ядро сохранено для отката: $XRAY_FORK_BIN.prev"
    fi
    install -o root -g root -m 755 "$tmp/xray" "$XRAY_FORK_BIN.new"
    mv -f "$XRAY_FORK_BIN.new" "$XRAY_FORK_BIN"
    printf '%s %s\n' "$repo" "$tag" > "$XRAY_FORK_BIN.src"
    rm -rf "$tmp"
    # Выбор запоминается (install.conf пишет save_state) только после успеха
    XRAY_FORK_REPO="$repo"; XRAY_FORK_TAG="$tag"
    echo "  Ядро Xray $ver ($repo $tag) — в $XRAY_FORK_BIN, sha256 сверена"
    return 0
}

# Шаг полной установки: только скачать. Подключит его comp_node, когда будет
# писать compose (он идёт следом).
comp_xray_fork() {
    echo ">>> Ядро Xray ($XRAY_FORK_REPO $XRAY_FORK_TAG)..."
    if [[ -x "$XRAY_FORK_BIN" && -z "${RH_FORCE:-}" ]]; then
        echo "  Уже лежит: $("$XRAY_FORK_BIN" version 2>/dev/null | head -1 | awk '{print $2}'). Сменить — меню, пункт 2 -> 30."
        return 0
    fi
    xray_fork_fetch "$XRAY_FORK_REPO" "$XRAY_FORK_TAG" || return 1
    return 0
}

# Релизы репозитория $1 из GitHub API: 10 последних (с pre-release, без
# черновиков) и последний стабильный, если он старше этих десяти. Строки:
# тег<TAB>stable|pre<TAB>дата<TAB>есть сборка 1|0<TAB>latest|-
xray_core_releases() {
    local repo="$1" assets bin sums json
    assets=$(xray_core_assets "$repo") || return 1
    bin=${assets%%$'\t'*}; sums=${assets#*$'\t'}
    json=$(curl -fsSL --retry 2 --max-time 20 -H 'Accept: application/vnd.github+json' \
        "$XRAY_CORE_API/$repo/releases?per_page=50") || return 1
    jq -r --arg b "$bin" --arg s "$sums" --arg re "$XRAY_CORE_TAG_RE" '
        [ .[] | select((.draft | not) and (.tag_name | test($re))) ] as $r
        | ([ $r[] | select(.prerelease | not) ][0].tag_name // "") as $st
        | ($r[:10] + [ $r[10:][] | select(.tag_name == $st) ])[]
        | [ .tag_name,
            (if .prerelease then "pre" else "stable" end),
            ((.published_at // "")[:10]),
            (if ([.assets[].name] | index($b)) and ([.assets[].name] | index($s)) then "1" else "0" end),
            (if .tag_name == $st then "latest" else "-" end) ]
        | @tsv' <<< "$json" || return 1
    return 0
}

# Откат: ядро и сохранённая копия меняются местами (повторный откат вернёт
# новое ядро обратно)
xray_core_rollback() {
    local s
    if [[ ! -x "$XRAY_FORK_BIN.prev" ]]; then
        echo "  [СБОЙ] сохранённого ядра нет ($XRAY_FORK_BIN.prev)"
        return 1
    fi
    if ! "$XRAY_FORK_BIN.prev" version >/dev/null 2>&1; then
        echo "  [СБОЙ] сохранённое ядро не запускается — не откатываю"
        return 1
    fi
    [[ -e "$XRAY_FORK_BIN" ]] && mv -f "$XRAY_FORK_BIN" "$XRAY_FORK_BIN.swap"
    mv -f "$XRAY_FORK_BIN.prev" "$XRAY_FORK_BIN"
    [[ -e "$XRAY_FORK_BIN.swap" ]] && mv -f "$XRAY_FORK_BIN.swap" "$XRAY_FORK_BIN.prev"
    [[ -f "$XRAY_FORK_BIN.src" ]] && mv -f "$XRAY_FORK_BIN.src" "$XRAY_FORK_BIN.src.swap"
    if [[ -f "$XRAY_FORK_BIN.prev.src" ]]; then
        mv -f "$XRAY_FORK_BIN.prev.src" "$XRAY_FORK_BIN.src"
    else
        rm -f "$XRAY_FORK_BIN.src"
    fi
    [[ -f "$XRAY_FORK_BIN.src.swap" ]] && mv -f "$XRAY_FORK_BIN.src.swap" "$XRAY_FORK_BIN.prev.src"
    # Источник отката — в install.conf, чтобы передеплой и проверка его знали
    s=$(cat "$XRAY_FORK_BIN.src" 2>/dev/null || true)
    if [[ "$s" =~ ^([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)\ (v[0-9A-Za-z._-]+)$ ]]; then
        XRAY_FORK_REPO="${BASH_REMATCH[1]}"; XRAY_FORK_TAG="${BASH_REMATCH[2]}"
    fi
    echo "  Откат: в работе $(xray_core_src "$XRAY_FORK_BIN"), про запас — $(xray_core_src "$XRAY_FORK_BIN.prev")"
    return 0
}

# Спросить источник. Печатает выбранный репозиторий или «rollback».
xray_core_pick_source() {
    local i n=${#XRAY_CORE_SOURCES[@]} def=1 s repo mark c
    echo "  Источник ядра:" >&2
    for ((i = 0; i < n; i++)); do
        s=${XRAY_CORE_SOURCES[i]}; repo=${s%%|*}; mark=""
        [[ "$repo" == "$XRAY_FORK_REPO" ]] && { mark="   <- сейчас"; def=$((i + 1)); }
        printf '   %d) %-27s %s%s\n' $((i + 1)) "$repo" "${s#*|}" "$mark" >&2
    done
    [[ -x "$XRAY_FORK_BIN.prev" ]] \
        && printf '   r) откатить на сохранённое: %s\n' "$(xray_core_src "$XRAY_FORK_BIN.prev")" >&2
    echo "   0) отмена" >&2
    while true; do
        read -ep "  Выбор [$def]: " c
        c=$(echo "$c" | tr -d '[:space:]'); c=${c:-$def}
        if [[ "$c" == 0 ]]; then
            return 1
        elif [[ "$c" =~ ^[Rr]$ && -x "$XRAY_FORK_BIN.prev" ]]; then
            echo rollback; return 0
        elif [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= n )); then
            s=${XRAY_CORE_SOURCES[c - 1]}; echo "${s%%|*}"; return 0
        fi
        echo "  Нет такого пункта." >&2
    done
}

# Спросить релиз репозитория $1: список из GitHub или ручной ввод.
# Печатает выбранный тег.
xray_core_pick_tag() {
    local repo="$1" rel=() tag kind date ok latest i def="" c t note
    echo "  Релизы $repo (GitHub, сейчас):" >&2
    if mapfile -t rel < <(xray_core_releases "$repo") && (( ${#rel[@]} )); then
        for ((i = 0; i < ${#rel[@]}; i++)); do
            IFS=$'\t' read -r tag kind date ok latest <<< "${rel[i]}"
            note=""
            if [[ "$latest" == latest ]]; then note="стабильный, ПОСЛЕДНИЙ"
            elif [[ "$kind" == pre ]]; then note="pre-release"
            else note="стабильный"; fi
            [[ "$ok" == 1 ]] || note="$note; нет сборки под $(uname -m)"
            [[ "$repo" == "$XRAY_FORK_REPO" && "$tag" == "$XRAY_FORK_TAG" ]] && note="$note   <- сейчас"
            printf '   %2d) %-24s %s  %s\n' $((i + 1)) "$tag" "$date" "$note" >&2
            # По умолчанию: тот же релиз, если источник не меняли; иначе — последний стабильный
            if [[ "$repo" == "$XRAY_FORK_REPO" && "$tag" == "$XRAY_FORK_TAG" ]]; then def=$((i + 1))
            elif [[ -z "$def" && "$latest" == latest && "$repo" != "$XRAY_FORK_REPO" ]]; then def=$((i + 1)); fi
        done
    else
        echo "   (список не получен: GitHub API недоступен или лимит запросов — введите тег вручную)" >&2
    fi
    echo "    m) ввести тег вручную     0) отмена" >&2
    while true; do
        if [[ -n "$def" ]]; then read -ep "  Выбор [$def]: " c; else read -ep "  Выбор: " c; fi
        c=$(echo "$c" | tr -d '[:space:]'); c=${c:-$def}
        if [[ "$c" == 0 ]]; then
            return 1
        elif [[ -n "$c" && ! "$c" =~ ^[0-9]+$ ]]; then
            # «m» — спросить тег; любой другой нечисловой ввод и есть тег
            if [[ "$c" =~ ^[Mm]$ ]]; then read -ep "  Тег релиза (например v26.10.31): " t; else t="$c"; fi
            t=$(echo "$t" | tr -d '[:space:]')
            [[ -n "$t" && "$t" != v* ]] && t="v$t"
            if [[ "$t" =~ $XRAY_CORE_TAG_RE ]]; then echo "$t"; return 0; fi
            echo "  '$t' — не похоже на тег релиза." >&2
        elif [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#rel[@]} )); then
            IFS=$'\t' read -r tag kind date ok latest <<< "${rel[c - 1]}"
            if [[ "$ok" == 1 ]]; then echo "$tag"; return 0; fi
            echo "  В релизе $tag нет сборки под $(uname -m) или файла с суммой — выберите другой." >&2
        else
            echo "  Нет такого пункта." >&2
        fi
    done
}

# Из меню: выбрать источник и релиз (или откат), скачать и пересоздать
# контейнер. Файл подключён одним томом, и подмена его содержимого без
# пересоздания контейнера не видна, а compose при этом не меняется — поэтому
# --force-recreate (RH_NODE_RECREATE). Сторожа предупреждает comp_node.
comp_xray_fork_menu() {
    local RH_FORCE=1 RH_NODE_RECREATE=1 repo tag a
    # Без local: выбор запоминается в install.conf (save_state после пункта меню)
    XRAY_FORK=y
    if [[ -n "${NONINTERACTIVE:-}" ]]; then
        comp_xray_fork || return 1
    else
        echo "  В контейнере сейчас: Xray $(xray_fork_running_version)"
        [[ -x "$XRAY_FORK_BIN" ]] && echo "  Файл ядра: $(xray_core_src "$XRAY_FORK_BIN")"
        repo=$(xray_core_pick_source) || { echo "  Отменено, ничего не менял."; return 0; }
        if [[ "$repo" == rollback ]]; then
            read -ep "  Откатить ядро и перезапустить ноду (~10 с простоя)? [y/N]: " a
            [[ "$a" =~ ^[Yy]$ ]] || { echo "  Отменено, ничего не менял."; return 0; }
            xray_core_rollback || return 1
        else
            tag=$(xray_core_pick_tag "$repo") || { echo "  Отменено, ничего не менял."; return 0; }
            read -ep "  Поставить $repo $tag и перезапустить ноду (~10 с простоя)? [y/N]: " a
            [[ "$a" =~ ^[Yy]$ ]] || { echo "  Отменено, ничего не менял."; return 0; }
            xray_fork_fetch "$repo" "$tag" || return 1
        fi
    fi
    comp_node || return 1
    echo "  В контейнере сейчас: Xray $(xray_fork_running_version)"
    return 0
}

# ===== lib/62-geodata.sh ===============================================
# ##########################################################################
#  GEO-БАЗЫ
#  geoip.dat и geosite.dat от Loyalsoldier для Xray внутри ноды. Установщик
#  кладёт их один раз, дальше их обновляет само ядро Xray — без перезапуска.
# ##########################################################################

# Встроенные в образ ноды базы обновляются только вместе с образом. Свежие базы
# Loyalsoldier выходят каждый день; в них то, по чему маршрутизирует ядро
# (category-ru, geoip ru и т.д.). Поэтому подключаем свои.
#
# Обновляет их ядро: в конфиг-профиле панели блок geodata (cron, outbound,
# assets). Xray качает файл во временный рядом, переименовывает на место и
# перечитывает базы на лету, клиенты не рвутся. Для этого в контейнер
# подключается весь каталог и с записью: в пофайловый том :ro ядро не запишет,
# а замену файла через переименование пофайловый том не увидит.

geodata_present() {
    [[ -s "$GEODATA_DIR/geoip.dat" && -s "$GEODATA_DIR/geosite.dat" ]] && return 0
    return 1
}

# Подключён каталог целиком (как надо), а не отдельные файлы
geodata_mounted() {
    grep -qE "^[[:space:]]*-[[:space:]]*$GEODATA_DIR:/usr/local/share/xray[[:space:]]*$" \
        /opt/remnanode/docker-compose.yml 2>/dev/null
}

# Старая схема: пофайловые тома :ro и таймер geo-update с перезапуском ноды
geodata_legacy_mount() {
    grep -q "$GEODATA_DIR/geosite.dat:" /opt/remnanode/docker-compose.yml 2>/dev/null
}

geodata_legacy_timer() {
    systemctl is-enabled --quiet geo-update.timer 2>/dev/null
}

# Том баз в compose ноды: пофайловые строки старой схемы заменяются одной
# строкой каталога; если томов нет вовсе — секция дописывается в конец.
# Бэкап compose — рядом, с датой.
geodata_compose_fix() {
    local c="$1" line="      - $GEODATA_DIR:/usr/local/share/xray"
    cp -a "$c" "$c.bak.$(date +%Y%m%d%H%M%S)"
    if grep -q "$GEODATA_DIR/geo" "$c"; then
        awk -v line="$line" -v d="$GEODATA_DIR/geo" '
            index($0, d) { if (!done) { print line; done=1 }; next }
            { print }' "$c" > "$c.new" || return 1
    elif grep -qE '^[[:space:]]+volumes:' "$c"; then
        awk -v line="$line" '{ print } /^[[:space:]]+volumes:/ { print line }' "$c" > "$c.new" || return 1
    else
        { cat "$c"; echo "    volumes:"; echo "$line"; } > "$c.new" || return 1
    fi
    chmod 600 "$c.new"; mv -f "$c.new" "$c"
    grep -qxF -- "$line" "$c"
}

# Первая загрузка баз. Сверяет sha256 с опубликованной суммой: база, не
# прошедшая проверку, в ноду не попадёт. Кладёт через переименование, как и
# само ядро, — нода, если уже работает, читает либо старый файл, либо новый.
geodata_download() {
    local tmp f want got changed=0
    mkdir -p "$GEODATA_DIR"
    tmp=$(mktemp -d "$GEODATA_DIR/.dl.XXXXXX") || return 1
    for f in geoip.dat geosite.dat; do
        if ! curl -fsSL --retry 3 --max-time 300 -o "$tmp/$f" "$GEODATA_URL/$f" \
           || ! curl -fsSL --retry 3 --max-time 60 -o "$tmp/$f.sha256sum" "$GEODATA_URL/$f.sha256sum"; then
            echo "  ОШИБКА: не удалось скачать $f, базы не тронуты"
            rm -rf "$tmp"; return 1
        fi
        want=$(awk '{print $1}' "$tmp/$f.sha256sum")
        got=$(sha256sum "$tmp/$f" | awk '{print $1}')
        if [[ -z "$want" || "$want" != "$got" ]]; then
            echo "  ОШИБКА: $f не прошёл проверку sha256, базы не тронуты"
            rm -rf "$tmp"; return 1
        fi
    done
    for f in geoip.dat geosite.dat; do
        if cmp -s "$tmp/$f" "$GEODATA_DIR/$f"; then continue; fi
        chmod 644 "$tmp/$f"
        mv -f "$tmp/$f" "$GEODATA_DIR/$f"
        changed=1
    done
    rm -rf "$tmp"
    if [[ $changed -eq 1 ]]; then echo "  Базы скачаны и проверены"
    else echo "  Базы не изменились"; fi
    geodata_download_ru
    return 0
}

# geosite-ru.dat (runetfreedom). Профиль с ассетом geosite-ru.dat и правилом
# ext:geosite-ru.dat:… без файла не стартует: при первом применении конфига нода
# качает его сама, а в РФ GitHub бывает недоступен — тогда кладётся пустышка и
# Xray падает. Поэтому кладём файл заранее. Суммы автор не публикует, проверяем
# размер (настоящий файл — несколько МБ). Не скачался — не сбой установки:
# предупреждаем, файл подложить вручную до привязки профиля.
GEODATA_RU_MIN_BYTES=1000000
geodata_download_ru() {
    local tmp="$GEODATA_DIR/.geosite-ru.dat.$$" size
    if ! curl -fsSL --retry 3 --max-time 300 -o "$tmp" "$GEODATA_RU_URL"; then
        rm -f "$tmp"
        echo "  ВНИМАНИЕ: geosite-ru.dat не скачался. Если в профиле ноды есть ассет geosite-ru.dat,"
        echo "  положите файл в $GEODATA_DIR до привязки профиля, иначе Xray не стартует"
        return 0
    fi
    size=$(stat -c %s "$tmp" 2>/dev/null || echo 0)
    if (( size < GEODATA_RU_MIN_BYTES )); then
        rm -f "$tmp"
        echo "  ВНИМАНИЕ: geosite-ru.dat подозрительно мал ($size байт), не кладу"
        return 0
    fi
    if cmp -s "$tmp" "$GEODATA_DIR/geosite-ru.dat"; then rm -f "$tmp"; return 0; fi
    chmod 644 "$tmp"
    mv -f "$tmp" "$GEODATA_DIR/geosite-ru.dat"
    echo "  geosite-ru.dat (заблокированное в РФ) положен"
    return 0
}

# Блок для конфиг-профиля панели: его вставляют в профиль сами, установщик
# в панель не ходит. Одна строка на вывод — чтобы скопировать целиком.
geodata_profile_block() {
    printf '"geodata": {"cron": "17 1 * * *", "outbound": "DIRECT", "assets": [{"url": "%s/geoip.dat", "file": "geoip.dat"}, {"url": "%s/geosite.dat", "file": "geosite.dat"}, {"url": "%s", "file": "geosite-ru.dat"}]}\n' \
        "$GEODATA_URL" "$GEODATA_URL" "$GEODATA_RU_URL"
}

# Возраст баз — для мониторинга: раз в 15 минут cron кладёт время изменения
# файлов в текстовый сборщик node_exporter. Обновление сломалось (пропал блок
# geodata в профиле, нода не видит GitHub) — мониторинг узнает об этом сам.
GEODATA_AGE_CRON="/etc/cron.d/rwmon-geodata"
GEODATA_PROM_DIR="/var/lib/prometheus/node-exporter"

geodata_age_cron() {
    cat > "$GEODATA_AGE_CRON" <<EOF
# fixerror-node: возраст geo-баз для node_exporter (алерт мониторинга «Geo-базы не обновляются»)
*/15 * * * * root d=$GEODATA_PROM_DIR; [ -d \$d ] && { for f in geoip geosite; do echo "rwmon_geodata_mtime_seconds{file=\"\$f.dat\"} \$(stat -c \%Y $GEODATA_DIR/\$f.dat 2>/dev/null || echo 0)"; done > \$d/rwmon-geodata.prom.tmp && mv \$d/rwmon-geodata.prom.tmp \$d/rwmon-geodata.prom; }
EOF
    chmod 644 "$GEODATA_AGE_CRON"
}

comp_geodata() {
    echo ">>> Geo-базы Loyalsoldier..."
    if ! geodata_download; then
        geodata_present || { echo "  [СБОЙ] баз нет — нода работала бы на встроенных"; return 1; }
        echo "  Прежние базы на месте — продолжаю с ними."
    fi
    geodata_present || { echo "  [СБОЙ] баз нет после скачивания"; return 1; }
    echo "  Базы на месте: $(du -ch "$GEODATA_DIR"/*.dat | tail -1 | cut -f1)"
    node_dir_perms
    geodata_age_cron

    # Прежнее обновление таймером перезапускало ноду. Теперь базы обновляет
    # ядро — таймер выключаем, чтобы не было двух обновлений и лишних
    # перезапусков. Файлы таймера и скрипт не удаляем.
    if geodata_legacy_timer; then
        systemctl disable --now geo-update.timer >>"$SETUP_LOG" 2>&1 || true
        echo "  Старый таймер geo-update выключен (файлы оставлены)"
    fi

    # Нода уже стоит, а каталог в compose не подключён — правим том в её
    # compose (остальное, и SECRET_KEY, не трогаем) и пересоздаём контейнер.
    # В полной установке не нужно: следующим шагом нода и так передеплоится.
    if [[ -z "${RH_FULL_INSTALL:-}" && -f /opt/remnanode/docker-compose.yml ]] && ! geodata_mounted; then
        echo "  Подключаю каталог баз к уже установленной ноде..."
        geodata_compose_fix /opt/remnanode/docker-compose.yml || return 1
        node_planned "подключение каталога geo-баз"
        if ! ( cd /opt/remnanode && docker compose up -d ) >>"$SETUP_LOG" 2>&1; then
            echo "  [СБОЙ] docker compose up не отработал (см. $SETUP_LOG)"
            return 1
        fi
        echo "  Нода пересоздана с каталогом баз"
    fi
    echo "  Обновлять базы будет ядро Xray. Добавьте в конфиг-профиль ноды в панели"
    echo "  (верхний уровень, рядом с \"inbounds\") этот блок:"
    echo "    $(geodata_profile_block)"
    return 0
}

# ===== lib/64-xrayclient.sh ============================================
# ##########################################################################
#  СВОЙ XRAY-КЛИЕНТ НА НОДАХ В РФ
#  Через него ходят Telegram-уведомления ноды: api.telegram.org из РФ закрыт.
#  Конфиг — «Автовыбор» из подписки FixErrorVPN, обновление раз в 6 часов.
# ##########################################################################

# Зачем подписка, а не конфиг руками. Серверы в панели добавляются и меняются,
# а конфиг, вписанный руками один раз, тихо устаревает: однажды все его серверы
# окажутся мёртвыми, и нода перестанет сообщать, что с ней что-то не так.
# Из подписки берётся конфиг «Автовыбор» шаблона AutoBalancer — тот же, что
# у клиентов: российское напрямую, остальное через лучший живой сервер.
#
# Что защищает от поломки. Новый конфиг ставится, только если прошёл
# xray -test и через него открылся Telegram; иначе возвращается прежний.
# Входы всегда принудительно на 127.0.0.1:10808/10809, что бы ни пришло.

xrayc_wanted() {
    [[ "${INSTALL_XRAY_CLIENT:-n}" =~ ^[Yy]$ ]] && return 0
    return 1
}

# Архитектура в имени архива релиза Xray
xrayc_asset_name() {
    case "$(uname -m)" in
        x86_64|amd64)  echo "Xray-linux-64.zip" ;;
        aarch64|arm64) echo "Xray-linux-arm64-v8a.zip" ;;
        *) return 1 ;;
    esac
    return 0
}

# Бинарник из официального релиза XTLS, со сверкой SHA-256 из .dgst
xrayc_install_bin() {
    local asset t want got
    asset=$(xrayc_asset_name) || { echo "  [СБОЙ] архитектура $(uname -m) не поддерживается"; return 1; }
    t=$(mktemp -d)
    if ! curl -fsSL --retry 2 --max-time 180 -o "$t/x.zip" "$XRAYC_REL_URL/$asset" \
       || ! curl -fsSL --retry 2 --max-time 60 -o "$t/x.dgst" "$XRAYC_REL_URL/$asset.dgst"; then
        rm -rf "$t"; echo "  [СБОЙ] не удалось скачать Xray с GitHub"; return 1
    fi
    want=$(awk -F'= *' 'toupper($1) ~ /^SHA2-256/ {print $2; exit}' "$t/x.dgst" | tr -d '[:space:]')
    got=$(sha256sum "$t/x.zip" | awk '{print $1}')
    if [[ -z "$want" || "$want" != "$got" ]]; then
        rm -rf "$t"; echo "  [СБОЙ] контрольная сумма архива Xray не совпала — не ставлю"; return 1
    fi
    if ! unzip -o -q "$t/x.zip" xray -d "$t" || ! "$t/xray" version >/dev/null 2>&1; then
        rm -rf "$t"; echo "  [СБОЙ] архив Xray не распаковался"; return 1
    fi
    if [[ -x "$XRAYC_BIN" ]] && cmp -s "$t/xray" "$XRAYC_BIN"; then
        echo "  Xray уже последней версии: $("$XRAYC_BIN" version | awk 'NR==1{print $2}')"
    else
        install -m 755 "$t/xray" "$XRAYC_BIN"
        echo "  Xray: $("$XRAYC_BIN" version | awk 'NR==1{print $2}')"
    fi
    rm -rf "$t"
    return 0
}

xrayc_write_units() {
    # Своя служба — только если её ещё нет: на нодах, где xray ставили
    # установщиком XTLS, его служба остаётся как есть
    if ! systemctl cat xray.service >/dev/null 2>&1; then
        cat <<UNIT > "$XRAYC_UNIT"
[Unit]
Description=Xray-клиент ноды (Telegram-уведомления), только 127.0.0.1
After=network-online.target
Wants=network-online.target

[Service]
User=nobody
NoNewPrivileges=true
ExecStart=$XRAYC_BIN run -config $XRAYC_CFG
Restart=on-failure
RestartSec=5
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
UNIT
    fi
    # Geo-базы — те же, что у ноды: их обновляет ядро ноды (блок geodata в профиле)
    mkdir -p "$(dirname "$XRAYC_DROPIN")"
    cat <<UNIT > "$XRAYC_DROPIN"
# fixerror-node: geo-базы — общие с нодой ($GEODATA_DIR, обновляет ядро ноды)
[Service]
Environment=XRAY_LOCATION_ASSET=$GEODATA_DIR
UNIT
    cat <<UNIT > "$XRAYC_SUB_UNIT"
[Unit]
Description=Конфиг xray-клиента из подписки FixErrorVPN (Автовыбор)
Wants=network-online.target
After=network-online.target xray.service

[Service]
Type=oneshot
ExecStart=$XRAYC_UPDATER
UNIT
    cat <<'UNIT' > "$XRAYC_SUB_TIMER"
[Unit]
Description=Обновление конфига xray-клиента из подписки раз в 6 часов

[Timer]
OnBootSec=5min
OnUnitActiveSec=6h
RandomizedDelaySec=20min
Persistent=true

[Install]
WantedBy=timers.target
UNIT
    return 0
}

# Скрипт обновления. Пути вписываются при установке; переменные окружения
# XSUB_* их подменяют — так скрипт проверяется тестами без сервера.
xrayc_write_updater() {
    {
        cat <<HEAD
#!/bin/bash
# xray-sub-update — конфиг xray-клиента ноды из подписки FixErrorVPN («Автовыбор»).
# Новый конфиг ставится, только если прошёл xray -test и через него открылся
# Telegram; иначе возвращается прежний. Ссылка подписки — в URL_FILE (600).
set -u
URL_FILE=\${XSUB_URL_FILE:-$XRAYC_SUB_FILE}
CFG=\${XSUB_CFG:-$XRAYC_CFG}
XRAY=\${XSUB_XRAY:-$XRAYC_BIN}
ASSET=\${XSUB_ASSET:-$GEODATA_DIR}
STATE=\${XSUB_STATE:-/var/lib/xray-sub}
NOTIFY=\${XSUB_NOTIFY:-$NOTIFY_BIN}
PROXY=$XRAYC_PROXY
HEAD
        cat <<'BODY'
PREV=$CFG.prev
mkdir -p "$STATE"
log(){ echo "$*"; logger -t xray-sub "$*" 2>/dev/null || true; }
# Ошибка: в журнал всегда, в Telegram — не чаще раза в сутки
fail(){
    log "ОШИБКА: $*"
    if [ -z "$(find "$STATE/notified" -mmin -1440 2>/dev/null)" ] && [ -x "$NOTIFY" ]; then
        "$NOTIFY" "⚠️ <b>xray-клиент: не обновился конфиг из подписки</b>: $*" >/dev/null 2>&1 && touch "$STATE/notified"
    fi
    exit 1
}
[ -s "$URL_FILE" ] || fail "нет ссылки подписки ($URL_FILE)"
URL=$(tr -d ' \r\n' < "$URL_FILE")
VER=$("$XRAY" version 2>/dev/null | awk 'NR==1{print $2}')
HWID="srv-$(sha256sum /etc/machine-id 2>/dev/null | cut -c1-16)"
T=$(mktemp -d /var/tmp/xsub.XXXXXX); trap 'rm -rf "$T"' EXIT

# Правило ответов «FixErrorVPN Xray» отдаёт Xray JSON по такому User-Agent
get(){ curl -fsS -m 40 "$@" -o "$T/sub.json" \
        -H "User-Agent: FixErrorVPN-server Xray-core/${VER:-0}" -H "x-hwid: $HWID" \
        -H "x-device-os: Linux" -H "x-device-model: $(hostname -s)" "$URL"; }
# Сначала напрямую, при неудаче — через сам клиент
get 2>/dev/null || get -x "$PROXY" 2>/dev/null || fail "подписка не скачалась"

python3 - "$T/sub.json" "$T/new.json" <<'PY' || fail "в подписке нет конфига «Автовыбор» (балансировщик Default_Balancer)"
import json, sys
d = json.load(open(sys.argv[1]))
items = d if isinstance(d, list) else [d]
pick = next((c for c in items if isinstance(c, dict) and any(b.get('tag') == 'Default_Balancer'
             for b in c.get('routing', {}).get('balancers', []))), None)
if not pick or sum(1 for o in pick.get('outbounds', []) if str(o.get('tag', '')).startswith('proxy')) < 2:
    sys.exit(1)
pick.pop('remarks', None)
# Входы — только наши порты и только localhost, что бы ни пришло
pick['inbounds'] = [i for i in pick.get('inbounds', []) if i.get('port') in (10808, 10809)]
for i in pick['inbounds']:
    i['listen'] = '127.0.0.1'
if len(pick['inbounds']) != 2:
    sys.exit(1)
json.dump(pick, open(sys.argv[2], 'w'), indent=2, ensure_ascii=False)
PY

if cmp -s "$T/new.json" "$CFG"; then log "без изменений"; rm -f "$STATE/notified"; exit 0; fi
XRAY_LOCATION_ASSET=$ASSET "$XRAY" run -test -config "$T/new.json" >"$T/test.log" 2>&1 \
    || fail "новый конфиг не прошёл xray -test: $(tail -1 "$T/test.log")"

had_prev=0
[ -f "$CFG" ] && cp -a "$CFG" "$PREV" && had_prev=1
mkdir -p "$(dirname "$CFG")"
install -m 644 "$T/new.json" "$CFG"
systemctl restart xray
ok=0
for n in 1 2 3 4 5 6; do
    sleep "${XSUB_WAIT:-5}"
    code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' -x "$PROXY" https://api.telegram.org || true)
    [ -n "$code" ] && [ "$code" != "000" ] && { ok=1; break; }
done
if [ $ok = 1 ]; then
    n=$(python3 -c "import json,sys;print(sum(1 for o in json.load(open(sys.argv[1]))['outbounds'] if str(o.get('tag','')).startswith('proxy')))" "$CFG")
    log "конфиг обновлён из подписки: серверов $n, Telegram через клиент открывается"
    rm -f "$STATE/notified"
    exit 0
fi
if [ $had_prev = 1 ]; then
    cp -a "$PREV" "$CFG"; systemctl restart xray
    fail "через новый конфиг не открылся Telegram — вернул прежний"
fi
mv -f "$CFG" "$CFG.bad"; systemctl stop xray
fail "через конфиг из подписки не открылся Telegram (прежнего конфига не было)"
BODY
    } > "$XRAYC_UPDATER"
    chmod 755 "$XRAYC_UPDATER"
    return 0
}

xrayc_write_url() {
    mkdir -p "$(dirname "$XRAYC_SUB_FILE")"
    ( umask 077; printf '%s\n' "$XRAY_SUB_URL" > "$XRAYC_SUB_FILE" )
    chmod 600 "$XRAYC_SUB_FILE"
    return 0
}

comp_xray_client() {
    echo ">>> Свой xray-клиент для Telegram (конфиг из подписки FixErrorVPN)..."
    ask_xray_sub || return 1
    [[ -d "$GEODATA_DIR" ]] || echo "  [ВНИМАНИЕ] нет $GEODATA_DIR — без geo-баз конфиг не пройдёт проверку (пункт 2 -> 25)"
    xrayc_install_bin || return 1
    xrayc_write_url
    xrayc_write_updater
    xrayc_write_units
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1
    if ! "$XRAYC_UPDATER"; then
        echo "  [СБОЙ] конфиг из подписки не встал (журнал: journalctl -t xray-sub)"
        return 1
    fi
    systemctl enable xray.service >>"$SETUP_LOG" 2>&1 || true
    systemctl enable --now xray-sub-update.timer >>"$SETUP_LOG" 2>&1 || true
    if ! ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -qx '127.0.0.1:10808'; then
        echo "  [СБОЙ] xray не слушает 127.0.0.1:10808"
        return 1
    fi
    echo "  Слушает 127.0.0.1:10808 (socks) и 10809 (http); для Telegram: TG_PROXY=$XRAYC_PROXY"
    echo "  Обновление конфига: раз в 6 часов (xray-sub-update.timer), журнал: journalctl -t xray-sub"
    return 0
}

comp_xray_client_menu() { INSTALL_XRAY_CLIENT="y"; comp_xray_client || return 1; save_state; return 0; }

# ===== lib/70-web.sh ===================================================
# ##########################################################################
#  ВЕБ
#  Сайт ноды в nginx и node-pull: wildcard-сертификат и сайт утилит
#  нода забирает с панели, своих сертификатов на ноде нет
# ##########################################################################

# Как это устроено. На панели лежит набор bundle.tar.gz: wildcard-сертификат
# и файлы сайта. У ноды свой ключ, на панели в authorized_keys пользователя
# node-pull — строка этого ключа с from="IP ноды" и command="cat набора":
# ключ умеет только забрать набор и только с адреса ноды. Таймер node-pull
# раз в 6 часов забирает набор и ставит, если что-то изменилось.
#
# Строку на панель добавляет человек: установщик печатает её готовой.

# Порт SSH панели для node-pull. Пусто — такой же, как SSH_PORT нод.
PANEL_SSH_PORT="${PANEL_SSH_PORT:-}"

web_site_file() {
    if [[ "${NODE_ROLE:-reality}" == "cdn" ]]; then
        echo "$NGINX_AVAIL/${CDN_DOMAIN}.conf"
    else
        echo "$NGINX_AVAIL/stub.conf"
    fi
    return 0
}

# Общий хвост: сайт утилит, как на самой панели
web_render_site_body() {
    cat <<'EOF'
    root /var/www/stub;
    index index.html;
    charset utf-8;

    add_header Content-Security-Policy "default-src 'self'; img-src 'self' data:; connect-src 'none'" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "no-referrer" always;

    error_page 404 /404.html;

    # Адреса файлов с ?v=версия — кэшируем надолго
    location /assets/ {
        add_header Cache-Control "public, max-age=31536000, immutable" always;
        add_header Content-Security-Policy "default-src 'self'; img-src 'self' data:; connect-src 'none'" always;
        add_header X-Content-Type-Options "nosniff" always;
    }

    location / {
        add_header Cache-Control "no-cache" always;
        add_header Content-Security-Policy "default-src 'self'; img-src 'self' data:; connect-src 'none'" always;
        add_header X-Content-Type-Options "nosniff" always;
        add_header Referrer-Policy "no-referrer" always;
        try_files $uri $uri/ =404;
    }
EOF
    return 0
}

web_render_site() {
    echo "$NGINX_MARK"
    if [[ "${NODE_ROLE:-reality}" == "cdn" ]]; then
        cat <<EOF
# $CDN_DOMAIN — origin за CDN: сайт утилит + XHTTP в Xray (127.0.0.1:$CDN_XHTTP_PORT).
# Сертификат и сайт приходят с панели: node-pull (таймер node-pull.timer).

# Пул соединений nginx -> Xray (XHTTP). Без него nginx открывает
# новое TCP-соединение к Xray на каждый запрос packet-up.
upstream xhttp_backend {
    server 127.0.0.1:$CDN_XHTTP_PORT;
    keepalive 64;
    keepalive_requests 100000;
    keepalive_timeout 60s;
}

server {
    listen 80;
    server_name $CDN_DOMAIN;
    server_tokens off;

    location / {
        return 301 https://\$host\$request_uri;
    }
}

server {
    listen 443 ssl http2;
    server_name $CDN_DOMAIN;
    server_tokens off;

    # Wildcard-сертификат с панели (node-pull)
    ssl_certificate     $NGINX_SSL/fullchain.pem;
    ssl_certificate_key $NGINX_SSL/privkey.pem;

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 1d;

    # Через CDN в packet-up идёт очень много запросов на одно соединение
    keepalive_requests 100000;

    # Заголовки отправки XHTTP ~23 КБ (данные в X-Data-N) — с запасом
    large_client_header_buffers 8 16k;

    # 1. Сайт утилит (файлы приходят через node-pull)
EOF
        web_render_site_body
        cat <<EOF

    # 2. Транспорт XHTTP за CDN
    location $CDN_PATH {
        proxy_pass http://xhttp_backend;

        proxy_http_version 1.1;
        proxy_set_header Connection "";
        proxy_set_header Host \$host;

        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        proxy_request_buffering off;
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
        client_max_body_size 0;

        access_log off;

        add_header Cache-Control "no-store, no-cache, must-revalidate, proxy-revalidate" always;
        add_header Pragma "no-cache" always;
        add_header Expires "0" always;
    }
}
EOF
    else
        cat <<EOF
# $STUB_NAMES — сайт утилит.
# Файлы и сертификат приходят с панели: node-pull (таймер node-pull.timer).
# Xray отдаёт сюда трафик Reality (self-steal) через PROXY protocol.

server {
    listen 80;
    server_name _;
    location / {
        return 301 https://\$host\$request_uri;
    }
}

# Всё, что пришло не на наши имена: обрываем TLS, сертификат не показываем.
# Слушаем только 127.0.0.1 — сюда ходит Xray с этой же машины.
server {
    listen 127.0.0.1:$SELFSTEAL_PORT ssl http2 proxy_protocol default_server;
    server_name _;
    ssl_reject_handshake on;
}

server {
    listen 127.0.0.1:$SELFSTEAL_PORT ssl http2 proxy_protocol;
    server_name $STUB_NAMES;

    ssl_certificate     $NGINX_SSL/fullchain.pem;
    ssl_certificate_key $NGINX_SSL/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers 'ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305';

    real_ip_header proxy_protocol;
    set_real_ip_from 127.0.0.1;

    # Дальше — как у сайта на панели
EOF
        web_render_site_body
        echo "}"
    fi
    return 0
}

# До первого забора с панели nginx нужен хоть какой-то сертификат — иначе
# nginx -t не пройдёт и конфиг не встанет. Самоподписанный на 30 дней;
# node-pull заменит его настоящим при первом же заборе.
web_placeholder() {
    install -d -m 755 "$NGINX_SSL"
    if [[ ! -s "$NGINX_SSL/fullchain.pem" || ! -s "$NGINX_SSL/privkey.pem" ]]; then
        openssl req -x509 -nodes -newkey rsa:2048 -days 30 -subj "/CN=placeholder.invalid" \
            -keyout "$NGINX_SSL/privkey.pem" -out "$NGINX_SSL/fullchain.pem" >>"$SETUP_LOG" 2>&1 || return 1
        chmod 600 "$NGINX_SSL/privkey.pem"; chmod 644 "$NGINX_SSL/fullchain.pem"
        echo "  Временный сертификат положен — его заменит node-pull."
    fi
    if [[ ! -f "$STUB_ROOT/index.html" ]]; then
        install -d -m 755 "$STUB_ROOT"
        printf '<!doctype html><meta charset="utf-8"><title>…</title>\n' > "$STUB_ROOT/index.html"
        chmod 644 "$STUB_ROOT/index.html"
    fi
    return 0
}

# Лимиты nginx в nginx.conf. Пакетный конфиг Ubuntu даёт worker_connections 768:
# на 2 vCPU это около 1536 соединений, а CDN-нода в вечерний пик держит ~1350
# (узлы CDN + пул к Xray). При упоре nginx отбрасывает CDN, тот переподключается,
# и нагрузка растёт. Правка идемпотентна; копия nginx.conf — в $1 (для отката).
nginx_tune_limits() {
    local conf=/etc/nginx/nginx.conf
    [[ -f "$conf" ]] || return 0
    cp -a "$conf" "$1"
    sed -i -E 's/^([[:space:]]*worker_connections)[[:space:]]+[0-9]+;/\1 4096;/' "$conf"
    if grep -qE '^[[:space:]]*worker_rlimit_nofile' "$conf"; then
        sed -i -E 's/^([[:space:]]*worker_rlimit_nofile)[[:space:]]+[0-9]+;/\1 16384;/' "$conf"
    else
        sed -i '/^worker_processes/a worker_rlimit_nofile 16384;' "$conf"
    fi
}

# Пишет конфиг сайта, публикует, проверяет nginx -t; при провале — откат.
# Чужой файл с тем же именем (без нашей метки) сначала копируется в бэкап.
comp_web_site() {
    validate_role || { echo "  [СБОЙ] роль ноды задана неверно (NODE_ROLE/CDN_*)"; return 1; }
    echo ">>> Сайт ноды в nginx ($NODE_ROLE)..."
    command -v nginx >/dev/null 2>&1 || { echo "  [СБОЙ] nginx не установлен"; return 1; }
    web_placeholder || { echo "  [СБОЙ] не создать временный сертификат"; return 1; }
    nginx_default_remove || true

    local f name bak="" new
    f=$(web_site_file); name=$(basename "$f")
    new=$(mktemp)
    web_render_site > "$new"
    if [[ -f "$f" ]] && ! head -1 "$f" | grep -qF "$NGINX_MARK"; then
        mkdir -p "$RH_BACKUP_DIR"
        bak="$RH_BACKUP_DIR/$name.$(date +%Y%m%d%H%M%S)"
        cp -a "$f" "$bak"
        echo "  $name был не наш — копия в $bak"
    elif [[ -f "$f" ]]; then
        bak=$(mktemp); cp -a "$f" "$bak"
    fi
    install -m 644 "$new" "$f"; rm -f "$new"
    ln -sf "$f" "$NGINX_ENABLED/$name"
    local conf_bak; conf_bak=$(mktemp)
    nginx_tune_limits "$conf_bak"

    if nginx -t >>"$SETUP_LOG" 2>&1; then
        systemctl enable nginx >>"$SETUP_LOG" 2>&1 || true
        systemctl reload nginx >>"$SETUP_LOG" 2>&1 || systemctl restart nginx >>"$SETUP_LOG" 2>&1 || true
        systemctl is-active --quiet nginx || { echo "  [СБОЙ] nginx не запустился (см. $SETUP_LOG)"; return 1; }
        echo "  Опубликован $name, nginx -t прошёл."
        rm -f "$conf_bak"
        return 0
    fi
    echo "  [СБОЙ] nginx -t не прошёл с новым конфигом:"
    nginx -t 2>&1 | tail -3 | sed 's/^/    /'
    [[ -s "$conf_bak" ]] && cp -a "$conf_bak" /etc/nginx/nginx.conf
    rm -f "$conf_bak"
    if [[ -n "$bak" ]]; then
        cp -a "$bak" "$f"; echo "  Прежний $name возвращён."
    else
        rm -f "$NGINX_ENABLED/$name"; echo "  $name снят с публикации, чтобы nginx остался рабочим."
    fi
    return 1
}

# ---------------------------------------------------------------------------
#  node-pull
# ---------------------------------------------------------------------------

# Скрипт забора — тот же, что на всех нодах FixError; меняется только адрес
# и порт панели.
node_pull_write_script() {
    cat <<SCRIPT > "$NODE_PULL_BIN"
#!/bin/bash
# Забирает с панели набор (wildcard-сертификат + сайт утилит) и ставит, если что-то изменилось.
# Запуск: таймер node-pull.timer (раз в 6 часов и после загрузки) или вручную: node-pull
# Ключ и ключ хоста панели — в /etc/node-pull. Сайт — /var/www/stub, сертификат — /etc/nginx/ssl.
set -u
PANEL=$PANEL_IP
PORT=${PANEL_SSH_PORT:-$SSH_PORT}
C=$NODE_PULL_DIR
SSL=$NGINX_SSL
WWW=$STUB_ROOT
STATE=/var/lib/node-pull; mkdir -p \$STATE
# Под systemd вывод и так уходит в журнал — echo только когда вывод идёт не туда,
# иначе каждая строка в журнале двоится. Сверяем сам вывод с JOURNAL_STREAM
# (как велит systemd): одной переменной мало, её наследуют и чужие процессы.
IN_JOURNAL=0
[ -n "\${JOURNAL_STREAM:-}" ] && [ "\$JOURNAL_STREAM" = "\$(stat -Lc '%d:%i' /proc/\$\$/fd/1 2>/dev/null)" ] && IN_JOURNAL=1
log(){ [ \$IN_JOURNAL = 1 ] || echo "\$*"; logger -t node-pull "\$*"; }

# Только один забор за раз: таймер и ручной запуск не должны мешать друг другу
exec 9>/run/node-pull.lock
flock -n 9 || { echo "забор уже идёт — дождитесь: journalctl -t node-pull -n 5"; exit 0; }
rm -rf "\$WWW".new.*   # остатки прерванного забора

# Ошибка: в журнал всегда, в Telegram — не чаще раза в 12 часов
fail(){
    log "ОШИБКА: \$*"
    # Пока стоит временный сертификат установщика, строку ключа на панель ещё
    # не добавили — это ожидаемо, в Telegram не пишем
    openssl x509 -in \$SSL/fullchain.pem -noout -subject 2>/dev/null | grep -q placeholder.invalid && exit 1
    if [ -z "\$(find \$STATE/notified -mmin -720 2>/dev/null)" ] && [ -x $NOTIFY_BIN ]; then
        $NOTIFY_BIN "⚠️ <b>Не обновился сертификат/сайт с панели</b>: \$*" && touch \$STATE/notified
    fi
    exit 1
}

T=\$(mktemp -d); trap 'rm -rf "\$T"' EXIT
ssh -p \$PORT -i \$C/key -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \\
    -o UserKnownHostsFile=\$C/known_hosts -o ConnectTimeout=15 -o LogLevel=ERROR \\
    $NODE_PULL_USER@\$PANEL > \$T/b.tgz 2>\$T/err || fail "панель не отдала набор (\$(head -c 200 \$T/err))"
mkdir \$T/x && tar -xzf \$T/b.tgz -C \$T/x 2>/dev/null || fail "набор повреждён"

# Проверки до установки: сертификат действует ещё сутки и подходит к ключу, сайт на месте
openssl x509 -in \$T/x/ssl/fullchain.pem -noout -checkend 86400 >/dev/null 2>&1 || fail "сертификат в наборе просрочен или битый"
a=\$(openssl x509 -in \$T/x/ssl/fullchain.pem -noout -pubkey 2>/dev/null | sha256sum)
b=\$(openssl pkey -in \$T/x/ssl/privkey.pem -pubout 2>/dev/null | sha256sum)
[ "\$a" = "\$b" ] || fail "ключ не подходит к сертификату"
[ -f \$T/x/site/index.html ] || fail "в наборе нет сайта"

changed=""
mkdir -p \$T/old
cmp -s \$T/x/ssl/fullchain.pem \$SSL/fullchain.pem && cmp -s \$T/x/ssl/privkey.pem \$SSL/privkey.pem || changed="\$changed сертификат"
diff -rq \$T/x/site \$WWW >/dev/null 2>&1 || changed="\$changed сайт"
[ -z "\$changed" ] && { log "без изменений"; exit 0; }

# Ставим, держа прежнее для отката
if [ -f \$SSL/fullchain.pem ]; then cp -p \$SSL/fullchain.pem \$SSL/privkey.pem \$T/old/ || fail "не сохранить прежний сертификат"; fi
install -d -m 755 \$SSL
install -m 644 \$T/x/ssl/fullchain.pem \$SSL/fullchain.pem || fail "не записать сертификат"
install -m 600 \$T/x/ssl/privkey.pem \$SSL/privkey.pem || fail "не записать ключ"
NEW=\$WWW.new.\$\$
rm -rf "\$NEW"
cp -a \$T/x/site "\$NEW" && chmod -R u=rwX,go=rX "\$NEW" || fail "не скопировать сайт"
# Подмена папки: старая уходит в \$T/old только когда новая готова, затем новая встаёт на место
if [ -d \$WWW ]; then mv \$WWW \$T/old/www || fail "не убрать старый сайт"; fi
if ! mv "\$NEW" \$WWW; then
    [ -d \$T/old/www ] && mv \$T/old/www \$WWW
    fail "не поставить новый сайт, прежний возвращён"
fi
[ -f \$WWW/index.html ] || fail "после подмены нет index.html"

if nginx -t >/dev/null 2>&1 && systemctl reload nginx; then
    log "обновлено:\$changed (сертификат до \$(openssl x509 -in \$SSL/fullchain.pem -noout -enddate | cut -d= -f2))"
    rm -f \$STATE/notified
else
    [ -f \$T/old/fullchain.pem ] && cp -p \$T/old/fullchain.pem \$T/old/privkey.pem \$SSL/
    [ -d \$T/old/www ] && { rm -rf \$WWW; mv \$T/old/www \$WWW; }
    nginx -t >/dev/null 2>&1 && systemctl reload nginx
    fail "nginx не принял новое, вернул прежнее"
fi
SCRIPT
    chmod 755 "$NODE_PULL_BIN"
    return 0
}

node_pull_write_units() {
    cat <<'UNIT' > "$NODE_PULL_UNIT"
[Unit]
Description=Сертификат и сайт с панели (node-pull)
Wants=network-online.target
After=network-online.target nginx.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/node-pull
UNIT
    cat <<'UNIT' > "$NODE_PULL_TIMER"
[Unit]
Description=Забор сертификата и сайта с панели раз в 6 часов

[Timer]
OnBootSec=3min
OnUnitActiveSec=6h
RandomizedDelaySec=20min

[Install]
WantedBy=timers.target
UNIT
    return 0
}

# Ключ ноды. Создаётся один раз: строка на панели привязана к нему, и новый
# ключ потребовал бы менять строку. Комментарий — имя ноды.
node_pull_key() {
    install -d -m 700 "$NODE_PULL_DIR"
    if [[ ! -s "$NODE_PULL_DIR/key" ]]; then
        ssh-keygen -q -t ed25519 -N "" -C "node-pull $SERVER_LABEL" -f "$NODE_PULL_DIR/key" <<< y >/dev/null 2>&1 || return 1
        echo "  Создан ключ ноды $NODE_PULL_DIR/key"
    fi
    chmod 600 "$NODE_PULL_DIR/key"
    return 0
}

# Ключ сервера панели. Если задан PANEL_HOSTKEY — берём его (надёжнее: подмену
# по дороге не принять). Иначе спрашиваем у самой панели и печатаем отпечаток,
# чтобы человек сверил его с панелью.
node_pull_known_hosts() {
    local kh="$NODE_PULL_DIR/known_hosts" host="[$PANEL_IP]:${PANEL_SSH_PORT:-$SSH_PORT}" line
    if [[ -n "${PANEL_HOSTKEY:-}" ]]; then
        line="$host $(awk '{print $1, $2}' <<< "$PANEL_HOSTKEY")"
    else
        line=$(ssh-keyscan -T 10 -p "${PANEL_SSH_PORT:-$SSH_PORT}" -t ed25519 "$PANEL_IP" 2>/dev/null | grep -v '^#' | head -1)
        [[ -n "$line" ]] || { echo "  [СБОЙ] панель $PANEL_IP:${PANEL_SSH_PORT:-$SSH_PORT} не ответила на ssh-keyscan"; return 1; }
        PANEL_HOSTKEY_FP=$(ssh-keygen -lf <(echo "$line") 2>/dev/null | awk '{print $2}')
        echo "  Ключ сервера панели получен у неё самой: $PANEL_HOSTKEY_FP"
        echo "  Сверьте на панели: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub"
    fi
    printf '%s\n' "$line" > "$kh"
    chmod 600 "$kh"
    return 0
}

# Готовая строка для authorized_keys пользователя node-pull на панели
node_pull_panel_line() {
    local pub
    pub=$(awk '{print $1, $2}' "$NODE_PULL_DIR/key.pub" 2>/dev/null)
    [[ -n "$pub" ]] || return 1
    printf 'restrict,from="%s",command="/bin/cat %s" %s node-pull %s\n' \
        "${SERVER_IP:-IP_НОДЫ}" "$NODE_PULL_BUNDLE" "$pub" "$SERVER_LABEL"
    return 0
}

# Пускает ли панель уже этот ключ. Без node-pull: тот при неудаче пишет в
# Telegram, а первая неудача до добавления строки — штатная.
node_pull_allowed() {
    ssh -p "${PANEL_SSH_PORT:-$SSH_PORT}" -i "$NODE_PULL_DIR/key" -o IdentitiesOnly=yes -o BatchMode=yes \
        -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$NODE_PULL_DIR/known_hosts" \
        -o ConnectTimeout=15 -o LogLevel=ERROR "$NODE_PULL_USER@$PANEL_IP" 2>/dev/null | head -c 2 | grep -q .
}

comp_node_pull() {
    ask_panel_ip || return 1
    ask_node_label || return 1
    [[ -n "${SERVER_IP:-}" ]] || get_server_ip || true
    echo ">>> node-pull: сертификат и сайт с панели $PANEL_IP..."
    node_pull_key || { echo "  [СБОЙ] не создать ключ ноды"; return 1; }
    node_pull_known_hosts || return 1
    node_pull_write_script
    node_pull_write_units
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1
    systemctl enable node-pull.timer >>"$SETUP_LOG" 2>&1 || true
    systemctl start node-pull.timer >>"$SETUP_LOG" 2>&1 || true

    NODE_PULL_PENDING=""
    if node_pull_allowed; then
        if "$NODE_PULL_BIN"; then
            echo "  Сертификат и сайт получены с панели."
            return 0
        fi
        echo "  [СБОЙ] панель пустила, но набор не встал (journalctl -t node-pull -n 5)"
        return 1
    fi
    NODE_PULL_PENDING=1
    echo "  Панель пока не знает ключ этой ноды — это ожидаемо на новой ноде."
    echo "  Строка для панели будет в отчёте; после её добавления: sudo node-pull"
    return 0
}

# ===== lib/80-notify.sh ================================================
# ##########################################################################
#  УВЕДОМЛЕНИЯ
#  remnawave-notify — один скрипт для панели и всех нод: вход по SSH,
#  загрузка сервера, падение/подъём ноды, плановые перезапуски
# ##########################################################################

# Скрипт кладётся байт в байт таким же, как на панели и остальных нодах:
# правка в одном месте — значит правка здесь и там. Тест сверяет его с копией.
notify_write_script() {
    cat <<'NOTIFY_SCRIPT' > "$NOTIFY_BIN"
#!/bin/bash
# Уведомления в Telegram — один скрипт для панели и нод.
# Ставится в /usr/local/sbin/remnawave-notify (владелец root: его вызывает PAM).
#
#   remnawave-notify "текст"           — отправить сообщение
#   remnawave-notify --ssh-login       — из PAM при входе по SSH
#   remnawave-notify --boot            — из cron при загрузке сервера
#   remnawave-notify --run-backup      — панель: запустить бэкап и сообщить, если он не удался
#   remnawave-notify --watch           — нода: следить за контейнером remnanode (служба systemd)
#   remnawave-notify --planned "что"   — нода: предупредить, что remnanode сейчас перезапустят
#                                        намеренно; --watch тогда не шлёт «нода упала»
#   remnawave-notify --reboot-check    — сообщить, что после обновлений нужна перезагрузка
#                                        (сразу, потом раз в 7 дней, пока не перезагрузят);
#                                        на ноде его зовёт --watch раз в 6 часов, на панели — --run-backup
#
# Настройки (TG_BOT_TOKEN, TG_CHAT_ID, TG_TOPIC_ID, TG_PROXY, SERVER_LABEL, SERVER_IP, NOTIFY_ENABLED):
#   на панели — /opt/remnawave/host/notify.env, на ноде — /etc/remnawave-notify.env.
# NOTIFY_ENABLED=0 выключает отправку (режим обкатки).
# Входы пользователей из группы ai-agents (ИИ-агенты) приходят как «Вход ИИ-агента» и без звука.

if [ -r /opt/remnawave/host/notify.env ]; then ENV_FILE=/opt/remnawave/host/notify.env
else ENV_FILE=/etc/remnawave-notify.env; fi
[ -r "$ENV_FILE" ] && . "$ENV_FILE"

PLANNED=/run/remnawave-notify.planned   # метка планового перезапуска
REBOOT_SENT=/var/lib/remnawave-notify.reboot   # когда последний раз напоминали о перезагрузке
DOWN=/run/remnawave-notify.down         # метка «нода лежит, уже сообщили»

# IP в заголовке. SERVER_IP из настроек берётся, только пока он висит на этом
# сервере или сервер за NAT (своих публичных адресов нет). Иначе — после смены
# адреса — в уведомлениях оставался старый IP: берём адрес, с которого сервер
# выходит в интернет.
is_public() {
    case "$1" in
        ''|10.*|127.*|169.254.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) return 1 ;;
        100.6[4-9].*|100.[7-9][0-9].*|100.1[01][0-9].*|100.12[0-7].*) return 1 ;;
    esac
    return 0
}
server_ip() {
    local own src
    own=$(ip -4 -o addr show scope global 2>/dev/null | awk '{sub(/\/.*/, "", $4); print $4}')
    if [ -n "${SERVER_IP:-}" ] && echo "$own" | grep -qxF "$SERVER_IP"; then
        echo "$SERVER_IP"; return 0
    fi
    src=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "src") { print $(i+1); exit }}')
    if is_public "$src"; then echo "$src"; else echo "${SERVER_IP:-}"; fi
    return 0
}

send() {
    [ "${NOTIFY_ENABLED:-1}" = 1 ] || return 0
    [ -n "${TG_BOT_TOKEN:-}" ] && [ -n "${TG_CHAT_ID:-}" ] || return 0
    local args=(-s --max-time 15 --retry 2 -X POST)
    [ -n "${TG_PROXY:-}" ] && args+=(-x "$TG_PROXY")
    local sip; sip=$(server_ip)
    args+=(-d "chat_id=$TG_CHAT_ID" -d "parse_mode=HTML"
           --data-urlencode "text=🖥 <b>${SERVER_LABEL:-$(hostname)}</b>${sip:+  <code>$sip</code>}
$1")
    [ -n "${TG_TOPIC_ID:-}" ] && args+=(-d "message_thread_id=$TG_TOPIC_ID")
    [ "${SILENT:-0}" = 1 ] && args+=(-d "disable_notification=true")
    curl "${args[@]}" "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage" >/dev/null 2>&1
}

now() { date '+%Y-%m-%d %H:%M:%S %Z'; }
hm()  { date '+%H:%M:%S'; }

# Плановая метка действует 10 минут: если перезапуск затянулся дольше, это уже авария
planned_reason() {
    [ -f "$PLANNED" ] && [ -n "$(find "$PLANNED" -mmin -10 2>/dev/null)" ] && cat "$PLANNED"
}

case "${1:-}" in
    --ssh-login)
        [ "${PAM_TYPE:-}" = open_session ] || exit 0
        # node-pull — ноды забирают сертификат и сайт, это не вход человека
        [ "${PAM_USER:-}" = node-pull ] && exit 0
        title="🔐 <b>Вход по SSH</b>"
        if id -nG "${PAM_USER:-}" 2>/dev/null | tr ' ' '\n' | grep -qx ai-agents; then
            title="🤖 <b>Вход ИИ-агента</b>"; SILENT=1
        fi
        send "$title
Пользователь: <code>${PAM_USER:-?}</code>
Откуда IP: <code>${PAM_RHOST:-?}</code>
Время: $(now)" &
        exit 0 ;;
    --boot)
        sleep 8
        send "♻️ Сервер загрузился ($(now))" ;;
    --run-backup)
        # Сам бэкап делает rw-backup-restore; здесь только проверяем, что он удался
        LOG=/var/log/rw_backup_cron.log
        out=$(/opt/rw-backup-restore/backup-restore.sh backup 2>&1)
        rc=$?
        printf '%s\n%s\n' "=== $(now)" "$out" >> "$LOG"
        if [ $rc -ne 0 ] || printf '%s' "$out" | grep -q -e '\[ERROR\]' -e '❌'; then
            send "❌ <b>Бэкап не удался</b> ($(now))
Подробности: <code>$LOG</code>"
        fi
        fresh=$(find /opt/rw-backup-restore/backup -maxdepth 1 -name '*.tar.gz' -mmin -120 2>/dev/null | head -n 1)
        [ -n "$fresh" ] || send "⚠️ <b>Нет свежего бэкапа</b>: нового архива нет больше 2 часов"
        "$0" --reboot-check ;;
    --reboot-check)
        # Ядро и библиотеки обновляются сами, но в силу вступают только после перезагрузки
        [ -f /var/run/reboot-required ] || { rm -f "$REBOOT_SENT"; exit 0; }
        [ -n "$(find "$REBOOT_SENT" -mtime -7 2>/dev/null)" ] && exit 0
        pk=$(sort -u /var/run/reboot-required.pkgs 2>/dev/null | head -5 | tr '\n' ' ' | sed 's/ $//')
        send "♻️ <b>Нужна перезагрузка</b> после обновлений${pk:+: <code>$pk</code>}
Перезагрузите, когда удобно: <code>sudo reboot</code>" && touch "$REBOOT_SENT" ;;
    --planned)
        printf '%s' "${2:-плановые работы}" > "$PLANNED" ;;
    --watch)
        # Раз в 6 часов — не нужна ли перезагрузка (фоновый цикл живёт вместе со службой)
        ( while :; do "$0" --reboot-check; sleep 21600; done ) &
        # docker events отдаёт события контейнера remnanode; при падении — тревога,
        # при плановом перезапуске — одно спокойное сообщение после подъёма
        docker events --filter container=remnanode --filter event=start --filter event=die \
            --format '{{.Action}}' 2>/dev/null |
        while read -r ev; do
            case "$ev" in
                die)
                    [ -n "$(planned_reason)" ] && continue
                    [ -f "$DOWN" ] || { send "⚠️ <b>Нода упала</b>: remnanode остановился ($(hm))"; touch "$DOWN"; } ;;
                start)
                    reason=$(planned_reason)
                    if [ -n "$reason" ]; then
                        send "🔄 Плановый перезапуск ноды: ${reason}. Нода снова работает ($(hm))"
                        rm -f "$PLANNED" "$DOWN"
                    elif [ -f "$DOWN" ]; then
                        send "✅ <b>Нода поднялась</b>: remnanode запущен ($(hm))"; rm -f "$DOWN"
                    fi ;;
            esac
        done
        exit 1 ;;   # docker events завершился (перезапуск docker) — systemd запустит заново
    "")
        echo "Использование: $0 \"текст\" | --ssh-login | --boot | --run-backup | --watch | --planned \"что\" | --reboot-check" >&2
        exit 1 ;;
    *)
        send "$1" ;;
esac
exit 0
NOTIFY_SCRIPT
    chown root:root "$NOTIFY_BIN"
    chmod 755 "$NOTIFY_BIN"
    return 0
}

notify_write_env() {
    # Значения — в двойных кавычках; кавычки и $ внутри экранируем, файл
    # читается через «.» от root
    local k v
    {
        echo "# Уведомления сервера в Telegram (fixerror-node)"
        for k in TG_BOT_TOKEN TG_CHAT_ID TG_TOPIC_ID TG_PROXY SERVER_LABEL SERVER_IP; do
            v="${!k:-}"
            v=${v//\\/\\\\}; v=${v//\"/\\\"}; v=${v//\$/\\\$}; v=${v//\`/\\\`}
            printf '%s="%s"\n' "$k" "$v"
        done
        echo "NOTIFY_ENABLED=1"
    } > "$NOTIFY_ENV"
    chmod 600 "$NOTIFY_ENV"
    return 0
}

notify_write_units() {
    cat <<'UNIT' > "$NOTIFY_WATCH_UNIT"
[Unit]
Description=Уведомления: следит за контейнером remnanode
After=docker.service network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/sbin/remnawave-notify --watch
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
    cat <<'CRON' > "$NOTIFY_CRON"
# Уведомление о загрузке сервера (fixerror-node)
@reboot root /usr/local/sbin/remnawave-notify --boot
CRON
    chmod 644 "$NOTIFY_CRON"
    # Группа ИИ-агентов: их входы приходят отдельной пометкой и без звука
    groupadd -f ai-agents
    # Вход по SSH: строку переписываем, а не дописываем, — чтобы не двоилась
    sed -i '\|remnawave-notify --ssh-login|d' /etc/pam.d/sshd
    echo "session optional pam_exec.so seteuid /usr/local/sbin/remnawave-notify --ssh-login" >> /etc/pam.d/sshd
    return 0
}

comp_telegram() {
    ask_telegram          # все вопросы заданы здесь же, если ещё не заданы раньше
    ask_node_label || return 1
    if [[ -z "${TG_BOT_TOKEN:-}" || -z "${TG_CHAT_ID:-}" ]]; then
        echo "  [СБОЙ] не заданы TG_BOT_TOKEN и TG_CHAT_ID"
        return 1
    fi
    echo ">>> Настройка Telegram-уведомлений (remnawave-notify)..."
    [[ -n "${SERVER_IP:-}" ]] || get_server_ip || true   # IP в заголовке уведомлений
    notify_write_script
    notify_write_env
    notify_write_units
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1
    systemctl enable remnawave-notify-watch.service >>"$SETUP_LOG" 2>&1 || true
    systemctl restart remnawave-notify-watch.service >>"$SETUP_LOG" 2>&1 || true

    # Проверяем ответ Telegram, а не просто факт запуска curl: неверный токен,
    # не добавленный в группу бот и недоступный api.telegram.org выглядели как успех.
    local tg_args=(-s --max-time 20)
    [[ -n "$TG_PROXY" ]] && tg_args+=(-x "$TG_PROXY")
    local resp
    resp=$(curl "${tg_args[@]}" -X POST \
        "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage" \
        -d "chat_id=${TG_CHAT_ID}" -d "parse_mode=HTML" \
        ${TG_TOPIC_ID:+-d "message_thread_id=${TG_TOPIC_ID}"} \
        --data-urlencode "text=🖥 <b>${SERVER_LABEL}</b>${SERVER_IP:+  <code>$SERVER_IP</code>}
✅ Уведомления настроены (SSH-входы, загрузка, падение/подъём ноды)" 2>/dev/null || true)
    if grep -q '"ok":true' <<< "$resp"; then
        echo "  Тестовое сообщение доставлено в Telegram."
        return 0
    fi
    echo "  [СБОЙ] Telegram не принял сообщение. Ответ API:"
    echo "    $(head -c 300 <<< "${resp:-пустой ответ}")"
    echo "    Проверьте BOT_TOKEN, CHAT_ID, прокси и что бот добавлен в группу."
    return 1
}

# ===== lib/85-extras.sh ================================================
# ##########################################################################
#  ДОПОЛНЕНИЯ
#  Необязательные компоненты и диагностика
# ##########################################################################

comp_warp() {
    echo ">>> Установка/переустановка Cloudflare WARP..."
    {
        curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg | gpg --yes --dearmor --output /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
        echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ $(lsb_release -cs) main" > /etc/apt/sources.list.d/cloudflare-client.list

        apt-get "${APT_WAIT[@]}" update
        # Пакет тянет графику для значка в трее (WebKit, GTK — это его жёсткие
        # зависимости), рекомендуемые сверху добавляют ещё gstreamer и прочее:
        # их не ставим. На свежем сервере эта длинная загрузка ловила 404 на
        # пакете, обновлённом в зеркале по ходу, — тогда один повтор после update.
        apt-get "${APT_WAIT[@]}" install -y --no-install-recommends cloudflare-warp \
            || { apt-get "${APT_WAIT[@]}" update \
                 && apt-get "${APT_WAIT[@]}" install -y --no-install-recommends cloudflare-warp; }

        warp-cli --accept-tos registration new || echo "y" | warp-cli registration new
        # На случай, если служба после регистрации подключилась сама
        warp-cli --accept-tos disconnect || true

        warp-cli --accept-tos mode proxy || warp-cli mode proxy
        warp-cli --accept-tos proxy port "$WARP_PORT" || warp-cli proxy port "$WARP_PORT"
    } >>"$SETUP_LOG" 2>&1 || { echo "  Ошибка установки WARP (см. $SETUP_LOG)"; return 1; }
    # Код блока — код последней команды; без warp-cli дальше идти бессмысленно,
    # а раньше сбой apt тонул в десятке «warp-cli: command not found»
    if ! command -v warp-cli >/dev/null 2>&1; then
        echo "  Ошибка установки WARP: пакет cloudflare-warp не встал (см. $SETUP_LOG)"
        return 1
    fi

    # connect разрешаем только в режиме прокси. В обычном режиме WARP заворачивает
    # в туннель весь трафик сервера, включая ответы SSH, — и сервер пропадает
    # из сети насовсем. Раньше команды шли подряд, и неудачное переключение
    # режима молча заканчивалось именно этим.
    if ! warp-cli --accept-tos settings 2>>"$SETUP_LOG" | grep -qiE 'mode:.*proxy'; then
        echo "  [СБОЙ] WARP не переключился в режим прокси — не подключаю, иначе пропадёт доступ к серверу"
        warp-cli --accept-tos settings 2>&1 | grep -i 'mode' >>"$SETUP_LOG" || true
        return 1
    fi
    warp-cli --accept-tos connect >>"$SETUP_LOG" 2>&1 \
        || { echo "  Ошибка подключения WARP (см. $SETUP_LOG)"; return 1; }
    return 0
}

comp_speedtest() {
    echo ">>> Установка Speedtest CLI..."
    {
        curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash
        if grep -q "noble" /etc/apt/sources.list.d/ookla_speedtest-cli.list 2>/dev/null; then
            sed -i 's/noble/jammy/g' /etc/apt/sources.list.d/ookla_speedtest-cli.list; apt-get "${APT_WAIT[@]}" update
        fi
        apt-get "${APT_WAIT[@]}" install -y speedtest
    } >>"$SETUP_LOG" 2>&1 || { echo "  Speedtest не установился (см. $SETUP_LOG)"; return 1; }
}

# Только по HTTPS: «wget bench.sh» без схемы ходит по голому HTTP, и подменённый
# по дороге ответ выполнился бы от root
run_bench() { echo ">>> bench.sh..."; wget -qO- https://bench.sh | bash || true; }

run_geo()   { echo ">>> ipregion.sh..."; bash <(wget -qO- https://raw.githubusercontent.com/Davoyan/ipregion/main/ipregion.sh) || true; }

run_censor() { echo ">>> Проверка блокировок/DPI/DNS (censorcheck)..."; bash <(wget -qO- https://raw.githubusercontent.com/vernette/censorcheck/master/censorcheck.sh) || true; }

# ===== lib/86-egress.sh ================================================
# ##########################################################################
#  ВЫХОДЫ ДЛЯ XRAY
#  warp-native (WARP интерфейсом warp через WireGuard) и Psiphon (SOCKS5)
# ##########################################################################

# Оба ставятся их собственными установщиками с GitHub — скрипт их не
# переписывает, а только запускает с нужными ответами и проверяет результат.
# Так обновления авторов приходят сами, а у нас нет второй копии чужого кода.

# Страна сервера — двумя буквами. Спрашиваем у Cloudflare: он отдаёт страну
# того, кто обратился (loc=), без сторонних сервисов геолокации.
node_country() {
    local c
    c=$(curl -fsS --max-time 10 https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null \
        | awk -F= '$1=="loc"{print $2}' | tr -d '\r\n')
    [[ "$c" =~ ^[A-Z]{2}$ ]] && echo "$c"
    return 0
}

warp_native_active() {
    ip link show warp >/dev/null 2>&1 && systemctl is-active --quiet wg-quick@warp && return 0
    return 1
}

# Через интерфейс warp трафик должен выходить из Cloudflare (warp=on)
warp_native_works() {
    curl -fsS --max-time 15 --interface warp https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null \
        | grep -q '^warp=on' && return 0
    return 1
}

comp_warp_native() {
    echo ">>> warp-native (WARP интерфейсом warp)..."
    local cc; cc=$(node_country)
    if [[ "$cc" == "RU" ]]; then
        echo "  Сервер в России — warp-native здесь не работает, пропускаю."
        echo "  Для RU-нод остаётся WARP на порту $WARP_PORT."
        return 0
    fi
    if warp_native_active && [[ -z "${RH_FORCE:-}" ]]; then
        echo "  Уже установлен и работает — не трогаю."
    else
        local f; f=$(mktemp)
        if ! curl -fsSL --max-time 60 "$WARP_NATIVE_URL" -o "$f" || ! bash -n "$f"; then
            rm -f "$f"; echo "  [СБОЙ] не удалось скачать установщик warp-native"; return 1
        fi
        # Ответы установщику: язык — русский, лицензии WARP+ нет, watchdog — 5 мин
        ui_step_status "warp-native: ставлю (wgcf, WireGuard, watchdog)"
        printf '2\n\n1\n' | bash "$f" >>"$SETUP_LOG" 2>&1 || true
        rm -f "$f"
    fi
    if ! warp_native_active; then
        echo "  [СБОЙ] интерфейс warp не поднялся (см. $SETUP_LOG)"
        return 1
    fi
    if warp_native_works; then
        echo "  Готово: интерфейс warp работает, выход через Cloudflare (warp=on)."
        echo "  В Xray: outbound freedom с sockopt.interface=\"warp\", mark 51888."
        return 0
    fi
    echo "  [СБОЙ] интерфейс warp поднят, но трафик через него не выходит в Cloudflare"
    return 1
}

psiphon_active() {
    systemctl is-active --quiet vps-psiphon 2>/dev/null && return 0
    return 1
}

# Адрес, на котором vps-psiphon опубликовал SOCKS: шлюз docker0 или 127.0.0.1
psiphon_socks_addr() {
    local a
    a=$(ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -E ":${PSIPHON_PORT}\$" | head -1)
    a="${a%:*}"
    [[ -z "$a" || "$a" == "0.0.0.0" || "$a" == "*" ]] && a="127.0.0.1"
    echo "$a"
    return 0
}

# Страны, где у Psiphon есть выходы (список из справки vps-psiphon)
PSIPHON_COUNTRIES="AT AU BE BR CA CH CZ DE DK ES FR GB ID IE IN IT JP NL NO PL RS SE SG US"
# Страны, где выходы есть, но их мало и Google закрывает на них Gemini
# (Швейцария, ноябрь 2026: два выхода из трёх, а US-выходы, которые Psiphon
# выдаёт швейцарским серверам, тоже под капчей) — для таких пул стран:
# при капче сторож переходит к следующей стране, а не крутится на тех же адресах
PSIPHON_FEW_EXITS="CH"
PSIPHON_FEW_EXITS_POOL="SE,NL,DE,US"

comp_psiphon() {
    echo ">>> Psiphon (SOCKS5 на порту $PSIPHON_PORT)..."
    if ! command -v docker >/dev/null 2>&1; then
        echo "  [СБОЙ] Psiphon работает в контейнере, а docker не установлен"
        return 1
    fi
    local region
    region=$(echo "${PSIPHON_REGION:-}" | tr -d '[:space:]' | tr 'a-z' 'A-Z')
    # Одна страна или пул через запятую: DE или DE,NL,FR
    if [[ -n "$region" && ! "$region" =~ ^[A-Z]{2}(,[A-Z]{2})*$ ]]; then
        echo "  [ВНИМАНИЕ] PSIPHON_REGION='$region' — не код страны (нужно, например, DE или DE,NL), беру страну сервера."
        region=""
    fi
    if [[ -z "$region" ]]; then
        region=$(node_country)
        # vps-psiphon сам не выходит через RU (и ещё ряд стран): для таких
        # серверов страну не задаём — Psiphon выберет выход сам
        if [[ " RU BY IR SY CU KP CN VE " == *" $region "* ]]; then
            echo "  Сервер в $region — выход в этой стране Psiphon запрещён, регион выберет сам."
            region=""
        elif [[ -n "$region" && " $PSIPHON_COUNTRIES " != *" $region "* ]]; then
            # Страну vps-psiphon не проверяет: выхода в ней у Psiphon нет —
            # туннель так и не поднимется. Берём US, как на нодах в Финляндии.
            echo "  Выходов Psiphon в $region нет — беру US."
            region="US"
        elif [[ " $PSIPHON_FEW_EXITS " == *" $region "* ]]; then
            echo "  Выходов Psiphon в $region мало, и Gemini на них закрыт — беру пул $PSIPHON_FEW_EXITS_POOL."
            region="$PSIPHON_FEW_EXITS_POOL"
        fi
    fi
    if psiphon_active && [[ -z "${RH_FORCE:-}" ]]; then
        echo "  Уже установлен и работает — не переустанавливаю."
    else
        # --impersonate-gemini: проверка Gemini ходит как браузер, и сторож сам уходит
        # с выхода, где Google ставит капчу (без него такой выход держится часами).
        # До vps-psiphon 1.5 флаг назывался --impersonate; теперь старое имя —
        # отказ с выходом 1, и раньше «|| true» это скрывал: Psiphon не ставился.
        local f rc=0 args=(--no-http --bulk-test-mb 0 --impersonate-gemini)
        [[ -n "$region" ]] && args+=(--region "$region")
        f=$(mktemp)
        if ! curl -fsSL --max-time 60 "$PSIPHON_URL" -o "$f" || ! bash -n "$f"; then
            rm -f "$f"; echo "  [СБОЙ] не удалось скачать установщик vps-psiphon"; return 1
        fi
        echo "  Флаги: ${args[*]}"
        ui_step_status "Psiphon: ставлю и жду первый туннель"
        bash "$f" "${args[@]}" </dev/null >>"$SETUP_LOG" 2>&1 || rc=$?
        rm -f "$f"
        if [[ "$rc" -ne 0 ]]; then
            echo "  [ВНИМАНИЕ] установщик vps-psiphon вышел с кодом $rc (см. $SETUP_LOG)"
        fi
    fi
    # Порог скорости в вотчдоге отключаем: на части нод он ложно браковал выходы
    if [[ -f /etc/default/vps-psiphon ]]; then
        if grep -q '^MIN_THROUGHPUT_KBPS=' /etc/default/vps-psiphon; then
            sed -i 's/^MIN_THROUGHPUT_KBPS=.*/MIN_THROUGHPUT_KBPS=0/' /etc/default/vps-psiphon
        else
            echo 'MIN_THROUGHPUT_KBPS=0' >> /etc/default/vps-psiphon
        fi
    fi
    if ! psiphon_active; then
        echo "  [СБОЙ] служба vps-psiphon не запущена (см. $SETUP_LOG)"
        return 1
    fi
    local addr i
    addr=$(psiphon_socks_addr)
    for i in $(seq 1 12); do
        ui_step_status "Psiphon: проверяю SOCKS $addr:$PSIPHON_PORT ($i/12)"
        if curl -fsS --max-time 15 --socks5-hostname "$addr:$PSIPHON_PORT" \
                https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null | grep -q '^loc='; then
            echo "  Готово: SOCKS5 $addr:$PSIPHON_PORT отвечает, регион ${region:-auto}."
            return 0
        fi
        sleep 5
    done
    echo "  [СБОЙ] служба работает, но через SOCKS $addr:$PSIPHON_PORT ничего не открывается"
    echo "         состояние: vps-psiphon; журнал: vps-psiphon logs"
    return 1
}

# Из меню — переустановка по требованию, даже если уже работает
comp_warp_native_menu() { local RH_FORCE=1; comp_warp_native; }
comp_psiphon_menu()     { local RH_FORCE=1; comp_psiphon; }

# Готовые outbound'ы Xray для тех выходов, что реально работают на этой ноде —
# чтобы вставить в профиль ноды в панели, не вспоминая адреса и порты.
# Теги — предложение, переименуйте под свои правила маршрутизации.
egress_outbounds_json() {
    local items=() addr
    if ip link show warp >/dev/null 2>&1; then
        items+=('{ "tag": "warp-native", "protocol": "freedom",
    "settings": { "domainStrategy": "ForceIPv4" },
    "streamSettings": { "sockopt": { "interface": "warp", "mark": 51888, "tcpFastOpen": true } } }')
    fi
    if ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -qx "127.0.0.1:$WARP_PORT"; then
        items+=('{ "tag": "warp-socks", "protocol": "socks",
    "settings": { "servers": [ { "address": "127.0.0.1", "port": '"$WARP_PORT"' } ] } }')
    fi
    if systemctl is-active --quiet vps-psiphon 2>/dev/null; then
        addr=$(psiphon_socks_addr)
        items+=('{ "tag": "psiphon", "protocol": "socks",
    "settings": { "servers": [ { "address": "'"$addr"'", "port": '"$PSIPHON_PORT"' } ] } }')
    fi
    [[ ${#items[@]} -eq 0 ]] && return 0
    local i
    echo "["
    for i in "${!items[@]}"; do
        printf '  %s' "${items[$i]}"
        [[ $i -lt $(( ${#items[@]} - 1 )) ]] && echo "," || echo
    done
    echo "]"
    return 0
}

# ===== lib/87-egressmon.sh =============================================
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

# ===== lib/88-warpwatch.sh =============================================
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

# ===== lib/89-finwait.sh ===============================================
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

# ===== lib/90-install.sh ===============================================
# ##########################################################################
#  ПОЛНАЯ УСТАНОВКА
#  Порядок шагов при установке с нуля
# ##########################################################################

# ##########################################################################
#  ПОЛНАЯ УСТАНОВКА
# ##########################################################################
full_install() {
    ui_title "Установка ноды FixError" "вопросы сейчас, потом работа без участия"
    # Проверки до вопросов: незачем тратить время человека, если сервер не готов
    if ! rh_preflight; then
        return 1
    fi
    RH_T0=$SECONDS
    if [[ -n "$STATE_LOADED" && -z "$NONINTERACTIVE" ]]; then
        ui_section "Найдены ответы прошлой установки"
        ui_kv "нода" "${SERVER_LABEL:-—} (${NODE_ROLE:-reality})"
        ui_kv "панель" "${PANEL_IP:-—}"
        ui_kv "учётка и порт" "${ADMIN_USER}, ${SSH_PORT}"
        read -ep "Обновить с этими данными (без повторного ввода)? [Y/n]: " USE_SAVED || USE_SAVED=""
        if [[ "$USE_SAVED" =~ ^[Nn]$ ]]; then
            PANEL_IP=""; PANEL_HOSTKEY=""; REMNA_SECRET=""; SERVER_LABEL=""
            NODE_ROLE=""; CDN_DOMAIN=""; ROLE_ASKED=""
            SSH_PUBLIC_KEY=""; SSH_EXTRA_KEYS=""; INSTALL_WARP=""; INSTALL_SPEEDTEST=""
            AGENT_SSH_KEYS=""; GEODATA=""; RKN_BLOCK=""; RKN_ALLOW=""; INSTALL_WARP_NATIVE=""; INSTALL_PSIPHON=""; PSIPHON_REGION=""
            INSTALL_XRAY_CLIENT=""; XRAY_SUB_URL=""
            REMNANODE_VERSION=""
            SETUP_TG=""; TG_BOT_TOKEN=""; TG_CHAT_ID=""; TG_TOPIC_ID=""; TG_PROXY=""
        else
            ROLE_ASKED=1
        fi
    fi
    # --- сбор всех ответов заранее ---
    ui_section "Нода и панель"
    # Без || return 1 сбой ask_* потерялся бы: full_install вызывается из if,
    # а там set -e не действует.
    ask_panel_ip || return 1; ask_monitor_ip || return 1; ask_secret || return 1
    ask_node_label || return 1; ask_role || return 1
    ask_node_version
    validate_mtu

    ui_section "Доступ по SSH"
    ask_ssh_params
    ui_info "учётка «$ADMIN_USER», порт $SSH_PORT; вход под root и по паролю будут закрыты"

    if [[ -z "$NONINTERACTIVE" ]]; then
        ask_ssh_key
        ask_extra_keys
        ask_agent_key

        ui_section "Выходы для Xray и дополнения"
        [[ -z "$INSTALL_WARP" ]]      && read -ep "Cloudflare WARP (SOCKS5 на $WARP_PORT)? [Y/n]: " INSTALL_WARP
        [[ -z "$INSTALL_WARP" ]] && INSTALL_WARP="y"
        [[ -z "$INSTALL_WARP_NATIVE" ]] && read -ep "warp-native (WARP интерфейсом warp; на нодах в РФ пропускается)? [Y/n]: " INSTALL_WARP_NATIVE
        [[ -z "$INSTALL_WARP_NATIVE" ]] && INSTALL_WARP_NATIVE="y"
        [[ -z "$INSTALL_PSIPHON" ]]   && read -ep "Psiphon (SOCKS5 на $PSIPHON_PORT)? [Y/n]: " INSTALL_PSIPHON
        [[ -z "$INSTALL_PSIPHON" ]] && INSTALL_PSIPHON="y"
        if [[ "$INSTALL_PSIPHON" =~ ^[Yy]$ && -z "$PSIPHON_REGION" ]]; then
            read -ep "Страна выхода Psiphon, две буквы (Enter — страна сервера): " PSIPHON_REGION
            PSIPHON_REGION=$(echo "$PSIPHON_REGION" | tr -d '[:space:]' | tr 'a-z' 'A-Z')
        fi
        [[ -z "$INSTALL_XRAY_CLIENT" ]] && read -ep "Свой xray-клиент для Telegram (нужен нодам в РФ, конфиг из подписки)? [y/N]: " INSTALL_XRAY_CLIENT
        [[ -z "$INSTALL_XRAY_CLIENT" ]] && INSTALL_XRAY_CLIENT="n"
        [[ -z "$INSTALL_SPEEDTEST" ]] && read -ep "Speedtest CLI? [Y/n]: " INSTALL_SPEEDTEST
        [[ -z "$INSTALL_SPEEDTEST" ]] && INSTALL_SPEEDTEST="y"
        [[ -z "$GEODATA" ]]           && read -ep "Geo-базы Loyalsoldier с обновлением раз в 3 дня? [Y/n]: " GEODATA
        [[ -z "$GEODATA" ]] && GEODATA="y"
        [[ -z "${RKN_BLOCK:-}" ]]     && read -ep "Не пускать проберов РКН и сканеры (ipset, обновление раз в сутки)? [Y/n]: " RKN_BLOCK
        [[ -z "${RKN_BLOCK:-}" ]] && RKN_BLOCK="y"
        ask_cdn_allow
        if xrayc_wanted; then
            ui_section "Свой xray-клиент для Telegram"
            ask_xray_sub || return 1
            [[ -z "${TG_PROXY:-}" ]] && TG_PROXY="$XRAYC_PROXY"
        fi

        ui_section "Telegram-уведомления (обязательно)"
        ask_telegram
    fi
    # Без файла ответов ask_* выше уже спросили; с ним — те же значения по умолчанию
    if [[ -n "$NONINTERACTIVE" ]]; then
        ask_cdn_allow
        # Файл ответов без Telegram: при терминале спросить, а не ставить без уведомлений
        if can_ask && [[ -z "${TG_BOT_TOKEN:-}" || -z "${TG_CHAT_ID:-}" ]]; then
            ui_section "Telegram-уведомления (в файле ответов их нет)"
            local _ni="$NONINTERACTIVE"; NONINTERACTIVE=""
            ask_telegram
            NONINTERACTIVE="$_ni"
        fi
    fi
    # С xray-клиентом Telegram по умолчанию идёт через него, а geo-базы нужны
    # его конфигу (он берёт базы ноды)
    if xrayc_wanted; then
        [[ -z "${TG_PROXY:-}" ]] && TG_PROXY="$XRAYC_PROXY"
        GEODATA="y"
    fi
    # Уведомления не пропускаются: шаг всегда в списке, и без токена он честно
    # падает в сводке, а не тихо значится «пропущен»
    SETUP_TG="y"

    save_state   # запомнить ответы для будущих обновлений
    get_server_ip || true
    ui_title "Ставлю ноду $SERVER_LABEL" "вопросов больше не будет · подробный лог: $SETUP_LOG"
    sleep 1

    # --- выполнение (каждый шаг пишет результат в сводку) ---
    RH_FULL_INSTALL=1
    do_step "Swap" comp_swap
    # Пакеты — фундамент. Без них не встанут ни нода, ни сертификат, ни fail2ban,
    # ни docker, и человек получает шесть сбоев по одной причине плюс отчёт,
    # в котором половина строк врёт. Останавливаемся здесь: SSH ещё не тронут,
    # сервер в том же состоянии, что и до запуска.
    if ! do_step_required "Пакеты и обновление системы" comp_packages; then
        # Скрипт сам смотрит, в apt ли дело, а не отправляет человека набирать
        # команды. Прежняя подсказка «pgrep -a '...'» к тому же искала apt по
        # имени процесса и показывала бы постоянный демон ожидания выключения
        # как держателя блокировки — ждать пришлось бы вечно.
        local who; who=$(apt_busy_who)
        ui_title "Установка остановлена" "пакеты не установились — без них не будет ни ноды, ни сертификата"
        if [[ -n "$who" ]]; then
            ui_warn "apt до сих пор занят другим процессом:"
            printf '%s\n' "$who" | sed 's/^/        /'
            ui_info "обычно это автообновление после первой загрузки; дождитесь его"
            ui_info "или притормозите на время установки:"
            ui_info "  systemctl stop unattended-upgrades apt-daily.timer apt-daily-upgrade.timer"
        else
            ui_ok "apt сейчас свободен — значит, дело не в блокировке"
            ui_info "причина — в строках под упавшим шагом выше; целиком в логе:"
            ui_info "  grep -A40 '=== ШАГ: Пакеты' $SETUP_LOG"
        fi
        echo
        ui_info "ничего не сломано: SSH не менялся, сервер в том же состоянии,"
        ui_info "что и до запуска. Разберитесь с причиной и запустите установку заново."
        ui_rule
        return 1
    fi
    do_step "Время UTC + синхронизация" comp_time
    do_step "Пользователь $ADMIN_USER" comp_user
    [[ -n "${AGENT_SSH_KEYS:-}" ]] && do_step "Учётка ИИ-агента" comp_agent || skip_step "Учётка ИИ-агента (ключ не задан)"
    do_step "Ключи сервера" comp_hostkeys
    do_step "Харденинг SSH" comp_ssh
    do_step "fail2ban" comp_fail2ban
    do_step "Автообновления безопасности" comp_autoupdates
    do_step "UFW-фаервол + блокировка торрентов" comp_ufw
    rkn_block_enabled && do_step "Защита от проберов РКН" comp_rkn_block || skip_step "Защита от проберов РКН"
    do_step "Sysctl-тюнинг" comp_sysctl
    do_step "MTU" comp_mtu
    do_step "Ожидание сети при загрузке" comp_boot_wait
    do_step "Docker" comp_docker
    do_step "Защита диска (лог-ротация)" comp_disk
    [[ "$INSTALL_SPEEDTEST" =~ ^[Yy]$ ]] && do_step "Speedtest CLI" comp_speedtest || skip_step "Speedtest CLI"
    [[ "$INSTALL_WARP" =~ ^[Yy]$ ]] && do_step "Cloudflare WARP" comp_warp || skip_step "Cloudflare WARP"
    [[ "${INSTALL_WARP_NATIVE:-n}" =~ ^[Yy]$ ]] && do_step "warp-native" comp_warp_native || skip_step "warp-native"
    [[ "${INSTALL_PSIPHON:-n}" =~ ^[Yy]$ ]] && do_step "Psiphon" comp_psiphon || skip_step "Psiphon"
    # Базы — до ноды: тогда compose сразу пишется с томами. И до xray-клиента:
    # его конфиг ссылается на те же geo-базы
    [[ "${GEODATA:-y}" =~ ^[Yy]$ ]] && do_step "Geo-базы (Loyalsoldier)" comp_geodata || skip_step "Geo-базы (Loyalsoldier)"
    # xray-клиент — до Telegram: на нодах в РФ уведомления идут только через него
    xrayc_wanted && do_step "xray-клиент для Telegram" comp_xray_client || skip_step "xray-клиент для Telegram"
    # Telegram — до ноды: тогда сторож и плановые перезапуски работают с самого начала
    do_step "Telegram-уведомления" comp_telegram
    xray_fork_wanted && do_step "Ядро Xray (форк)" comp_xray_fork || skip_step "Ядро Xray (форк)"
    do_step "Нода Remnanode" comp_node
    do_step "Сайт ноды в nginx" comp_web_site
    do_step "node-pull (сертификат и сайт с панели)" comp_node_pull
    # После WARP и Psiphon: проверяет выходы, которые реально поставились
    do_step "Проверка выходов для мониторинга" comp_egressmon
    [[ "$INSTALL_WARP" =~ ^[Yy]$ ]] && do_step "Сторож WARP" comp_warpwatch || skip_step "Сторож WARP"
    do_step "Чистка мёртвых FIN-WAIT-2" comp_finwait

    local fails; fails=$(ui_fail_count "${SUMMARY[@]}")
    if [[ "$fails" -eq 0 ]]; then
        notify_telegram "🚀 Нода установлена ($(date '+%H:%M:%S %Z'))"
    else
        notify_telegram "⚠️ Нода установлена с ошибками: $fails ($(date '+%H:%M:%S %Z')). Отчёт: $REPORT_FILE"
    fi

    print_summary

    if [[ -z "$NONINTERACTIVE" ]]; then
        echo
        ui_info "отчёт сохранён в $REPORT_FILE, там же строка для панели"
        [[ "$ADMIN_PASS_SOURCE" == "generated" ]] && \
            ui_warn "пароль учётки показан выше один раз: ни в отчёт, ни в журнал он не записан"
        if [[ -n "${NODE_PULL_PENDING:-}" ]]; then
            ui_warn "не забудьте добавить строку node-pull на панели (она выше, в отчёте)"
        fi
        read -ep "Доустановить/переустановить что-то в меню перед ребутом? [y/N]: " ADDC || ADDC=""
        [[ "$ADDC" =~ ^[Yy]$ ]] && components_menu
        read -ep "Перезагрузить сервер сейчас? [Y/n]: " RB || RB=""
        if [[ "$RB" =~ ^[Nn]$ ]]; then
            echo "Ок. Позже перезагрузи вручную (новое ядро и порт SSH): reboot"
            return
        fi
    elif [[ "${AUTO_REBOOT:-y}" =~ ^[Nn]$ ]]; then
        # Файл ответов с AUTO_REBOOT="n": перезагрузку делает человек сам
        # (установку мог запустить агент, которому перезагружать нельзя)
        ui_warn "перезагрузка отключена (AUTO_REBOOT=n): новое ядро и порт SSH заработают после reboot"
        return
    fi
    echo "Перезагрузка через 10 секунд (Ctrl+C — отменить)..."
    sleep 10
    reboot
}

# ===== lib/92-repair.sh ================================================
# ##########################################################################
#  ПОЧИНКА УЖЕ НАСТРОЕННОЙ НОДЫ
#  Один проход без вопросов: sudo bash setup.sh --repair
# ##########################################################################

# Зачем отдельный режим. При обходе парка нод находки повторяются: права на
# файлы с секретами, слетевший харденинг SSH, сломанные служебные скрипты,
# выключенные таймеры. Ходить по меню на каждой ноде и вводить домен с токеном руками —
# долго и есть риск опечататься на рабочем сервере.
#
# Режим ничего не переустанавливает: не трогает ufw, не пересоздаёт контейнер,
# не перезагружает сервер. Все ответы берутся с самой ноды.

# Хостеры после ремонта сервера кладут свои дроп-ины в /etc/ssh/sshd_config.d/.
# Имена вида 00-*.conf сортируются раньше нашего 01-hardening.conf, а sshd
# берёт ПЕРВОЕ встреченное значение — и root с паролями снова открыты, хотя
# файл харденинга на месте и порт правильный. Проверяем фактом (sshd -T) и
# трогаем конфиг ТОЛЬКО если он действительно разъехался.
repair_ssh_hardening() {
    local eff_root eff_pass eff_port

    # Впервые харденинг не накатываем: он отключает вход по паролю и требует
    # проверенный SSH-ключ, а это разговор с человеком. Только восстанавливаем.
    if [[ ! -f "$SSH_HARDEN_FILE" ]]; then
        echo "  Харденинг на этой ноде не применялся — пропускаю."
        echo "  Первичная настройка спросит ключ: меню, пункт 2 -> 8."
        return 0
    fi

    sshd_rundir
    eff_root=$(sshd -T 2>/dev/null | awk '/^permitrootlogin /{print $2}')
    eff_pass=$(sshd -T 2>/dev/null | awk '/^passwordauthentication /{print $2}')
    eff_port=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')
    if [[ -z "$eff_root$eff_pass" ]]; then
        echo "  [СБОЙ] sshd не отвечает на sshd -T — вслепую чинить SSH опасно."
        return 1
    fi

    if [[ "$eff_root" == "no" && "$eff_pass" == "no" ]] && sshd_listens_on "$SSH_PORT"; then
        echo "  Харденинг на месте: порт $SSH_PORT, root и вход по паролю закрыты. Не трогаю."
        return 0
    fi

    echo "  Харденинг разъехался: root=$eff_root, пароли=$eff_pass, порт в конфиге=${eff_port:-?}"
    echo "  Восстанавливаю на порт $SSH_PORT. Бэкапы конфигов останутся рядом,"
    echo "  при неудаче харденинг откатится, пока текущая сессия жива."
    comp_ssh
}

# nginx лежит, потому что IPv6 выключен, а стоковый сайт default слушает [::].
# Это следствие нашего же шага «Отключение IPv6», поэтому чиним — но только
# стоковый default и только после подтверждения плана.
repair_nginx_default() {
    nginx_default_remove || true
    if ! nginx -t >>"$SETUP_LOG" 2>&1; then
        echo "  [СБОЙ] nginx -t всё ещё не проходит:"
        nginx -t 2>&1 | tail -3 | sed 's/^/    /'
        local other; other=$(nginx_ipv6_listeners | tr '\n' ' ')
        if [[ -n "$other" ]]; then
            echo "  listen [::] остался в ваших сайтах: $other — их скрипт не правит"
        fi
        return 1
    fi
    dpkg --configure -a >>"$SETUP_LOG" 2>&1 || true
    systemctl restart nginx >>"$SETUP_LOG" 2>&1 || true
    if ! systemctl is-active --quiet nginx; then
        echo "  [СБОЙ] nginx так и не запустился (см. $SETUP_LOG)"
        return 1
    fi
    echo "  nginx снова работает."
    return 0
}

repair_node_pull() {
    node_pull_write_script
    node_pull_write_units
    systemctl daemon-reload >>"$SETUP_LOG" 2>&1
    systemctl enable --now node-pull.timer >>"$SETUP_LOG" 2>&1 || true
    if "$NODE_PULL_BIN"; then
        echo "  node-pull отработал."
        return 0
    fi
    echo "  [СБОЙ] node-pull не забрал набор: journalctl -t node-pull -n 5"
    echo "         есть ли строка ключа на панели? $(node_pull_panel_line 2>/dev/null | cut -c1-60)…"
    return 1
}

# Переход на обновление баз самим ядром: каталог целиком в compose (передеплой
# ноды), старый таймер выключается. Базы перекачиваются, если на GitHub новее.
repair_geodata() {
    RH_FULL_INSTALL="" comp_geodata
}

repair_perms() {
    local rc=0 f
    node_dir_perms || rc=1
    for f in "$SETUP_LOG" "$INSTALL_STATE" "$NOTIFY_ENV" "$REPORT_FILE" \
             "$NODE_PULL_DIR/key" "$NODE_PULL_DIR/known_hosts" "$NGINX_SSL/privkey.pem"; do
        [[ -f "$f" ]] && { chmod 600 "$f" || rc=1; }
    done
    [[ -d "$NODE_PULL_DIR" ]] && { chmod 700 "$NODE_PULL_DIR" || rc=1; }
    echo "  Права приведены к 600 (каталог ноды — владелец $ADMIN_USER)."
    return $rc
}

# Проверка, что служебные скрипты действительно годные: файл без первой строки
# исполняется через /bin/sh, где нет [[ ]], и молча не работает.
repair_verify() {
    local f bad=""
    for f in "$NOTIFY_BIN" "$NODE_PULL_BIN" "$RKN_BIN"; do
        [[ -f "$f" ]] || continue
        head -1 "$f" | grep -q '^#!' || bad+=" $(basename "$f")"
    done
    if [[ -n "$bad" ]]; then
        echo "  [СБОЙ] без первой строки (#!/bin/bash):$bad"
        return 1
    fi
    echo "  Служебные скрипты на месте и начинаются с #!/bin/bash."
    return 0
}

# ##########################################################################
#  ПЛАН
#  Сначала показываем, что именно будет сделано, и только потом делаем.
#  Пункт меню — это одна кнопка; человек имеет право знать, что за ней.
# ##########################################################################

# Каждый шаг — строка "функция|метка|что именно меняет"
repair_add()  { REPAIR_PLAN+=("$1|$2|$3"); }
repair_note() { REPAIR_SKIPS+=("$1"); }

repair_build_plan() {
    REPAIR_PLAN=()
    REPAIR_SKIPS=()

    repair_add repair_perms "Права на файлы с секретами" \
        "chmod 600 на install.conf, notify.env, ключ node-pull, ключ сертификата, лог, отчёт и compose; каталог ноды — владельцу-админу (755), каталог баз — 775"

    if [[ -f "$SSH_HARDEN_FILE" ]]; then
        repair_add repair_ssh_hardening "Харденинг SSH" \
            "только если sshd -T показывает открытый root или вход по паролю: перезальёт $(basename "$SSH_HARDEN_FILE") и перезапустит sshd"
    else
        repair_note "Харденинг SSH — на этой ноде не применялся, первичный делается пунктом 2 -> 8"
    fi

    if getent group docker >/dev/null 2>&1 && [[ -n "${ADMIN_USER:-}" ]] && id "$ADMIN_USER" &>/dev/null; then
        repair_add docker_group_member "Группа docker у $ADMIN_USER" \
            "usermod -aG docker, если его там ещё нет (нужно, чтобы docker ps работал без sudo)"
    else
        repair_note "Группа docker — Docker не установлен или учётка не определена"
    fi

    if [[ -f "$NOTIFY_ENV" ]]; then
        repair_add comp_telegram "Уведомления (remnawave-notify)" \
            "перезапишет remnawave-notify, его службу, @reboot и строку PAM; пришлёт тестовое сообщение"
    else
        repair_note "Уведомления — Telegram на этой ноде не настроен (пункт 2 -> 11)"
    fi

    if [[ -f "$NODE_PULL_DIR/key" && -n "${PANEL_IP:-}" ]]; then
        repair_add repair_node_pull "node-pull" \
            "перезапишет скрипт и таймер node-pull (ключ ноды не меняется), включит таймер и заберёт набор"
    else
        repair_note "node-pull — ключа ноды нет, ставится пунктом 2 -> 4"
    fi

    if [[ -f /opt/remnanode/docker-compose.yml ]] && { geodata_legacy_mount || geodata_legacy_timer; }; then
        repair_add repair_geodata "Geo-базы: обновление самим ядром" \
            "подключит каталог баз в ноду целиком с записью (передеплой ноды, ~10 сек простоя), выключит таймер geo-update"
    fi

    if ipv6_off_or_pending && nginx_ipv6_listeners | grep -qx default; then
        repair_add repair_nginx_default "nginx: убрать стоковый сайт default" \
            "удалит default из sites-available и sites-enabled (копия в $RH_BACKUP_DIR): без IPv6 nginx из-за него не стартует; перезапустит nginx"
    fi

    repair_add repair_verify "Проверка служебных скриптов" \
        "ничего не меняет, только читает первую строку каждого скрипта"
    return 0
}

repair_print_plan() {
    local line fn label what n=0
    ui_section "БУДЕТ СДЕЛАНО"
    for line in "${REPAIR_PLAN[@]}"; do
        n=$((n+1))
        IFS='|' read -r fn label what <<< "$line"
        printf '   %d) %s\n' "$n" "$label"
        printf '      %s\n' "$what"
    done
    if [[ ${#REPAIR_SKIPS[@]} -gt 0 ]]; then
        ui_section "ПРОПУЩУ"
        local s
        for s in "${REPAIR_SKIPS[@]}"; do ui_skip "$s"; done
    fi
    echo
    ui_info "не тронет: фаервол, контейнер ноды, пакеты, ваши сайты nginx; перезагрузки не будет"
    echo
    return 0
}

# Выбор шагов по одному. Отдельной функцией, чтобы вопрос не оказался
# внутри шага установки — там ждать ввода нельзя.
repair_pick_steps() {
    local line fn label what ans kept=()
    echo
    for line in "${REPAIR_PLAN[@]}"; do
        IFS='|' read -r fn label what <<< "$line"
        read -ep "  $label — делать? [Y/n]: " ans || ans=""
        if [[ "$ans" =~ ^[Nn]$ ]]; then
            REPAIR_SKIPS+=("$label — отказались")
        else
            kept+=("$line")
        fi
    done
    REPAIR_PLAN=("${kept[@]}")
    return 0
}

run_repair() {
    SUMMARY=()
    ui_title "Починка настроенной ноды" "типовые поломки; конфиг сайта nginx не трогается"

    ui_kv "нода" "${SERVER_LABEL:-не определена} (${NODE_ROLE:-?})"
    ui_kv "панель" "${PANEL_IP:-не определена}"
    ui_kv "учётка и порт" "${ADMIN_USER:-?}, ${SSH_PORT:-?}"
    ui_kv "telegram" "$([[ -n "${TG_BOT_TOKEN:-}" ]] && echo "настроен" || echo "не настроен")"

    repair_build_plan
    repair_print_plan

    if [[ -z "$NONINTERACTIVE" ]]; then
        local ans
        read -ep "  Выполнить? [y — всё / s — выбрать по шагам / N — отмена]: " ans || ans=""
        case "$ans" in
            [Yy]) ;;
            [Ss]) repair_pick_steps ;;
            *)    echo "  Отменено. Ничего не изменено."; return 0 ;;
        esac
    fi

    # Дальше — работа без вопросов. Шаги идут под спиннером, их вывод уходит
    # в лог, и приглашение ввода было бы невидимо: установка просто встала бы.
    # Все ответы уже либо вычитаны с ноды, либо заданы.
    local NONINTERACTIVE=1

    if [[ ${#REPAIR_PLAN[@]} -eq 0 ]]; then
        echo "  Не выбрано ни одного шага. Ничего не изменено."
        return 0
    fi

    echo
    local line fn label what
    for line in "${REPAIR_PLAN[@]}"; do
        IFS='|' read -r fn label what <<< "$line"
        do_step "$label" "$fn"
    done

    local skipped
    for skipped in "${REPAIR_SKIPS[@]}"; do skip_step "$skipped"; done

    # Конфиг сайта nginx починка не переписывает: рядом может жить чужой
    # сайт. Переписать свой — пункт 2 -> 4, он покажет, что пишет.
    skip_step "Конфиг сайта nginx — не трогаю (переписать: пункт 2 -> 4)"

    save_state || true

    ui_section "Итог"
    ui_summary "${SUMMARY[@]}"
    echo
    ui_kv "ответы ноды" "$INSTALL_STATE"
    ui_kv "проверить" "sudo bash /tmp/setup.sh --check"
    ui_kv "сертификат" "sudo node-pull (журнал: journalctl -t node-pull)"
    return 0
}

# ===== lib/94-check.sh =================================================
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

# ===== lib/95-menu.sh ==================================================
# ##########################################################################
#  МЕНЮ
#  Главное меню и меню компонентов
# ##########################################################################

# ##########################################################################
#  МЕНЮ
# ##########################################################################
# Запуск компонента из меню.
# Обязательно через "if", а не напрямую: ERR-трап срабатывает даже при set +e,
# и любая ненулевая команда внутри comp_* убивала бы весь установщик.
# Внутри условия и set -e, и ERR-трап подавлены для всего поддерева вызова.
menu_step() {
    local label="$1"; shift
    if "$@"; then
        echo; ui_ok "$label"
    else
        echo; ui_err "$label — подробности в $SETUP_LOG"
    fi
    # Ответы, которые человек только что ввёл, надо запомнить: иначе на ноде
    # без install.conf их придётся вводить заново при каждой следующей правке.
    save_state || true
    return 0
}

# Передеплой из меню — с вопросом о версии: так ноду и откатывают, и возвращают
comp_node_menu() {
    ask_node_version
    comp_node
}

# Из меню ключ спрашиваем на месте: в полной установке его спросили заранее
comp_agent_menu() {
    ask_agent_key
    comp_agent
}

# Пункт 8 делает два шага подряд — оборачиваем, чтобы тоже шло через menu_step
comp_user_and_ssh() { comp_user && comp_ssh; }

# Диагностика из меню. Обязательно в подоболочке и обязательно внутри "if":
# rh_check штатно возвращает 1, когда нашла проблемы, и снимает себе set -e.
menu_check() {
    if ( rh_check "$@" ); then
        echo
        echo "Проблем не найдено."
    else
        echo
        echo "Найденное чинится пунктом 4 — он сам разберётся, что именно."
    fi
    return 0
}

# Починка из меню. NONINTERACTIVE НЕ выставляем: из меню починка обязана
# показать план и спросить подтверждение, иначе это кнопка вслепую.
menu_repair() {
    if run_repair; then
        echo
        echo "Проверить результат: пункт 3."
    else
        echo
        echo "Починка завершилась с ошибкой — подробности в $SETUP_LOG"
    fi
    return 0
}

# Пункт 4: сайт nginx и node-pull. Конфиг показывается целиком до записи —
# рядом с нодой может жить чужой сайт, и человек вправе видеть, что пишется.
comp_web_menu() {
    ask_role || return 1
    ask_panel_ip || return 1
    ask_node_label || return 1
    local f ans
    f=$(web_site_file)
    ui_section "Конфиг, который будет записан в $f"
    web_render_site | sed 's/^/    /'
    if [[ -f "$f" ]]; then
        ui_section "Отличия от текущего"
        diff -u "$f" <(web_render_site) | sed 's/^/    /' || true
    fi
    echo
    read -ep "  Записать конфиг и настроить node-pull? [y/N]: " ans || ans=""
    [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено, ничего не записано."; return 0; }
    comp_web_site && comp_node_pull
}

# Пункт 22: строка ключа этой ноды для панели — когда её надо добавить заново
show_panel_line() {
    get_server_ip || true
    ask_node_label || return 1
    if ! node_pull_panel_line >/dev/null 2>&1; then
        echo "  Ключа ноды нет ($NODE_PULL_DIR/key) — настройте node-pull пунктом 4."
        return 1
    fi
    echo "  На панели, в Termius:"
    printf "  echo '%s' | sudo tee -a /var/lib/node-pull/.ssh/authorized_keys\n" "$(node_pull_panel_line)"
    echo "  Потом здесь: sudo node-pull"
    return 0
}

components_menu() {
    while true; do
        ui_title "Компоненты" "доустановить или переустановить по одному"
        echo " 1) Cloudflare WARP        2) Docker          3) Нода (передеплой)"
        echo " 4) Сайт nginx + node-pull (покажет и спросит)"
        echo " 5) UFW + торренты         6) Sysctl-тюнинг"
        echo " 7) Swap                   8) Юзер + SSH-харденинг   9) Speedtest"
        echo "10) MTU (замер и закрепление)"
        echo "--- Безопасность / обслуживание ---"
        echo "11) Telegram-уведомления  12) fail2ban       13) Автообновления"
        echo "21) Время UTC + синхронизация   22) Строка ключа ноды для панели"
        echo "24) Учётка ИИ-агента"
        echo "25) Geo-базы Loyalsoldier (обновляет ядро)"
        echo "26) warp-native (WARP интерфейсом)  27) Psiphon (SOCKS5)"
        echo "28) Защита от проберов РКН (ipset, обновление раз в сутки)"
        echo "29) xray-клиент для Telegram (ноды в РФ, конфиг из подписки)"
        echo "30) Ядро Xray ноды: выбрать сборку и версию, обновить или откатить"
        echo "31) Проверка выходов для мониторинга (WARP, warp-cli, Psiphon)"
        echo "32) Сторож WARP (переподключает warp-cli при сбое)"
        echo "33) Чистка мёртвых FIN-WAIT-2 (сокеты, брошенные клиентами)"
        echo "14) Защита диска          15) Обновить ноду  16) Статус ноды"
        echo "20) Обновить систему (apt upgrade + перезагрузка)"
        echo "--- Диагностика ---"
        echo "17) bench.sh   18) ipregion   19) проверка блокировок (censorcheck)"
        echo "  0) Назад"
        printf '\n'; read -ep "  Выбор: " c
        case "$c" in
             1) menu_step "Cloudflare WARP"      comp_warp ;;
             2) menu_step "Docker"               comp_docker ;;
             3) menu_step "Нода (передеплой)"    comp_node_menu ;;
             4) menu_step "Сайт nginx + node-pull" comp_web_menu ;;
             5) menu_step "UFW + торренты"       comp_ufw ;;
             6) menu_step "Sysctl-тюнинг"        comp_sysctl ;;
             7) menu_step "Swap"                 comp_swap ;;
             8) menu_step "Юзер + SSH-харденинг" comp_user_and_ssh ;;
             9) menu_step "Speedtest"            comp_speedtest ;;
            10) menu_step "MTU"                  comp_mtu ;;
            11) menu_step "Telegram-уведомления" comp_telegram ;;
            12) menu_step "fail2ban"             comp_fail2ban ;;
            13) menu_step "Автообновления"       comp_autoupdates ;;
            14) menu_step "Защита диска"         comp_disk ;;
            15) menu_step "Обновление ноды"      comp_node_update ;;
            16) menu_step "Статус ноды"          node_status ;;
            17) menu_step "bench.sh"             run_bench ;;
            18) menu_step "ipregion"             run_geo ;;
            19) menu_step "censorcheck"          run_censor ;;
            20) menu_step "Обновление системы"   comp_os_update ;;
            21) menu_step "Время UTC"            comp_time ;;
            22) menu_step "Строка для панели"    show_panel_line ;;
            24) menu_step "Учётка ИИ-агента"      comp_agent_menu ;;
            25) menu_step "Geo-базы"              comp_geodata ;;
            26) menu_step "warp-native"           comp_warp_native_menu ;;
            27) menu_step "Psiphon"               comp_psiphon_menu ;;
            28) menu_step "Защита от проберов РКН" comp_rkn_block_menu ;;
            29) menu_step "xray-клиент для Telegram" comp_xray_client_menu ;;
            30) menu_step "Ядро Xray ноды"         comp_xray_fork_menu ;;
            31) menu_step "Проверка выходов"       comp_egressmon ;;
            32) menu_step "Сторож WARP"            comp_warpwatch ;;
            33) menu_step "Чистка FIN-WAIT-2"      comp_finwait ;;
             0) return ;;
             *) echo "Нет такого пункта." ;;
        esac
    done
}

main_menu() {
    while true; do
        ui_title "Установщик ноды FixError" "нода Remnawave: установка, диагностика, починка"
        echo " 1) Полная установка (чистый сервер)"
        echo " 2) Доустановить/переустановить компонент"
        echo " 3) Диагностика — что не так с этой нодой (ничего не меняет)"
        echo " 4) Починка по итогам диагностики"
        echo " 5) Диагностика + проверка забора с панели (node-pull --dry)"
        echo " 0) Выход"
        printf '\n'; read -ep "  Выбор: " m
        case "$m" in
            1) full_install || true ;;   # остановка уже объяснена, меню живёт дальше
            2) components_menu ;;
            3) menu_check ;;
            4) menu_repair ;;
            5) menu_check --deep ;;
            0) exit 0 ;;
            *) echo "Нет такого пункта." ;;
        esac
    done
}

# ===== lib/99-main.sh ==================================================
# ##########################################################################
#  ТОЧКА ВХОДА
#  Три режима: только загрузка функций (тесты), неинтерактивный, меню
# ##########################################################################

# Режим «только функции»: используется tests/, чтобы вызывать функции по одной
# без запуска установки. Работает и при source, и при обычном запуске.
if [[ -n "${RH_LIB_ONLY:-}" ]]; then
    return 0 2>/dev/null || exit 0
fi

# Диагностика без меню: тот же код, что в пункте 3. Ничего не меняет.
if [[ "${1:-}" == "--check" ]]; then
    if [[ -f "$INSTALL_STATE" ]]; then
        # shellcheck disable=SC1090
        source "$INSTALL_STATE"
    fi
    # Через "if": rh_check штатно возвращает 1, когда нашла проблемы, и без
    # этого set -e с ERR-трапом напечатали бы поверх отчёта аварийную простыню.
    if ( rh_check "${2:-}" ); then exit 0; else exit 1; fi
fi

# Только сторож WARP: быстро, без вопросов и без tmux. Xray и ноду не трогает,
# поэтому годится для раскатки по живым нодам.
if [[ "${1:-}" == "--warp-watchdog" ]]; then
    if [[ $EUID -ne 0 ]]; then echo "Нужен root: sudo bash $0 --warp-watchdog"; exit 1; fi
    if comp_warpwatch; then exit 0; else exit 1; fi
fi

# Только чистка мёртвых FIN-WAIT-2: быстро, без вопросов. Xray и ноду не
# трогает, годится для раскатки по живым нодам.
if [[ "${1:-}" == "--finwait" ]]; then
    if [[ $EUID -ne 0 ]]; then echo "Нужен root: sudo bash $0 --finwait"; exit 1; fi
    if comp_finwait; then exit 0; else exit 1; fi
fi

# Только RPS/RFS (приём сети на все ядра): быстро, без вопросов. Xray и
# ноду не трогает, годится для раскатки по живым нодам.
if [[ "${1:-}" == "--rps" ]]; then
    if [[ $EUID -ne 0 ]]; then echo "Нужен root: sudo bash $0 --rps"; exit 1; fi
    if comp_rps; then exit 0; else exit 1; fi
fi

# Только защита от проберов РКН: поставить или обновить (скрипт, таймер,
# журнал отброшенных, правило ufw) без вопросов и без tmux. Xray и ноду не
# трогает. Годится и для серверов без ноды (панель, сайт): нужен включённый
# ufw; свои исключения — заранее в /etc/fixerror-node/rkn-allow.txt.
if [[ "${1:-}" == "--rkn-block" ]]; then
    if [[ $EUID -ne 0 ]]; then echo "Нужен root: sudo bash $0 --rkn-block"; exit 1; fi
    if [[ -f "$INSTALL_STATE" ]]; then
        # shellcheck disable=SC1090
        source "$INSTALL_STATE"
    fi
    # Файла ответов на ноде может уже не быть: IP панели тогда берём из
    # стоящего скрипта, иначе панель выпала бы из исключений
    if [[ -z "${PANEL_IP:-}" && -f "$RKN_BIN" ]]; then
        PANEL_IP=$(sed -n 's/^PANEL_IP=\([0-9a-fA-F.:]*\)$/\1/p' "$RKN_BIN" | head -1)
    fi
    RKN_BLOCK="y"
    if comp_rkn_block; then exit 0; else exit 1; fi
fi

# Дальше начинается работа, а не чтение: уходим в tmux, чтобы обрыв ssh не
# бросил установку на середине, и берём замок от второго запуска.
#
# Порядок важен. Если взять замок ДО tmux, дескриптор замка унаследует клиент
# tmux и продержит его всю сессию — и установщик внутри tmux упрётся в
# собственный замок: «уже работает другой запуск». Так и было, проверено.
# А второй интерактивный запуск при таком порядке просто подключится к уже
# идущей сессии tmux (new-session -A) — это ровно то, что нужно.
rh_session_guard "$@"
rh_take_lock

# Починка уже настроенной ноды: без вопросов, без переустановки
if [[ "${1:-}" == "--repair" ]]; then
    NONINTERACTIVE=1
    if [[ -f "$INSTALL_STATE" ]]; then
        # shellcheck disable=SC1090
        source "$INSTALL_STATE"
    fi
    detect_existing_setup
    validate_ssh_params
    run_repair
    exit 0
fi

# Конфиг-файл первым аргументом — неинтерактивная установка
if [[ -n "$1" && -f "$1" ]]; then
    echo "Загружаю конфигурацию из файла: $1"
    # shellcheck disable=SC1090
    source "$1"
    NONINTERACTIVE=1
    # Чего нет в файле ответов — спросить в терминале (без терминала — как раньше:
    # нейтральные значения или остановка с объяснением)
    if [[ -t 0 ]]; then
        ASK_MISSING=1
        [[ -z "${ADMIN_USER:-}" ]] && ASK_ADMIN_USER=1
        [[ -z "${SSH_PORT:-}" ]] && ASK_SSH_PORT=1
    fi
    validate_ssh_params
fi

if [[ -n "$NONINTERACTIVE" ]]; then
    NONINTERACTIVE=1
    # Через if: остановленная установка уже объяснила причину сама, а голый
    # вызов под set -e поверх её объяснения напечатал бы аварийную рамку.
    if ! full_install; then exit 1; fi
else
    # Интерактив: подхватить сохранённые данные прошлой установки как значения по умолчанию
    if [[ -f "$INSTALL_STATE" ]]; then
        # shellcheck disable=SC1090
        source "$INSTALL_STATE"
        STATE_LOADED=1
    fi
    # Дополняем тем, что можно вычитать с самого сервера. Вызывается всегда:
    # install.conf может существовать, но быть неполным — например, создан
    # ранней версией или после точечной правки через меню.
    detect_existing_setup
    if [[ -z "$STATE_LOADED" && -n "${PANEL_IP:-}${REMNA_SECRET:-}${TG_BOT_TOKEN:-}" ]]; then
        echo "Файла с ответами нет, но нода настроена — вычитал с сервера:"
        [[ -n "${SERVER_LABEL:-}" ]]         && echo "  нода:     $SERVER_LABEL (${NODE_ROLE:-?})"
        [[ -n "${PANEL_IP:-}" ]]             && echo "  панель:   $PANEL_IP"
        [[ -n "${REMNA_SECRET:-}" ]]         && echo "  секрет:   найден в docker-compose.yml"
        [[ -n "${TG_BOT_TOKEN:-}" ]]         && echo "  Telegram: токен и chat_id найдены"
        echo "  Значения подставлены в вопросы — проверьте их там."
        STATE_LOADED=1
    fi
    validate_ssh_params
    main_menu
fi
