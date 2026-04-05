#!/bin/bash
# ===========================================
#  setup_nl.sh — настройка NL VPS (3x-ui)
#  Запуск: sudo bash setup_nl.sh
# ===========================================

set -e

echo "======================================="
echo "  Настройка NL VPS: 3x-ui + Xray"
echo "======================================="

# --- 1. Обновление системы ---
echo "[1/5] Обновление системы..."
apt update && apt upgrade -y
apt install -y curl wget ufw

# --- 2. Установка 3x-ui ---
echo "[2/5] Установка 3x-ui..."
bash <(curl -Ls https://raw.githubusercontent.com/mhsanaei/3x-ui/master/install.sh)

# --- 3. Обновление GeoIP баз ---
echo "[3/5] Обновление GeoIP баз..."
XRAY_DIR="/usr/local/x-ui/bin"
TMP_DIR=$(mktemp -d)
BASE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download"
FAILED=0

wget -q --show-progress -O "${TMP_DIR}/geoip.dat"   "${BASE_URL}/geoip.dat"   || FAILED=1
wget -q --show-progress -O "${TMP_DIR}/geosite.dat" "${BASE_URL}/geosite.dat" || FAILED=1

if [ "$FAILED" -eq 1 ] || [ ! -s "${TMP_DIR}/geoip.dat" ] || [ ! -s "${TMP_DIR}/geosite.dat" ]; then
  echo "❌ Ошибка скачивания GeoIP — установка продолжается без обновления баз"
  rm -rf "$TMP_DIR"
else
  mv "${TMP_DIR}/geoip.dat"   "${XRAY_DIR}/geoip.dat"
  mv "${TMP_DIR}/geosite.dat" "${XRAY_DIR}/geosite.dat"
  rm -rf "$TMP_DIR"
  echo "✅ GeoIP базы обновлены"
fi

# --- 4. Настройка firewall ---
echo "[4/5] Настройка UFW..."
ufw allow 22/tcp    # SSH
ufw allow 2053/tcp  # панель 3x-ui
ufw allow 443/tcp   # VLESS Reality
ufw --force enable

# --- 5. Автообновление GeoIP через cron (с защитой от битых файлов) ---
echo "[5/5] Настройка автообновления GeoIP (каждый понедельник в 3:00)..."

cat > /usr/local/bin/update-geoip.sh << 'EOF'
#!/bin/bash
XRAY_DIR="/usr/local/x-ui/bin"
TMP_DIR=$(mktemp -d)
BASE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download"
FAILED=0

echo "[$(date)] Обновление GeoIP баз..."

# Скачиваем во временные файлы
wget -q -O "${TMP_DIR}/geoip.dat"   "${BASE_URL}/geoip.dat"   || FAILED=1
wget -q -O "${TMP_DIR}/geosite.dat" "${BASE_URL}/geosite.dat" || FAILED=1

if [ "$FAILED" -eq 1 ]; then
  echo "[$(date)] ❌ Ошибка скачивания — рабочие файлы не тронуты"
  rm -rf "$TMP_DIR"
  exit 1
fi

# Проверяем что файлы не пустые
if [ ! -s "${TMP_DIR}/geoip.dat" ] || [ ! -s "${TMP_DIR}/geosite.dat" ]; then
  echo "[$(date)] ❌ Файлы пустые — рабочие файлы не тронуты"
  rm -rf "$TMP_DIR"
  exit 1
fi

# Всё ок — заменяем рабочие файлы
mv "${TMP_DIR}/geoip.dat"   "${XRAY_DIR}/geoip.dat"
mv "${TMP_DIR}/geosite.dat" "${XRAY_DIR}/geosite.dat"
rm -rf "$TMP_DIR"

systemctl restart x-ui
echo "[$(date)] ✅ GeoIP базы обновлены, x-ui перезапущен"
EOF

chmod +x /usr/local/bin/update-geoip.sh

# Регистрируем в cron
cat > /etc/cron.d/geoip-update << 'EOF'
0 3 * * 1 root /usr/local/bin/update-geoip.sh >> /var/log/geoip-update.log 2>&1
EOF

# --- Перезапуск x-ui ---
systemctl restart x-ui

echo ""
echo "======================================="
echo "  ✅ NL VPS готов!"
echo "======================================="
echo ""
echo "  Панель 3x-ui: http://$(curl -s ifconfig.me):2053"
echo "  Логин:        admin"
echo "  Пароль:       admin  ← СМЕНИТЬ!"
echo ""
echo "  Следующий шаг:"
echo "  1. Открой панель в браузере"
echo "  2. Inbounds → Add Inbound"
echo "  3. Protocol: vless, Port: 443, Security: Reality"
echo "  4. Dest: itunes.apple.com:443, SNI: itunes.apple.com"
echo "  5. Fingerprint: chrome → Get New Cert → Save"
echo "  6. Скопируй ссылку vless:// — нужна для RU VPS и клиента"
echo "======================================="