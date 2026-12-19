#!/bin/bash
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
