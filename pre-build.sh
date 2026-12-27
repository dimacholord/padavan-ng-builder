#!/bin/bash
set -e

echo "=== [pre-build] Автопоиск платы S1010 и интеграция ZeroTier + ZRAM ==="

SRC_DIR=$(find "$GITHUB_WORKSPACE" -maxdepth 2 -type d -name "trunk" | head -n 1)

if [ -z "$SRC_DIR" ]; then
    echo "Ошибка: не найдена папка trunk!"
    exit 1
fi

echo "Доступные шаблоны Sercomm в прошивке:"
ls -la "$SRC_DIR/configs/templates/sercomm/" || true

# 1. Ищем родной шаблон для Smart Box Flash / RT-S1010 в папке sercomm
S1010_TPL=$(find "$SRC_DIR/configs/templates" -type f \( -iname "*flash*" -o -iname "*1010*" \) | head -n 1)

if [ -n "$S1010_TPL" ]; then
    echo "Успешно выбран шаблон: $S1010_TPL"
    cp -f "$S1010_TPL" /tmp/base_s1010.config
    cat "$GITHUB_WORKSPACE/configs.build/RT-S1010.config" >> /tmp/base_s1010.config
    cp -f /tmp/base_s1010.config "$GITHUB_WORKSPACE/configs.build/RT-S1010.config"
else
    echo "ОШИБКА: Шаблон S1010 не найден! Проверьте список файлов выше."
    exit 1
fi

# 2. Скачиваем пакет zerotier из Padavan-KVR
REPO_HOST="https://github.com"
REPO_PATH="h70076333/Padavan-KVR.git"

rm -rf /tmp/padavan-kvr
git clone --depth=1 --filter=blob:none --sparse "${REPO_HOST}/${REPO_PATH}" /tmp/padavan-kvr
cd /tmp/padavan-kvr
git sparse-checkout set trunk/user/zerotier

cp -rf /tmp/padavan-kvr/trunk/user/zerotier "$SRC_DIR/user/"

# 3. Регистрируем ZeroTier в user/Makefile и config.in
if ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$SRC_DIR/user/Makefile"; then
    echo "" >> "$SRC_DIR/user/Makefile"
    echo 'dir_$(CONFIG_FIRMWARE_INCLUDE_ZEROTIER) += zerotier' >> "$SRC_DIR/user/Makefile"
fi

CONF_IN=$(find "$SRC_DIR" -name "config.in" | head -n 1)
if [ -n "$CONF_IN" ] && ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$CONF_IN"; then
    sed -i '/endmenu/i bool "Include ZeroTier One VPN" CONFIG_FIRMWARE_INCLUDE_ZEROTIER' "$CONF_IN"
fi

# 4. Включаем TUN, SWAP и ZRAM (LZO) в конфигах ядра Sercomm / MT7620
for KCONF in "$SRC_DIR"/configs/boards/SERCOMM/*/kernel-3.4.x.config "$SRC_DIR"/configs/boards/Ralink/*/kernel-3.4.x.config; do
    if [ -f "$KCONF" ]; then
        for OPT in CONFIG_TUN CONFIG_SWAP CONFIG_ZRAM CONFIG_ZSMALLOC CONFIG_CRYPTO_LZO; do
            sed -i "s/# $OPT is not set/$OPT=y/g" "$KCONF"
            grep -q "$OPT=y" "$KCONF" || echo "$OPT=y" >> "$KCONF"
        done
    fi
done

echo "=== [pre-build] Подготовка успешно завершена ==="
