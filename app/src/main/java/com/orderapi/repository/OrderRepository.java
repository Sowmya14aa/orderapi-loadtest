package com.orderapi.repository;

import com.orderapi.model.Order;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import java.sql.Timestamp;
import java.util.List;

/**
 * Talks to MySQL using Spring's JdbcTemplate so the exact SQL query is visible.
 *
 * BEFORE optimization: No index on (customer_email, status, created_at).
 *   MySQL scans all 10,000 rows and runs a filesort on every search request.
 *
 * AFTER optimization: Composite index idx_orders_email_status_created exists.
 *   MySQL jumps straight to the matching rows in sorted order (no full scan, no filesort).
 */
@Repository
public class OrderRepository {

    private static final String SEARCH_SQL = """
            SELECT id, order_number, customer_name, customer_email, status,
                   category, city, payment_method, total_amount, notes, created_at
            FROM orders
            WHERE customer_email = ?
              AND status = ?
            ORDER BY created_at DESC
            LIMIT ?
            """;

    private static final String COUNT_SQL = "SELECT COUNT(*) FROM orders";

    private static final RowMapper<Order> ORDER_ROW_MAPPER = (rs, rowNum) -> {
        Timestamp createdTs = rs.getTimestamp("created_at");
        return new Order(
                rs.getLong("id"),
                rs.getString("order_number"),
                rs.getString("customer_name"),
                rs.getString("customer_email"),
                rs.getString("status"),
                rs.getString("category"),
                rs.getString("city"),
                rs.getString("payment_method"),
                rs.getBigDecimal("total_amount"),
                rs.getString("notes"),
                createdTs != null ? createdTs.toLocalDateTime() : null
        );
    };

    private final JdbcTemplate jdbcTemplate;

    public OrderRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /**
     * Find the newest orders matching a customer's email and order status.
     */
    public List<Order> searchOrders(String customerEmail, String status, int limit) {
        return jdbcTemplate.query(SEARCH_SQL, ORDER_ROW_MAPPER, customerEmail, status, limit);
    }

    /**
     * Return total number of orders currently stored in the table.
     */
    public long countOrders() {
        Long count = jdbcTemplate.queryForObject(COUNT_SQL, Long.class);
        return count != null ? count : 0L;
    }
}
