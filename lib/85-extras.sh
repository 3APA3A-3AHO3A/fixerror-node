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
