#!/bin/bash
# Camera Snapshot Script for OpenClaw
# Captures snapshots from Home Assistant cameras

HA_URL="https://homeassistant.broadwise.com.au"
TOKEN="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJkMmE0MDZmYzgyZDg0ZDZlODU5MjUzODA4MTNjZWJiNyIsImlhdCI6MTc3MjU0NzM3OCwiZXhwIjoyMDg3OTA3Mzc4fQ.B1FFYy6lqk84tXk-OTpnf1MuKcuZwi--7BDPELBK6ic"
SNAPSHOT_DIR="$HOME/.openclaw/workspace/home-camshot"

# Create snapshot directory with today's date
TODAY=$(date +%Y-%m-%d)
OUTPUT_DIR="$SNAPSHOT_DIR/$TODAY"
mkdir -p "$OUTPUT_DIR"

# Camera entities (from HA)
CAMERAS=(
  "camera.yi_camera_front_road_1st_floor"
  "camera.yi_camera_living_room"
  "camera.yi_camera_garage"
  "camera.yi_camera_front_yard_ground"
  "camera.doorbell"
  "camera.livingroom"
  "camera.frontroad"
)

echo "=== Camera Snapshot $(date) ==="
echo "Output: $OUTPUT_DIR"

SUCCESS=0
FAILED=0

for CAMERA in "${CAMERAS[@]}"; do
  CAMERA_NAME=$(echo $CAMERA | cut -d. -f2)
  OUTPUT_FILE="$OUTPUT_DIR/${CAMERA_NAME}.jpg"
  
  # Get camera entity first to get the entity picture
  ENTITY_JSON=$(curl -s -H "Authorization: Bearer $TOKEN" \
    "$HA_URL/api/states/$CAMERA")
  
  # Try to get the entity_picture or use proxy endpoint
  ENTITY_PICTURE=$(echo "$ENTITY_JSON" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('attributes',{}).get('entity_picture',''))" 2>/dev/null)
  
  if [ -n "$ENTITY_PICTURE" ]; then
    # Download the snapshot
    curl -s -H "Authorization: Bearer $TOKEN" \
      "$HA_URL$ENTITY_PICTURE" -o "$OUTPUT_FILE" 2>/dev/null
    
    if [ -f "$OUTPUT_FILE" ] && [ -s "$OUTPUT_FILE" ]; then
      echo "✓ $CAMERA_NAME: OK"
      ((SUCCESS++))
    else
      echo "✗ $CAMERA_NAME: Failed to download"
      ((FAILED++))
    fi
  else
    # Alternative: use camera proxy endpoint
    curl -s -H "Authorization: Bearer $TOKEN" \
      "$HA_URL/api/camera_proxy/$CAMERA?token=$TOKEN" -o "$OUTPUT_FILE" 2>/dev/null
    
    if [ -f "$OUTPUT_FILE" ] && [ -s "$OUTPUT_FILE" ]; then
      echo "✓ $CAMERA_NAME: OK"
      ((SUCCESS++))
    else
      echo "✗ $CAMERA_NAME: Failed"
      ((FAILED++))
    fi
  fi
done

echo ""
echo "=== Summary ==="
echo "Success: $SUCCESS"
echo "Failed: $FAILED"
echo "Total: ${#CAMERAS[@]}"
echo "Files saved to: $OUTPUT_DIR"

# List files
ls -la "$OUTPUT_DIR"

exit 0
