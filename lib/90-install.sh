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
