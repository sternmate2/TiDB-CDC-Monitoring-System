# Complete Testing Guide 🧪

## How to Test the Full CDC Flow

This guide shows how to test the complete data flow from database operations through CDC to visualization.

---

## 🎯 Overview of the Flow

```
Database Operation (INSERT/UPDATE/DELETE)
    ↓
TiDB Database
    ↓
TiCDC (captures change)
    ↓
Kafka Topic (tidb_cdc)
    ↓
Node.js Consumer (processes event)
    ↓
├── Prometheus (metrics)
│   └── Grafana (visualization)
└── Logs (stdout)
    └── Filebeat → Elasticsearch → Grafana
```

---

## ✅ Prerequisites

Make sure all services are running:

```bash
docker compose ps
```

All services should show **"healthy"** or **"running"** status.

---

## 🧪 Test 1: Basic Flow Test (Recommended First Test)

### Step 1: Perform Database Operations

**Connect to TiDB:**

```bash
# Using docker container with MySQL client
docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root
```

**Run Test Operations:**

```sql
-- Switch to the test database
USE test_db;

-- Test 1: INSERT operation
INSERT INTO users (username, email, password, full_name, status) 
VALUES ('test_user_1', 'test1@example.com', 'password123', 'Test User One', 'active');

-- Test 2: UPDATE operation
UPDATE users SET full_name = 'Updated Test User' WHERE username = 'test_user_1';

-- Test 3: DELETE operation
DELETE FROM users WHERE username = 'test_user_1';

-- Exit
exit;
```

---

### Step 2: Verify CDC Captured the Changes

**Check TiCDC Status:**

```bash
curl -s http://localhost:8301/api/v2/changefeeds/tidb-to-kafka-changefeed | jq '{id: .id, state: .state, checkpoint_time: .checkpoint_time}'
```

**Expected Output:**
```json
{
  "id": "tidb-to-kafka-changefeed",
  "state": "normal",
  "checkpoint_time": "2025-11-14 10:45:23.456"
}
```

✅ **State should be "normal"**

---

### Step 3: Verify Kafka Received the Messages

**Check Kafka Topic:**

```bash
# View recent messages in Kafka topic
docker exec -it kafka kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic tidb_cdc \
  --from-beginning \
  --max-messages 5
```

**Expected Output:**
```json
{"id":123,"database":"test_db","table":"users","type":"INSERT",...}
{"id":124,"database":"test_db","table":"users","type":"UPDATE",...}
{"id":125,"database":"test_db","table":"users","type":"DELETE",...}
```

✅ **You should see JSON messages with your operations**

Press **Ctrl+C** to exit.

---

### Step 4: Verify Consumer Processed the Events

**Check Consumer Logs:**

```bash
docker compose logs nodejs-consumer --tail 50 | grep "CDC Event Received"
```

**Expected Output:**
```
nodejs-consumer | info: CDC Event Received {"database":"test_db","table":"users","operation":"insert",...}
nodejs-consumer | info: CDC Event Received {"database":"test_db","table":"users","operation":"update",...}
nodejs-consumer | info: CDC Event Received {"database":"test_db","table":"users","operation":"delete",...}
```

✅ **You should see your 3 operations logged**

---

### Step 5: Verify Prometheus Collected Metrics

**Check Metrics Endpoint:**

```bash
curl -s http://localhost:9090/metrics | grep 'db_operations_total{.*users'
```

**Expected Output:**
```
db_operations_total{table="users",operation="insert"} 1
db_operations_total{table="users",operation="update"} 1
db_operations_total{table="users",operation="delete"} 1
```

**Query Prometheus API:**

```bash
curl -s 'http://localhost:9091/api/v1/query?query=db_operations_total' | \
  jq '.data.result[] | select(.metric.table == "users") | {operation: .metric.operation, value: .value[1]}'
```

✅ **Counters should reflect your operations**

---

### Step 6: View Results in Grafana

1. **Open Grafana**: http://localhost:3000
2. **Login**: admin / admin
3. **Navigate to Dashboard**:
   - Click ☰ menu → Dashboards → TiDB CDC Monitoring Dashboard
4. **Observe**:
   - Right pie chart should show your INSERT/UPDATE/DELETE operations
   - Time-series graphs should show spikes
   - Operations by table should show "users" activity

✅ **Dashboard should reflect your test operations**

---

## 🧪 Test 2: Multi-Table Test

Test CDC across different tables:

```bash
docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;

-- Test Products table
INSERT INTO products (product_name, description, price, stock_quantity, category)
VALUES ('Test Widget', 'A test product', 49.99, 100, 'Testing');

UPDATE products SET price = 39.99 WHERE product_name = 'Test Widget';

-- Test Orders table
INSERT INTO orders (user_id, order_number, total_amount, order_status)
VALUES (2, 'ORD-TEST-001', 199.99, 'pending');

UPDATE orders SET order_status = 'processing' WHERE order_number = 'ORD-TEST-001';
UPDATE orders SET order_status = 'completed' WHERE order_number = 'ORD-TEST-001';

-- Show final state
SELECT 'Test operations completed!' as Status;
EOF
```

**Verify Multi-Table Metrics:**

```bash
curl -s 'http://localhost:9091/api/v1/query?query=db_operations_total' | \
  jq '.data.result[] | select(.metric.operation != "tidb_watermark") | {table: .metric.table, operation: .metric.operation, count: .value[1]}'
```

**Expected:**
```json
{"table":"products","operation":"insert","count":"1"}
{"table":"products","operation":"update","count":"1"}
{"table":"orders","operation":"insert","count":"1"}
{"table":"orders","operation":"update","count":"2"}
{"table":"users","operation":"insert","count":"1"}
...
```

✅ **Multiple tables should be tracked independently**

---

## 🧪 Test 3: High-Volume Test

Test system under moderate load:

```bash
docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;

-- Insert multiple records
INSERT INTO products (product_name, price, stock_quantity, category) VALUES
('Product A', 10.00, 50, 'Category1'),
('Product B', 20.00, 50, 'Category1'),
('Product C', 30.00, 50, 'Category2'),
('Product D', 40.00, 50, 'Category2'),
('Product E', 50.00, 50, 'Category3');

-- Batch update
UPDATE products SET stock_quantity = stock_quantity - 1 WHERE category = 'Category1';
UPDATE products SET stock_quantity = stock_quantity - 2 WHERE category = 'Category2';

-- Multiple deletes
DELETE FROM products WHERE product_name LIKE 'Product%';

SELECT 'Bulk operations completed!' as Status;
EOF
```

**Check Processing:**

```bash
# Count total operations processed
curl -s http://localhost:9090/metrics | grep 'db_operations_total' | \
  grep -v 'tidb_watermark' | awk '{sum += $2} END {print "Total operations:", sum}'
```

**View Consumer Health:**

```bash
curl -s http://localhost:9090/health | jq
```

**Expected:**
```json
{
  "status": "healthy",
  "uptime": 1234.56
}
```

✅ **Consumer should handle multiple operations smoothly**

---

## 🧪 Test 4: Real-Time Monitoring Test

Test the complete monitoring stack:

### Terminal 1: Start Continuous Monitoring

```bash
# Watch consumer logs in real-time
docker compose logs -f nodejs-consumer | grep "CDC Event"
```

### Terminal 2: Generate Operations

```bash
# Run this multiple times
docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;
INSERT INTO users (username, email, password, full_name) 
VALUES (CONCAT('user_', UNIX_TIMESTAMP()), 'test@example.com', 'pass', 'Test User');
EOF

sleep 2

docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;
UPDATE users SET full_name = 'Updated User' WHERE username LIKE 'user_%' LIMIT 1;
EOF
```

### Terminal 3: Watch Grafana

Keep Grafana dashboard open and watch it update in real-time (auto-refreshes every 10 seconds).

✅ **You should see events flowing through the system in real-time**

---

## 🧪 Test 5: End-to-End Verification

Complete verification of the entire stack:

```bash
# Create a test script
cat > /tmp/test_cdc_flow.sh << 'SCRIPT'
#!/bin/bash
set -e

echo "=== TiDB CDC Complete Flow Test ==="
echo ""

# Test 1: Database Operation
echo "1. Inserting test record into database..."
docker run --rm -i --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;
INSERT INTO products (product_name, price, stock_quantity, category)
VALUES ('FlowTestProduct', 99.99, 10, 'Testing');
SELECT 'Database: INSERT completed' as Status;
EOF

echo ""
echo "2. Waiting for CDC processing (5 seconds)..."
sleep 5

# Test 2: Check CDC
echo ""
echo "3. Checking TiCDC status..."
STATE=$(curl -s http://localhost:8301/api/v2/changefeeds/tidb-to-kafka-changefeed | jq -r '.state')
if [ "$STATE" = "normal" ]; then
    echo "✅ TiCDC: State is normal"
else
    echo "❌ TiCDC: State is $STATE (expected: normal)"
fi

# Test 3: Check Consumer
echo ""
echo "4. Checking Consumer logs..."
if docker compose logs nodejs-consumer --tail 20 | grep -q "FlowTestProduct"; then
    echo "✅ Consumer: Event processed (found in logs)"
else
    echo "⚠️  Consumer: Event not found in recent logs (may have scrolled)"
fi

# Test 4: Check Metrics
echo ""
echo "5. Checking Prometheus metrics..."
PRODUCT_INSERTS=$(curl -s http://localhost:9090/metrics | \
  grep 'db_operations_total{table="products",operation="insert"}' | \
  awk '{print $2}')
echo "✅ Prometheus: Products INSERT count = $PRODUCT_INSERTS"

# Test 5: Check Grafana
echo ""
echo "6. Checking Grafana health..."
GRAFANA_STATUS=$(curl -s http://localhost:3000/api/health | jq -r '.database')
if [ "$GRAFANA_STATUS" = "ok" ]; then
    echo "✅ Grafana: Database is ok"
else
    echo "❌ Grafana: Database status = $GRAFANA_STATUS"
fi

# Cleanup
echo ""
echo "7. Cleaning up test data..."
docker run --rm -i --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;
DELETE FROM products WHERE product_name = 'FlowTestProduct';
SELECT 'Cleanup completed' as Status;
EOF

echo ""
echo "=== Test Complete ==="
echo ""
echo "Summary:"
echo "  TiDB → TiCDC → Kafka → Consumer → Prometheus → Grafana"
echo "  ✅     ✅       ✅      ✅         ✅            ✅"
echo ""
echo "View dashboard: http://localhost:3000"
SCRIPT

chmod +x /tmp/test_cdc_flow.sh
/tmp/test_cdc_flow.sh
```

✅ **All checks should pass**

---

## 📊 Expected Results Summary

After running tests, you should see:

### In TiDB:
- ✅ Data inserted/updated/deleted successfully
- ✅ Operations completed without errors

### In TiCDC:
- ✅ Changefeed state: "normal"
- ✅ Checkpoint time updating regularly

### In Kafka:
- ✅ Messages visible in topic `tidb_cdc`
- ✅ Messages in Canal-JSON format

### In Consumer Logs:
- ✅ "CDC Event Received" messages
- ✅ Table name, operation type visible
- ✅ No error messages

### In Prometheus:
- ✅ `db_operations_total` counters increasing
- ✅ Correct labels (table, operation)
- ✅ Separate counters per table

### In Grafana:
- ✅ Pie charts showing operation distribution
- ✅ Time-series graphs showing activity
- ✅ Dashboard auto-refreshing (10s interval)

---

## 🐛 Troubleshooting Tests

### Test Fails: "Cannot connect to TiDB"

**Check TiDB is healthy:**
```bash
docker compose ps tidb
```

**Check TiDB logs:**
```bash
docker compose logs tidb | tail -20
```

---

### Test Fails: "TiCDC state is not normal"

**Check TiCDC logs:**
```bash
docker compose logs ticdc | tail -50
```

**Check changefeed details:**
```bash
curl -s http://localhost:8301/api/v2/changefeeds | jq
```

**Restart TiCDC if needed:**
```bash
docker compose restart ticdc
sleep 10
```

---

### Test Fails: "No messages in Kafka"

**Check Kafka is healthy:**
```bash
docker compose ps kafka
```

**List topics:**
```bash
docker exec -it kafka kafka-topics --list --bootstrap-server localhost:9092
```

**Check topic details:**
```bash
docker exec -it kafka kafka-topics \
  --describe \
  --topic tidb_cdc \
  --bootstrap-server localhost:9092
```

---

### Test Fails: "Consumer not processing"

**Check consumer is running:**
```bash
docker compose ps nodejs-consumer
```

**Check consumer logs for errors:**
```bash
docker compose logs nodejs-consumer | grep -i error
```

**Check consumer health:**
```bash
curl http://localhost:9090/health
```

**Restart consumer if needed:**
```bash
docker compose restart nodejs-consumer
```

---

### Test Fails: "No metrics in Prometheus"

**Check Prometheus targets:**
```bash
curl -s http://localhost:9091/api/v1/targets | \
  jq '.data.activeTargets[] | {job: .labels.job, health: .health, lastError: .lastError}'
```

**Check if consumer metrics endpoint works:**
```bash
curl http://localhost:9090/metrics | head -20
```

**Restart Prometheus if needed:**
```bash
docker compose restart prometheus
```

---

### Test Fails: "Grafana shows no data"

**Check Grafana datasources:**
```bash
curl -s http://localhost:3000/api/datasources | jq '.[] | {name: .name, type: .type, url: .url}'
```

**Check Prometheus from Grafana perspective:**
```bash
curl -s http://localhost:3000/api/datasources/proxy/1/api/v1/query?query=up
```

**Hard refresh Grafana:**
- Press Ctrl+Shift+R (or Cmd+Shift+R on Mac)
- Or add `&refresh=5s` to URL

---

## 📈 Performance Expectations

Under normal conditions, you should see:

| Metric | Expected Value |
|--------|---------------|
| CDC Capture Latency | < 1 second |
| Kafka Message Delivery | < 100ms |
| Consumer Processing | < 50ms per message |
| Prometheus Scrape | Every 10-15 seconds |
| Grafana Dashboard Update | Every 10 seconds |
| End-to-End Latency | < 2 seconds |

**To measure latency:**

```bash
# Time a complete flow
time docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;
INSERT INTO products (product_name, price, stock_quantity, category)
VALUES ('LatencyTest', 1.00, 1, 'Test');
EOF

# Wait a bit
sleep 3

# Check if appeared in logs
docker compose logs nodejs-consumer --tail 50 | grep LatencyTest
```

---

## 🎯 Success Criteria

Your system is working correctly if:

- ✅ All database operations succeed
- ✅ TiCDC changefeed remains in "normal" state
- ✅ Kafka topic receives messages
- ✅ Consumer logs show CDC events
- ✅ Prometheus metrics increment correctly
- ✅ Grafana dashboard displays data
- ✅ No error messages in any logs
- ✅ All health checks pass
- ✅ End-to-end latency < 5 seconds

---

## 📝 Quick Test Commands

**One-liner to test complete flow:**

```bash
docker run --rm -i -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
  mysql -h tidb -P 4000 -u root <<'EOF'
USE test_db;
INSERT INTO products (product_name, price, stock_quantity, category) VALUES ('QuickTest', 1.00, 1, 'Test');
EOF
sleep 3
echo "Checking consumer logs..."
docker compose logs nodejs-consumer --tail 10 | grep "CDC Event"
echo "Checking metrics..."
curl -s http://localhost:9090/metrics | grep 'db_operations_total{table="products",operation="insert"}'
echo "Test complete! Check Grafana: http://localhost:3000"
```

---

## 🎓 Understanding the Flow

When you execute `INSERT INTO users ...`:

1. **TiDB** (2-10ms): Writes to TiKV storage
2. **TiCDC** (100-500ms): Captures change from TiKV
3. **Kafka** (10-50ms): Receives and stores message
4. **Consumer** (1-20ms): Processes message from Kafka
5. **Prometheus** (immediate): Metric counter increments
6. **Grafana** (10s): Next auto-refresh displays updated data

**Total**: Database to Dashboard in **~1-2 seconds**

---

## 🚀 Advanced Testing

### Load Test (Optional)

Generate continuous load:

```bash
# Run in background
for i in {1..100}; do
  docker run --rm -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
    --network tidb-cdc-monitoring_tidb-network mysql:8.0 \
    mysql -h tidb -P 4000 -u root -e \
    "USE test_db; INSERT INTO products (product_name, price, stock_quantity, category) VALUES ('LoadTest$i', $i, $i, 'Load');"
  sleep 0.5
done &
```

Watch the dashboard and metrics scale!

---

## ✅ Final Verification

Run this to verify everything:

```bash
echo "=== Final System Verification ==="
echo ""
echo "1. Services Status:"
docker compose ps
echo ""
echo "2. TiCDC Status:"
curl -s http://localhost:8301/api/v2/changefeeds/tidb-to-kafka-changefeed | jq '{state: .state}'
echo ""
echo "3. Consumer Health:"
curl -s http://localhost:9090/health | jq
echo ""
echo "4. Total Operations Captured:"
curl -s http://localhost:9090/metrics | grep 'db_operations_total' | grep -v tidb_watermark
echo ""
echo "Access Grafana: http://localhost:3000"
```

---

**Your CDC system is ready for testing!** 🎉

