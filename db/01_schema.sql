-- ============================================================
-- Step 1: Create Database & Orders Table (NO Search Index Yet)
-- ============================================================
-- This is our "BEFORE optimization" state.
-- Only PRIMARY KEY (id) and UNIQUE (order_number) exist.
-- There is NO index on (customer_email, status, created_at),
-- so searching by email + status forces a FULL TABLE SCAN.

CREATE DATABASE IF NOT EXISTS orderapi_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE orderapi_db;

DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    id             BIGINT AUTO_INCREMENT PRIMARY KEY,
    order_number   VARCHAR(20)    NOT NULL,
    customer_name  VARCHAR(100)   NOT NULL,
    customer_email VARCHAR(120)   NOT NULL,
    status         VARCHAR(20)    NOT NULL,
    category       VARCHAR(40)    NOT NULL,
    city           VARCHAR(50)    NOT NULL,
    payment_method VARCHAR(20)    NOT NULL,
    total_amount   DECIMAL(10, 2) NOT NULL,
    -- Realistic delivery note so row size matches a real e-commerce table
    notes          VARCHAR(255)   NOT NULL,
    created_at     DATETIME       NOT NULL,

    UNIQUE KEY uk_order_number (order_number)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
