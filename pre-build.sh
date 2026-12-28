#!/bin/bash
set -e

echo "=== [pre-build] Подготовка S1010: ZeroTier + AmneziaWG + OpenVPN + Privoxy + DoH + ZRAM + TUN ==="

SRC_DIR=$(find "$GITHUB_WORKSPACE" -maxdepth 2 -type d -name "trunk" | head -n 1)

if [ -z "$SRC_DIR" ]; then
    echo "Ошибка: не найдена папка trunk!"
    exit 1
fi

# 1. Подставляем родной шаблон платы Smart Box Flash / RT-S1010
S1010_TPL=$(find "$SRC_DIR/configs/templates" -type f \( -iname "*flash*" -o -iname "*1010*" \) | head -n 1)
if [ -n "$S1010_TPL" ]; then
    echo "Выбран базовый шаблон: $S1010_TPL"
    cp -f "$S1010_TPL" /tmp/base_s1010.config
    cat "$GITHUB_WORKSPACE/configs.build/RT-S1010.config" >> /tmp/base_s1010.config
    cp -f /tmp/base_s1010.config "$GITHUB_WORKSPACE/configs.build/RT-S1010.config"
else
    echo "ОШИБКА: Шаблон S1010 не найден!"
    exit 1
fi

# 2. Скачиваем и подключаем пакет ZeroTier
REPO_HOST="https://github.com"
REPO_PATH="h70076333/Padavan-KVR.git"

rm -rf /tmp/padavan-kvr
git clone --depth=1 --filter=blob:none --sparse "${REPO_HOST}/${REPO_PATH}" /tmp/padavan-kvr
cd /tmp/padavan-kvr
git sparse-checkout set trunk/user/zerotier
cp -rf /tmp/padavan-kvr/trunk/user/zerotier "$SRC_DIR/user/"

if ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$SRC_DIR/user/Makefile"; then
    echo "" >> "$SRC_DIR/user/Makefile"
    echo 'dir_$(CONFIG_FIRMWARE_INCLUDE_ZEROTIER) += zerotier' >> "$SRC_DIR/user/Makefile"
fi

# Прописываем опцию во все найденные config.in, чтобы конфигуратор не вырезал ZEROTIER=y
find "$SRC_DIR" -maxdepth 3 -name "config.in" | while read -r CONF_IN; do
    if ! grep -q "CONFIG_FIRMWARE_INCLUDE_ZEROTIER" "$CONF_IN"; then
        sed -i '/endmenu/i bool "Include ZeroTier One VPN" CONFIG_FIRMWARE_INCLUDE_ZEROTIER' "$CONF_IN"
    fi
done

# 3. Гарантированное вшивание TUN=y (для ZeroTier/OpenVPN), ZRAM (LZO) и FQ_CODEL в ядро
find "$SRC_DIR/configs/boards" -name "kernel-3.4.x.config" | while read -r KCONF; do
    echo "Патчим конфиг ядра: $KCONF"
    for OPT in CONFIG_TUN CONFIG_SWAP CONFIG_ZRAM CONFIG_ZSMALLOC CONFIG_CRYPTO_LZO CONFIG_NET_SCH_FQ_CODEL; do
        sed -i "s/^# ${OPT} is not set/${OPT}=y/g" "$KCONF"
        sed -i "s/^${OPT}=m/${OPT}=y/g" "$KCONF"
        grep -q "^${OPT}=y" "$KCONF" || echo "${OPT}=y" >> "$KCONF"
    done
done

echo "=== [pre-build] Подготовка успешно завершена ==="
