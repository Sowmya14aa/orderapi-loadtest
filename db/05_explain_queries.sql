-- ============================================================
-- Inspect How MySQL Executes Our Exact API Search Query
-- ============================================================
-- Key columns to compare BEFORE vs. AFTER:
--   * type  : ALL (full scan = slow) -> ref (index lookup = fast)
--   * key   : NULL                   -> idx_orders_email_status_created
--   * rows  : ~10000                 -> ~4
--   * Extra : Using where; Using filesort -> Using index condition (no filesort!)

USE orderapi_db;

SELECT '=== ACTIVE INDEXES ===' AS section;
SHOW INDEX FROM orders;

SELECT '=== EXPLAIN (ESTIMATED PLAN) ===' AS section;
EXPLAIN
SELECT id, order_number, customer_name, customer_email, status,
       category, city, payment_method, total_amount, notes, created_at
FROM orders
WHERE customer_email = 'customer_042@shopmail.test'
  AND status = 'DELIVERED'
ORDER BY created_at DESC
LIMIT 20;

SELECT '=== EXPLAIN ANALYZE (ACTUAL EXECUTION TIME) ===' AS section;
EXPLAIN ANALYZE
SELECT id, order_number, customer_name, customer_email, status,
       category, city, payment_method, total_amount, notes, created_at
FROM orders
WHERE customer_email = 'customer_042@shopmail.test'
  AND status = 'DELIVERED'
ORDER BY created_at DESC
LIMIT 20;
