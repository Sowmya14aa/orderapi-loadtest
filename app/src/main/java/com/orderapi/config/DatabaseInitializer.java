package com.orderapi.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Creates the `orders` table, adds the composite index, and seeds 10,000 fake orders
 * ONLY when `app.auto-seed=true` (used by the Render free-tier live demo).
 *
 * Local MySQL 8 benchmarks keep `app.auto-seed=false` and use the SQL scripts in db/.
 */
@Component
@ConditionalOnProperty(name = "app.auto-seed", havingValue = "true")
public class DatabaseInitializer implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(DatabaseInitializer.class);

    private final JdbcTemplate jdbcTemplate;

    public DatabaseInitializer(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    @Override
    public void run(ApplicationArguments args) {
        jdbcTemplate.execute("""
                CREATE TABLE IF NOT EXISTS orders (
                    id             BIGSERIAL PRIMARY KEY,
                    order_number   VARCHAR(20)    NOT NULL UNIQUE,
                    customer_name  VARCHAR(100)   NOT NULL,
                    customer_email VARCHAR(120)   NOT NULL,
                    status         VARCHAR(20)    NOT NULL,
                    category       VARCHAR(40)    NOT NULL,
                    city           VARCHAR(50)    NOT NULL,
                    payment_method VARCHAR(20)    NOT NULL,
                    total_amount   NUMERIC(10, 2) NOT NULL,
                    notes          VARCHAR(255)   NOT NULL,
                    created_at     TIMESTAMP      NOT NULL
                )
                """);

        jdbcTemplate.execute("""
                CREATE INDEX IF NOT EXISTS idx_orders_email_status_created
                ON orders (customer_email, status, created_at DESC)
                """);

        Long count = jdbcTemplate.queryForObject("SELECT COUNT(*) FROM orders", Long.class);
        if (count != null && count > 0) {
            log.info("Orders table already seeded with {} rows.", count);
            return;
        }

        log.info("Seeding 10,000 sample orders...");
        jdbcTemplate.execute("""
                INSERT INTO orders (
                    order_number, customer_name, customer_email, status,
                    category, city, payment_method, total_amount, notes, created_at
                )
                SELECT
                    'ORD-' || LPAD(n::text, 5, '0'),
                    (ARRAY['Aarav','Diya','Rohan','Ananya','Karthik','Meera','Vikram','Sneha','Arjun','Priya'])[((n - 1) % 10) + 1]
                        || ' ' ||
                    (ARRAY['Sharma','Reddy','Nair','Patel','Iyer','Verma','Kulkarni','Gupta','Menon','Rao'])[((((n - 1) % 500) / 10) % 10) + 1],
                    'customer_' || LPAD((((n - 1) % 500) + 1)::text, 3, '0') || '@shopmail.test',
                    (ARRAY['PENDING','PROCESSING','SHIPPED','DELIVERED','CANCELLED'])[(((n - 1) / 500) % 5) + 1],
                    (ARRAY['Electronics','Books','Fashion','Home','Sports','Beauty','Toys','Grocery'])[((n * 7) % 8) + 1],
                    (ARRAY['Bengaluru','Hyderabad','Chennai','Mumbai','Pune','Delhi','Kolkata','Kochi','Ahmedabad','Jaipur'])[((n * 3) % 10) + 1],
                    (ARRAY['UPI','CARD','NET_BANKING','COD'])[((n * 5) % 4) + 1],
                    ROUND((149.00 + ((n * 173) % 18500) + (((n * 13) % 100) / 100.0))::numeric, 2),
                    'Standard order packaging verified at warehouse hub #' || ((n % 12) + 1)
                        || '. Customer preference: call before delivery and leave at security gate if unavailable. Ref='
                        || LPAD((n * 37)::text, 8, '0'),
                    TIMESTAMP '2026-12-30 12:00:00' - (((n * 37) % 525600) * INTERVAL '1 minute')
                FROM generate_series(1, 10000) AS s(n)
                """);
        jdbcTemplate.execute("ANALYZE orders");
        log.info("Finished seeding 10,000 orders.");
    }
}
