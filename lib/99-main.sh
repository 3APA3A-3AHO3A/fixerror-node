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
