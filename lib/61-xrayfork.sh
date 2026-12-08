# ##########################################################################
#  ЯДРО XRAY НОДЫ
#  Сборка Medium1992/Xray-core-fork вместо Xray, встроенного в образ ноды
# ##########################################################################
#
# Форк — upstream Xray-core с добавками для сервера (регулятор окон HTTP/2 для
# XHTTP, Mux.Cool поверх XHTTP и др.). Клиентам ничего менять не нужно.
# Бинарник лежит рядом с compose ($XRAY_FORK_BIN) и подключается в контейнер
# вместо /usr/local/bin/xray. Раньше его клали руками, и нода, поставленная
# установщиком, оставалась на встроенном Xray — в панели это видно по версии
# ядра без суффикса -h2Flow.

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

# Строка тома в compose — по ней проверяем, подключён ли форк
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

# Скачать сборку $XRAY_FORK_TAG, сверить sha256 с sha256sums.txt того же
# релиза, убедиться, что она запускается, и только тогда подменить файл.
# Сбой на любом шаге оставляет прежний бинарник на месте.
xray_fork_fetch() {
    local arch url tmp want got ver
    if ! arch=$(xray_fork_arch); then
        echo "  [СБОЙ] архитектура $(uname -m): сборок форка под неё нет"
        return 1
    fi
    if [[ ! "${XRAY_FORK_TAG:-}" =~ ^v[0-9A-Za-z._-]+$ ]]; then
        echo "  [СБОЙ] XRAY_FORK_TAG='${XRAY_FORK_TAG:-}' — не похоже на тег релиза"
        return 1
    fi
    url="https://github.com/$XRAY_FORK_REPO/releases/download/$XRAY_FORK_TAG"
    tmp=$(mktemp -d)
    ui_step_status "Ядро Xray: качаю $XRAY_FORK_TAG ($arch)"
    if ! curl -fsSL --max-time 180 "$url/xray-linux-$arch" -o "$tmp/xray" \
       || ! curl -fsSL --max-time 30 "$url/sha256sums.txt" -o "$tmp/sums"; then
        rm -rf "$tmp"
        echo "  [СБОЙ] не скачалась сборка $XRAY_FORK_TAG (см. $url)"
        return 1
    fi
    want=$(awk -v f="xray-linux-$arch" '$2 == f || $2 == "*" f { print $1; exit }' "$tmp/sums")
    got=$(sha256sum "$tmp/xray" | awk '{print $1}')
    if [[ -z "$want" || "$want" != "$got" ]]; then
        rm -rf "$tmp"
        echo "  [СБОЙ] контрольная сумма не сошлась (ждал ${want:-нет в sha256sums.txt}, получил $got)"
        return 1
    fi
    chmod 755 "$tmp/xray"
    if ! ver=$("$tmp/xray" version 2>/dev/null | head -1 | awk '{print $2}') || [[ -z "$ver" ]]; then
        rm -rf "$tmp"
        echo "  [СБОЙ] скачанный бинарник не запускается"
        return 1
    fi
    mkdir -p "$(dirname "$XRAY_FORK_BIN")"
    install -o root -g root -m 755 "$tmp/xray" "$XRAY_FORK_BIN.new"
    mv -f "$XRAY_FORK_BIN.new" "$XRAY_FORK_BIN"
    rm -rf "$tmp"
    echo "  Ядро Xray $ver ($XRAY_FORK_TAG) — в $XRAY_FORK_BIN, sha256 сверена"
    return 0
}

# Шаг полной установки: только скачать. Подключит его comp_node, когда будет
# писать compose (он идёт следом).
comp_xray_fork() {
    echo ">>> Ядро Xray (форк $XRAY_FORK_REPO)..."
    if [[ -x "$XRAY_FORK_BIN" && -z "${RH_FORCE:-}" ]]; then
        echo "  Уже лежит: $("$XRAY_FORK_BIN" version 2>/dev/null | head -1 | awk '{print $2}'). Обновить — меню, пункт 2 -> 30."
        return 0
    fi
    xray_fork_fetch || return 1
    return 0
}

# Из меню: скачать (заново) и пересоздать контейнер. Файл подключён одним
# томом, и подмена его содержимого без пересоздания контейнера не видна, а
# compose при этом не меняется — поэтому --force-recreate (RH_NODE_RECREATE).
comp_xray_fork_menu() {
    local RH_FORCE=1 RH_NODE_RECREATE=1
    # Без local: выбор запоминается в install.conf (save_state после пункта меню)
    XRAY_FORK=y
    if [[ -z "${NONINTERACTIVE:-}" ]]; then
        local t
        read -ep "  Тег релиза [$XRAY_FORK_TAG]: " t
        t=$(echo "$t" | tr -d '[:space:]')
        [[ -n "$t" ]] && XRAY_FORK_TAG="$t"
    fi
    comp_xray_fork || return 1
    comp_node || return 1
    echo "  В контейнере сейчас: Xray $(xray_fork_running_version)"
    return 0
}
