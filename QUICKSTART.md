# Quick Start Guide

## ⚡ Start the System

```bash
docker compose up
```

Wait 2-3 minutes for all services to become healthy.

## 🔗 Access Points

| Service | URL | Login |
|---------|-----|-------|
| **Grafana Dashboard** | http://localhost:3000 | admin / admin |
| **Prometheus** | http://localhost:9091 | - |
| **Elasticsearch** | http://localhost:9200 | - |
| **TiDB Database** | mysql -h 127.0.0.1 -P 4000 -u root | - |

## 🧪 Test the System

1. **Connect to TiDB:**
```bash
mysql -h 127.0.0.1 -P 4000 -u root
```

2. **Make some changes:**
```sql
USE test_db;

-- Insert
INSERT INTO users (username, email, password, full_name) 
VALUES ('demo_user', 'demo@test.com', 'pass123', 'Demo User');

-- Update
UPDATE users SET status = 'active' WHERE username = 'demo_user';

-- Delete
DELETE FROM users WHERE username = 'demo_user';
```

3. **View Results:**
   - Open Grafana: http://localhost:3000
   - Go to Dashboards → TiDB CDC Monitoring Dashboard
   - Watch the charts update in real-time!

## 🔍 Monitor the System

**Check all services are running:**
```bash
docker compose ps
```

**View real-time logs:**
```bash
# CDC Consumer (processes Kafka messages)
docker compose logs -f nodejs-consumer

# TiCDC (captures database changes)
docker compose logs -f ticdc

# All services
docker compose logs -f
```

**Check TiCDC status:**
```bash
curl http://localhost:8301/api/v2/changefeeds/tidb-to-kafka-changefeed
```

**Check Kafka messages:**
```bash
docker exec -it kafka kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic tidb_cdc \
  --from-beginning
```

**Check Prometheus metrics:**
```bash
curl http://localhost:9090/metrics | grep db_operations_total
```

## 🛑 Stop the System

**Stop (keep data):**
```bash
docker compose down
```

**Stop and remove all data:**
```bash
docker compose down -v
```

## 📊 What to Look For in Grafana

The dashboard shows:

1. **Pie Charts (Top)**: Distribution of operations (INSERT/UPDATE/DELETE)
   - Left: From Elasticsearch logs
   - Right: From Prometheus metrics

2. **CDC Events Table (Middle)**: Raw log of all database changes with:
   - Timestamp
   - Table name
   - Operation type
   - Event details

3. **Time Series (Bottom)**:
   - Operations rate per second
   - Operations by table over time

## 🎯 Assignment Checklist

- ✅ TiDB cluster running (PD, TiKV, TiDB)
- ✅ Database initialized with tables and sample data
- ✅ Apache Kafka message broker operational
- ✅ TiCDC capturing database changes
- ✅ CDC changefeed configured and active
- ✅ Node.js consumer processing Kafka messages
- ✅ Prometheus collecting metrics (with table and operation labels)
- ✅ Elasticsearch storing logs
- ✅ Filebeat shipping container logs
- ✅ Grafana dashboards auto-configured with:
  - Raw CDC events list (from Elasticsearch)
  - Pie chart of operations by type (from Prometheus)
- ✅ Everything runs with single command: `docker compose up`

## 🚨 Common Issues

**Containers not starting?**
```bash
# Check what's failing
docker compose ps

# View logs for specific service
docker compose logs <service-name>
```

**TiDB not accepting connections?**
```bash
# Wait a bit longer, then check
docker compose ps tidb

# Should show "healthy"
```

**No data in Grafana?**
- Make sure you've performed database operations (INSERT/UPDATE/DELETE)
- Check Node.js consumer is processing: `docker compose logs nodejs-consumer`
- Verify CDC is working: `curl http://localhost:8301/api/v2/changefeeds`

**Need to restart everything?**
```bash
docker compose down -v
docker compose up
```

