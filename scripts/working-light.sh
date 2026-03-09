#!/bin/bash

# Working Light Control with Retry Logic
# 自动重试 3 次，如果第一次失败

ENTITY_ID="switch.sonoff_100043dad5"
HA_URL="https://homeassistant.broadwise.com.au"
TOKEN="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJkMmE0MDZmYzgyZDg0ZDZlODU5MjUzODA4MTNjZWJiNyIsImlhdCI6MTc3MjU0NzM3OCwiZXhwIjoyMDg3OTA3Mzc4fQ.B1FFYy6lqk84tXk-OTpnf1MuKcuZwi--7BDPELBK6ic"
MAX_RETRIES=3
RETRY_DELAY=10

turn_on() {
    curl -s -X POST "$HA_URL/api/services/switch/turn_on" \
        -H "Authorization: Bearer $TOKEN" \
        -H "Content-Type: application/json" \
        -d "{\"entity_id\": \"$ENTITY_ID\"}" \
        -w "%{http_code}" -o /tmp/ha_response_$$.txt
}

turn_off() {
    curl -s -X POST "$HA_URL/api/services/switch/turn_off" \
        -H "Authorization: Bearer $TOKEN" \
        -H "Content-Type: application/json" \
        -d "{\"entity_id\": \"$ENTITY_ID\"}" \
        -w "%{http_code}" -o /tmp/ha_response_$$.txt
}

check_status() {
    curl -s "$HA_URL/api/states/$ENTITY_ID" \
        -H "Authorization: Bearer $TOKEN" | grep -q '"state":"on"'
}

ACTION=$1

case $ACTION in
    on)
        echo "尝试打开工作灯..."
        for i in $(seq 1 $MAX_RETRIES); do
            STATUS_CODE=$(turn_on)
            if [ "$STATUS_CODE" = "200" ]; then
                echo "✅ 工作灯已打开"
                exit 0
            fi
            echo "第 $i 次尝试失败 (HTTP $STATUS_CODE)，等待 ${RETRY_DELAY}s 后重试..."
            sleep $RETRY_DELAY
        done
        echo "❌ 多次尝试后仍失败"
        exit 1
        ;;
    off)
        echo "尝试关闭工作灯..."
        for i in $(seq 1 $MAX_RETRIES); do
            STATUS_CODE=$(turn_off)
            if [ "$STATUS_CODE" = "200" ]; then
                echo "✅ 工作灯已关闭"
                exit 0
            fi
            echo "第 $i 次尝试失败 (HTTP $STATUS_CODE)，等待 ${RETRY_DELAY}s 后重试..."
            sleep $RETRY_DELAY
        done
        echo "❌ 多次尝试后仍失败"
        exit 1
        ;;
    status)
        if check_status; then
            echo "✅ 工作灯状态: 开启"
            exit 0
        else
            echo "⚪ 工作灯状态: 关闭"
            exit 0
        fi
        ;;
    *)
        echo "用法: $0 {on|off|status}"
        exit 1
        ;;
esac
