#!/bin/bash
# ===========================================
#  setup_ru.sh — настройка RU VPS (relay)
#  Запуск: sudo bash setup_ru.sh <NL_IP>
#  Пример: sudo bash setup_ru.sh 185.22.33.44
# ===========================================

set -e

# --- Проверка аргумента ---
if [ -z "$1" ]; then
  echo "❌ Ошибка: не указан IP голландского сервера"
  echo "   Использование: sudo bash setup_ru.sh <NL_IP>"
  exit 1
fi

NL_IP="$1"

echo "======================================="
echo "  Настройка RU VPS: relay → $NL_IP"
echo "======================================="

# --- Выбор метода ---
echo ""
echo "Выбери метод проброса трафика:"
echo "  1) iptables (проще, рекомендуется)"
echo "  2) Xray dokodemo-door (гибче)"
echo ""
read -rp "Введи 1 или 2: " METHOD

# --- Общие шаги ---
echo "[1/4] Обновление системы..."
apt update && apt upgrade -y
apt install -y curl wget ufw

echo "[2/4] Включение IP форвардинга..."
grep -q "net.ipv4.ip_forward=1" /etc/sysctl.conf || \
  echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf
sysctl -p

# --- Метод 1: iptables ---
if [ "$METHOD" = "1" ]; then
  echo "[3/4] Настройка iptables..."
  apt install -y iptables iptables-persistent

  # Очистить старые правила на этот порт (если есть)
  iptables -t nat -D PREROUTING -p tcp --dport 443 -j DNAT \
    --to-destination "$NL_IP":443 2>/dev/null || true
  iptables -t nat -D POSTROUTING -p tcp -d "$NL_IP" --dport 443 \
    -j MASQUERADE 2>/dev/null || true

  # Добавить правила
  iptables -t nat -A PREROUTING -p tcp --dport 443 -j DNAT \
    --to-destination "$NL_IP":443
  iptables -t nat -A POSTROUTING -p tcp -d "$NL_IP" --dport 443 \
    -j MASQUERADE

  # Сохранить
  netfilter-persistent save
  echo "  ✅ iptables настроен и сохранён"

# --- Метод 2: Xray dokodemo-door ---
elif [ "$METHOD" = "2" ]; then
  echo "[3/4] Установка Xray + dokodemo-door..."
  bash <(curl -Ls https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh)

  cat > /usr/local/etc/xray/config.json << EOF
{
  "log": {
    "loglevel": "warning"
  },
  "inbounds": [
    {
      "port": 443,
      "protocol": "dokodemo-door",
      "settings": {
        "address": "${NL_IP}",
        "port": 443,
        "network": "tcp"
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom"
    }
  ]
}
EOF

  systemctl enable xray
  systemctl restart xray
  echo "  ✅ Xray dokodemo-door настроен"

else
  echo "❌ Неверный выбор. Запусти скрипт заново."
  exit 1
fi

# --- Firewall ---
echo "[4/4] Настройка UFW..."
ufw allow 22/tcp
ufw allow 443/tcp
ufw --force enable

echo ""
echo "======================================="
echo "  ✅ RU VPS готов!"
echo "======================================="
echo ""
echo "  Трафик: $(curl -s ifconfig.me):443 → ${NL_IP}:443"
echo ""
echo "  Следующий шаг — настройка клиента:"
echo "  Возьми ссылку vless:// из панели NL VPS"
echo "  и замени в ней IP на: $(curl -s ifconfig.me)"
echo ""
echo "  Проверка: зайди на https://whoer.net"
echo "  Должен показать IP Нидерландов, не России"
echo "======================================="