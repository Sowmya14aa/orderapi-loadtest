-- ============================================================
-- Step 2: Seed 10,000 Realistic Fake Orders (Deterministic)
-- ============================================================
-- Uses a MySQL 8 recursive CTE so seeding runs in ~1 second
-- without needing any external script or CSV import.
--
-- Distribution:
--   * 500 customers (customer_001@shopmail.test .. customer_500@shopmail.test)
--   * 20 orders per customer (500 x 20 = 10,000 total orders)
--   * 5 statuses (PENDING, PROCESSING, SHIPPED, DELIVERED, CANCELLED)
--   * Each customer has exactly 4 orders in every status

USE orderapi_db;

TRUNCATE TABLE orders;

SET SESSION cte_max_recursion_depth = 10000;

INSERT INTO orders (
    order_number,
    customer_name,
    customer_email,
    status,
    category,
    city,
    payment_method,
    total_amount,
    notes,
    created_at
)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 10000
)
SELECT
    CONCAT('ORD-', LPAD(n, 5, '0')) AS order_number,
    CONCAT(
        ELT(((n - 1) % 10) + 1,
            'Aarav', 'Diya', 'Rohan', 'Ananya', 'Karthik',
            'Meera', 'Vikram', 'Sneha', 'Arjun', 'Priya'),
        ' ',
        ELT(((((n - 1) % 500) DIV 10) % 10) + 1,
            'Sharma', 'Reddy', 'Nair', 'Patel', 'Iyer',
            'Verma', 'Kulkarni', 'Gupta', 'Menon', 'Rao')
    ) AS customer_name,
    CONCAT('customer_', LPAD(((n - 1) % 500) + 1, 3, '0'), '@shopmail.test') AS customer_email,
    ELT((((n - 1) DIV 500) % 5) + 1,
        'PENDING', 'PROCESSING', 'SHIPPED', 'DELIVERED', 'CANCELLED') AS status,
    ELT(((n * 7) % 8) + 1,
        'Electronics', 'Books', 'Fashion', 'Home',
        'Sports', 'Beauty', 'Toys', 'Grocery') AS category,
    ELT(((n * 3) % 10) + 1,
        'Bengaluru', 'Hyderabad', 'Chennai', 'Mumbai', 'Pune',
        'Delhi', 'Kolkata', 'Kochi', 'Ahmedabad', 'Jaipur') AS city,
    ELT(((n * 5) % 4) + 1,
        'UPI', 'CARD', 'NET_BANKING', 'COD') AS payment_method,
    ROUND(149.00 + ((n * 173) % 18500) + (((n * 13) % 100) / 100), 2) AS total_amount,
    CONCAT(
        'Standard order packaging verified at warehouse hub #',
        ((n % 12) + 1),
        '. Customer preference: call before delivery and leave at security gate if unavailable. Ref=',
        LPAD(n * 37, 8, '0')
    ) AS notes,
    DATE_SUB('2026-12-30 12:00:00', INTERVAL ((n * 37) % 525600) MINUTE) AS created_at
FROM seq;

-- Refresh table statistics so MySQL's query planner has accurate row estimates
ANALYZE TABLE orders;

-- Quick sanity check: should show 10000
SELECT COUNT(*) AS total_orders FROM orders;
