-- ============================================================
-- Helper: Drop the Composite Index (Reset to BEFORE State)
-- ============================================================
-- Run this anytime you want to re-run the unindexed baseline test.

USE orderapi_db;

DROP INDEX idx_orders_email_status_created ON orders;

ANALYZE TABLE orders;

SHOW INDEX FROM orders;
