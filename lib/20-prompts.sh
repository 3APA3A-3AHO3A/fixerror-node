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
