-- ============================================================
-- Step 3: Add ONE Simple Composite Index (AFTER Optimization)
-- ============================================================
-- Analogy: Adding a Table of Contents to a 10,000-page book.
--
-- Our API query is:
--   WHERE customer_email = ? AND status = ?
--   ORDER BY created_at DESC
--   LIMIT 20
--
-- Column order matters (Leftmost Prefix Rule):
--   1. customer_email  -> equality filter (most selective: 500 values)
--   2. status          -> equality filter (5 values)
--   3. created_at DESC -> already sorted newest-first (avoids filesort!)

USE orderapi_db;

CREATE INDEX idx_orders_email_status_created
ON orders (customer_email, status, created_at DESC);

-- Refresh table statistics so MySQL immediately uses the new index
ANALYZE TABLE orders;

SHOW INDEX FROM orders;
