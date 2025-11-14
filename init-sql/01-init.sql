-- Create database
CREATE DATABASE IF NOT EXISTS test_db;
USE test_db;

-- Create users table with various columns including password
CREATE TABLE IF NOT EXISTS users (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(100) NOT NULL UNIQUE,
    email VARCHAR(255) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    full_name VARCHAR(255),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    status ENUM('active', 'inactive', 'suspended') DEFAULT 'active',
    INDEX idx_username (username),
    INDEX idx_email (email),
    INDEX idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

-- Create orders table for testing relationships
CREATE TABLE IF NOT EXISTS orders (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    user_id BIGINT NOT NULL,
    order_number VARCHAR(50) NOT NULL UNIQUE,
    total_amount DECIMAL(10, 2) NOT NULL,
    order_status ENUM('pending', 'processing', 'completed', 'cancelled') DEFAULT 'pending',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_user_id (user_id),
    INDEX idx_order_status (order_status),
    INDEX idx_created_at (created_at),
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

-- Create products table
CREATE TABLE IF NOT EXISTS products (
    id BIGINT PRIMARY KEY AUTO_INCREMENT,
    product_name VARCHAR(255) NOT NULL,
    description TEXT,
    price DECIMAL(10, 2) NOT NULL,
    stock_quantity INT DEFAULT 0,
    category VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_category (category),
    INDEX idx_price (price)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

-- Insert default user with password
INSERT INTO users (username, email, password, full_name, status) 
VALUES ('admin', 'admin@example.com', 'admin123', 'System Administrator', 'active')
ON DUPLICATE KEY UPDATE updated_at = CURRENT_TIMESTAMP;

-- Insert additional sample users
INSERT INTO users (username, email, password, full_name, status) VALUES
('john_doe', 'john@example.com', 'password123', 'John Doe', 'active'),
('jane_smith', 'jane@example.com', 'password123', 'Jane Smith', 'active'),
('bob_wilson', 'bob@example.com', 'password123', 'Bob Wilson', 'inactive')
ON DUPLICATE KEY UPDATE updated_at = CURRENT_TIMESTAMP;

-- Insert sample products
INSERT INTO products (product_name, description, price, stock_quantity, category) VALUES
('Laptop Pro', 'High-performance laptop', 1299.99, 50, 'Electronics'),
('Wireless Mouse', 'Ergonomic wireless mouse', 29.99, 200, 'Accessories'),
('USB-C Cable', 'Fast charging USB-C cable', 19.99, 500, 'Accessories'),
('Monitor 27inch', '4K UHD Monitor', 399.99, 75, 'Electronics'),
('Keyboard Mechanical', 'RGB Mechanical Keyboard', 89.99, 120, 'Accessories')
ON DUPLICATE KEY UPDATE updated_at = CURRENT_TIMESTAMP;

-- Insert sample orders
INSERT INTO orders (user_id, order_number, total_amount, order_status) VALUES
(2, 'ORD-2024-001', 1329.98, 'completed'),
(3, 'ORD-2024-002', 419.98, 'processing'),
(2, 'ORD-2024-003', 109.97, 'pending')
ON DUPLICATE KEY UPDATE updated_at = CURRENT_TIMESTAMP;

-- Display initialization results
SELECT '=== Database Initialization Complete ===' as Status;
SELECT 'Tables Created:' as Info;
SHOW TABLES;
SELECT '' as Separator;
SELECT 'Sample Data - Users:' as Info;
SELECT id, username, email, full_name, status FROM users;
SELECT '' as Separator;
SELECT 'Sample Data - Products (top 5):' as Info;
SELECT id, product_name, price, stock_quantity, category FROM products LIMIT 5;
SELECT '' as Separator;
SELECT 'Sample Data - Orders:' as Info;
SELECT id, user_id, order_number, total_amount, order_status FROM orders;