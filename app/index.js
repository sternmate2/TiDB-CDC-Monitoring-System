const { Kafka } = require('kafkajs');
const promClient = require('prom-client');
const winston = require('winston');
const express = require('express');

// Configuration from environment variables
const config = {
    kafka: {
        brokers: (process.env.KAFKA_BROKERS || 'kafka:9092').split(','),
        topic: process.env.KAFKA_TOPIC || 'tidb_cdc',
        groupId: process.env.KAFKA_GROUP_ID || 'cdc-consumer-group',
    },
    metrics: {
        port: parseInt(process.env.METRICS_PORT || '9090', 10),
    },
    log: {
        level: process.env.LOG_LEVEL || 'info',
    },
};

// Winston Logger Configuration
const logger = winston.createLogger({
    level: config.log.level,
    format: winston.format.combine(
        winston.format.timestamp(),
        winston.format.errors({ stack: true }),
        winston.format.json()
    ),
    defaultMeta: { service: 'cdc-consumer' },
    transports: [
        new winston.transports.Console({
            format: winston.format.combine(
                winston.format.colorize(),
                winston.format.simple()
            ),
        }),
    ],
});

// Prometheus Metrics Setup
const register = new promClient.Registry();

// Add default metrics
promClient.collectDefaultMetrics({ register });

// Custom counter for database operations
const dbOperationsCounter = new promClient.Counter({
    name: 'db_operations_total',
    help: 'Total number of database operations',
    labelNames: ['table', 'operation'],
    registers: [register],
});

// Custom gauge for messages processed
const messagesProcessedGauge = new promClient.Gauge({
    name: 'cdc_messages_processed_total',
    help: 'Total number of CDC messages processed',
    registers: [register],
});

// Custom histogram for message processing time
const messageProcessingDuration = new promClient.Histogram({
    name: 'cdc_message_processing_duration_seconds',
    help: 'Duration of CDC message processing',
    labelNames: ['table', 'operation'],
    registers: [register],
});

// Kafka Consumer Setup
const kafka = new Kafka({
    clientId: 'tidb-cdc-consumer',
    brokers: config.kafka.brokers,
    retry: {
        initialRetryTime: 300,
        retries: 10,
    },
});

const consumer = kafka.consumer({
    groupId: config.kafka.groupId,
    sessionTimeout: 30000,
    heartbeatInterval: 3000,
});

// Express App for Metrics and Health
const app = express();

app.get('/metrics', async (req, res) => {
    res.set('Content-Type', register.contentType);
    res.end(await register.metrics());
});

app.get('/health', (req, res) => {
    res.status(200).json({ status: 'healthy', uptime: process.uptime() });
});

// Process CDC Message - Updated for Canal-JSON format
function processCDCMessage(message) {
    const end = messageProcessingDuration.startTimer();

    try {
        const value = JSON.parse(message.value.toString());

        // Canal-JSON format from TiCDC
        // Structure: { id, database, table, pkNames, isDdl, type, es, ts, sql, sqlType, mysqlType, data, old }
        const tableName = value.table || 'unknown';
        const operation = (value.type || 'unknown').toLowerCase(); // INSERT, UPDATE, DELETE
        const database = value.database || 'unknown';
        const isDdl = value.isDdl || false;

        // Skip DDL events (CREATE TABLE, ALTER TABLE, etc.)
        if (isDdl) {
            logger.debug('Skipping DDL event', {
                database: database,
                table: tableName,
                sql: value.sql,
            });
            end();
            return true;
        }

        // Extract relevant data based on operation type
        let rowData = null;
        let oldData = null;

        if (operation === 'insert' || operation === 'update') {
            rowData = value.data && value.data.length > 0 ? value.data[0] : null;
        }

        if (operation === 'update') {
            oldData = value.old && value.old.length > 0 ? value.old[0] : null;
        }

        if (operation === 'delete') {
            rowData = value.data && value.data.length > 0 ? value.data[0] : null;
        }

        // Log the CDC event with full context
        logger.info('CDC Event Received', {
            timestamp: new Date().toISOString(),
            database: database,
            table: tableName,
            operation: operation,
            isDdl: isDdl,
            pkNames: value.pkNames,
            eventTime: value.es,
            processTime: value.ts,
            key: message.key?.toString(),
            partition: message.partition,
            offset: message.offset,
            newData: rowData,
            oldData: oldData,
        });

        // Increment Prometheus counter with table and operation labels
        dbOperationsCounter.inc({
            table: tableName,
            operation: operation
        });

        // Update messages processed gauge
        messagesProcessedGauge.inc();

        // Record processing duration
        end({ table: tableName, operation: operation });

        return true;
    } catch (error) {
        logger.error('Error processing CDC message', {
            error: error.message,
            stack: error.stack,
            rawMessage: message.value?.toString().substring(0, 500), // Log first 500 chars
        });
        end();
        return false;
    }
}

// Main Consumer Logic
async function runConsumer() {
    try {
        // Connect to Kafka
        await consumer.connect();
        logger.info('Connected to Kafka', { brokers: config.kafka.brokers });

        // Subscribe to topic
        await consumer.subscribe({
            topic: config.kafka.topic,
            fromBeginning: true
        });
        logger.info('Subscribed to topic', { topic: config.kafka.topic });

        // Start consuming messages
        await consumer.run({
            eachMessage: async ({ topic, partition, message }) => {
                processCDCMessage(message);
            },
        });

    } catch (error) {
        logger.error('Fatal error in consumer', {
            error: error.message,
            stack: error.stack,
        });
        process.exit(1);
    }
}

// Graceful Shutdown
async function shutdown() {
    logger.info('Shutting down gracefully...');

    try {
        await consumer.disconnect();
        logger.info('Kafka consumer disconnected');
        process.exit(0);
    } catch (error) {
        logger.error('Error during shutdown', { error: error.message });
        process.exit(1);
    }
}

process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);

// Start the application
(async () => {
    // Start Express server for metrics
    app.listen(config.metrics.port, () => {
        logger.info('Metrics server started', { port: config.metrics.port });
    });

    // Start Kafka consumer
    await runConsumer();
})();