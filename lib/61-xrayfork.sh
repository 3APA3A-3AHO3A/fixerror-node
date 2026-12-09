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
