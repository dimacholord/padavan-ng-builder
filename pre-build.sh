#!/bin/bash
set -e

echo "=== [pre-build] Автопоиск платы S1010 и интеграция ZeroTier + ZRAM ==="

SRC_DIR=$(find "$GITHUB_WORKSPACE" -maxdepth 2 -type d -name "trunk" | head -n 1)

if [ -z "$SRC_DIR" ]; then
    echo "Ошибка: не найдена папка trunk!"
    exit 1
fi

# 1. Ищем родной шаблон для S1010 (Smart Box Flash) в исходниках padavan-ng
S1010_TPL=$(find "$SRC_DIR/configs/templates" -iname "*1010*" -o -iname "*flash*" -o -iname "*sercomm*" | head -n 1)
S1010_BOARD=$(find "$SRC_DIR/configs/boards" -maxdepth 3 -type d \( -iname "*1010*" -o -iname "*flash*" -o -iname "*sercomm*" \) | head -n 1)

echo "Найден шаблон: $S1010_TPL"
echo "Найдена папка платы: $S1010_BOARD"

if [ -n "$S1010_TPL" ]; then
    # Берем родной базовый конфиг платы S1010 и дописываем в конец наши переопределения из configs.build/RT-S1010.config
    cp -f "$S1010_TPL" /tmp/base_s1010.config
    cat "$GITHUB_WORKSPACE/configs.build/RT-S1010.config" >> /tmp/base_s1010.config
    cp -f /tmp/base_s1010.config "$GITHUB_WORKSPACE/configs.build/RT-S1010.config"
else
    echo "ВНИМАНИЕ: Шаблон S1010 не найден автоматически! Список доступных плат Ralink:"
    ls -la "$SRC_DIR/configs/boards/Ralink/" || true
fi

# 2. Скачиваем пакет zerotier из Padavan-KVR
REPO_HOST="https://github.com"
REPO_PATH="h70076333/Padavan-KVR.git"

rm -rf /tmp/padavan-kvr
git clone --depth=1 --filter=blob:none --sparse "${REPO_HOST}/${REPO_PATH}" /tmp/padavan-kvr
cd /tmp/padavan-kvr
git sparse-checkout set trunk/user/zerotier

cp -rf /tmp/padavan-kvr/trunk/user/zerotier "$SRC_DIR/user/"

# 3. Регистрируем ZeroTier в user/Makefile и актуальном config.in
if ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$SRC_DIR/user/Makefile"; then
    echo "" >> "$SRC_DIR/user/Makefile"
    echo 'dir_$(CONFIG_FIRMWARE_INCLUDE_ZEROTIER) += zerotier' >> "$SRC_DIR/user/Makefile"
fi

CONF_IN=$(find "$SRC_DIR" -name "config.in" | head -n 1)
if [ -n "$CONF_IN" ] && ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$CONF_IN"; then
    echo "Регистрируем ZeroTier в $CONF_IN"
    sed -i '/endmenu/i bool "Include ZeroTier One VPN" CONFIG_FIRMWARE_INCLUDE_ZEROTIER' "$CONF_IN"
fi

# 4. Включаем TUN, SWAP и ZRAM (LZO) во всех конфигах ядра для MT7620 / S1010
for KCONF in "$SRC_DIR"/configs/boards/Ralink/*/kernel-3.4.x.config "$SRC_DIR"/configs/kernel/*7620*.config; do
    if [ -f "$KCONF" ]; then
        for OPT in CONFIG_TUN CONFIG_SWAP CONFIG_ZRAM CONFIG_ZSMALLOC CONFIG_CRYPTO_LZO; do
            sed -i "s/# $OPT is not set/$OPT=y/g" "$KCONF"
            grep -q "$OPT=y" "$KCONF" || echo "$OPT=y" >> "$KCONF"
        done
    fi
done

echo "=== [pre-build] Подготовка успешно завершена ==="
