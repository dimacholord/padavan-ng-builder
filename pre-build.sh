#!/bin/bash
set -e

echo "=== [pre-build] Подготовка ZeroTier и оптимизация ядра (ZRAM + TUN) ==="

SRC_DIR=$(find "$GITHUB_WORKSPACE" -maxdepth 2 -type d -name "trunk" | head -n 1)

if [ -z "$SRC_DIR" ]; then
    echo "Ошибка: не найдена папка trunk в исходниках прошивки!"
    exit 1
fi

# Собираем URL без искажений
REPO_HOST="https://github.com"
REPO_PATH="h70076333/Padavan-KVR.git"

# 1. Скачиваем актуальный пакет zerotier из Padavan-KVR
rm -rf /tmp/padavan-kvr
git clone --depth=1 --filter=blob:none --sparse "${REPO_HOST}/${REPO_PATH}" /tmp/padavan-kvr
cd /tmp/padavan-kvr
git sparse-checkout set trunk/user/zerotier

cp -rf /tmp/padavan-kvr/trunk/user/zerotier "$SRC_DIR/user/"

# 2. Регистрируем ZeroTier в системе сборки и Kconfig
if ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$SRC_DIR/user/Makefile"; then
    echo "" >> "$SRC_DIR/user/Makefile"
    echo 'dir_$(CONFIG_FIRMWARE_INCLUDE_ZEROTIER) += zerotier' >> "$SRC_DIR/user/Makefile"
fi

if ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$SRC_DIR/config/config.in"; then
    sed -i '/endmenu/i bool "Include ZeroTier One VPN" CONFIG_FIRMWARE_INCLUDE_ZEROTIER' "$SRC_DIR/config/config.in"
fi

# 3. Активируем TUN, SWAP и ZRAM (LZO) в конфигах ядра для MT7620
for KCONF in "$SRC_DIR"/configs/kernel/*7620*.config; do
    if [ -f "$KCONF" ]; then
        echo "Патчим конфиг ядра: $KCONF"
        for OPT in CONFIG_TUN CONFIG_SWAP CONFIG_ZRAM CONFIG_ZSMALLOC CONFIG_CRYPTO_LZO; do
            sed -i "s/# $OPT is not set/$OPT=y/g" "$KCONF"
            grep -q "$OPT=y" "$KCONF" || echo "$OPT=y" >> "$KCONF"
        done
    fi
done

echo "=== [pre-build] Готово к сборке ==="
