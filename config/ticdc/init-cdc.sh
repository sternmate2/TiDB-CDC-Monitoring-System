#!/bin/sh

# TiCDC Initialization Script
# This script creates a CDC changefeed to capture database changes and send them to Kafka

set -e

echo "=== TiCDC Initialization Script ==="
echo "Waiting for TiCDC to be ready..."

# Configuration
TICDC_HOST="ticdc:8301"
KAFKA_BROKER="kafka:9092"
KAFKA_TOPIC="tidb_cdc"
CHANGEFEED_ID="tidb-to-kafka-changefeed"
MAX_RETRIES=30
RETRY_DELAY=5

# Function to check if TiCDC is healthy
check_ticdc_health() {
    curl -sf "http://${TICDC_HOST}/status" > /dev/null 2>&1
    return $?
}

# Function to check if Kafka is ready
check_kafka_health() {
    nc -z kafka 9092 > /dev/null 2>&1
    return $?
}

# Wait for TiCDC to be ready
echo "Checking TiCDC health..."
retry_count=0
while [ $retry_count -lt $MAX_RETRIES ]; do
    if check_ticdc_health; then
        echo "✓ TiCDC is healthy"
        break
    fi
    retry_count=$((retry_count + 1))
    echo "Waiting for TiCDC... (Attempt $retry_count/$MAX_RETRIES)"
    sleep $RETRY_DELAY
done

if [ $retry_count -eq $MAX_RETRIES ]; then
    echo "✗ TiCDC failed to become healthy"
    exit 1
fi

# Wait for Kafka to be ready
echo "Checking Kafka availability..."
retry_count=0
while [ $retry_count -lt $MAX_RETRIES ]; do
    if check_kafka_health; then
        echo "✓ Kafka is available"
        break
    fi
    retry_count=$((retry_count + 1))
    echo "Waiting for Kafka... (Attempt $retry_count/$MAX_RETRIES)"
    sleep $RETRY_DELAY
done

if [ $retry_count -eq $MAX_RETRIES ]; then
    echo "✗ Kafka failed to become available"
    exit 1
fi

# Additional wait to ensure TiDB cluster is stable
echo "Waiting for TiDB cluster to stabilize..."
sleep 10

# Check if changefeed already exists
echo "Checking for existing changefeed..."
EXISTING_CHANGEFEED=$(curl -sf "http://${TICDC_HOST}/api/v2/changefeeds/${CHANGEFEED_ID}" 2>/dev/null || echo "")

if [ -n "$EXISTING_CHANGEFEED" ]; then
    echo "Changefeed '${CHANGEFEED_ID}' already exists"
    echo "Checking changefeed status..."
    
    # Get changefeed state
    STATE=$(echo "$EXISTING_CHANGEFEED" | grep -o '"state":"[^"]*"' | cut -d'"' -f4 || echo "unknown")
    echo "Current state: $STATE"
    
    if [ "$STATE" = "normal" ] || [ "$STATE" = "running" ]; then
        echo "✓ Changefeed is already running"
        exit 0
    else
        echo "Changefeed exists but not running. Attempting to resume..."
        
        # Try to resume the changefeed
        RESUME_RESPONSE=$(curl -sf -X POST "http://${TICDC_HOST}/api/v2/changefeeds/${CHANGEFEED_ID}/resume" 2>/dev/null || echo "")
        
        if [ -n "$RESUME_RESPONSE" ]; then
            echo "✓ Changefeed resumed successfully"
            exit 0
        else
            echo "Failed to resume changefeed. Will recreate..."
            # Delete the existing changefeed
            curl -sf -X DELETE "http://${TICDC_HOST}/api/v2/changefeeds/${CHANGEFEED_ID}" 2>/dev/null || true
            sleep 5
        fi
    fi
fi

# Create the changefeed
echo "Creating new changefeed '${CHANGEFEED_ID}'..."

# Changefeed configuration
# Note: We're capturing all tables from test_db database
CHANGEFEED_CONFIG=$(cat <<EOF
{
  "changefeed_id": "${CHANGEFEED_ID}",
  "sink_uri": "kafka://${KAFKA_BROKER}/${KAFKA_TOPIC}?protocol=canal-json&enable-tidb-extension=true&max-message-bytes=1048576",
  "config": {
    "filter": {
      "rules": ["test_db.*"]
    },
    "sink": {
      "protocol": "canal-json",
      "dispatchers": [
        {
          "matcher": ["test_db.*"],
          "partition": "table",
          "topic": "${KAFKA_TOPIC}"
        }
      ]
    }
  }
}
EOF
)

# Create the changefeed using TiCDC API
echo "Sending changefeed configuration..."
CREATE_RESPONSE=$(curl -sf -X POST \
    -H "Content-Type: application/json" \
    -d "$CHANGEFEED_CONFIG" \
    "http://${TICDC_HOST}/api/v2/changefeeds" 2>&1)

if [ $? -eq 0 ]; then
    echo "✓ Changefeed created successfully"
    echo "Response: $CREATE_RESPONSE"
    
    # Wait a bit for changefeed to initialize
    sleep 5
    
    # Verify changefeed is running
    echo "Verifying changefeed status..."
    STATUS_RESPONSE=$(curl -sf "http://${TICDC_HOST}/api/v2/changefeeds/${CHANGEFEED_ID}" 2>/dev/null || echo "")
    
    if [ -n "$STATUS_RESPONSE" ]; then
        STATE=$(echo "$STATUS_RESPONSE" | grep -o '"state":"[^"]*"' | cut -d'"' -f4 || echo "unknown")
        echo "Changefeed state: $STATE"
        
        if [ "$STATE" = "normal" ] || [ "$STATE" = "running" ]; then
            echo "✓ Changefeed is running successfully"
            echo ""
            echo "=== Configuration Summary ==="
            echo "Changefeed ID: ${CHANGEFEED_ID}"
            echo "Source Database: test_db.*"
            echo "Kafka Broker: ${KAFKA_BROKER}"
            echo "Kafka Topic: ${KAFKA_TOPIC}"
            echo "Protocol: canal-json"
            echo "=============================="
            exit 0
        else
            echo "⚠ Changefeed created but state is: $STATE"
            exit 1
        fi
    else
        echo "⚠ Could not verify changefeed status"
        exit 1
    fi
else
    echo "✗ Failed to create changefeed"
    echo "Error: $CREATE_RESPONSE"
    exit 1
fi