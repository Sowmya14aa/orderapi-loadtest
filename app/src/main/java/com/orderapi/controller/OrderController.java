package com.orderapi.controller;

import com.orderapi.model.Order;
import com.orderapi.repository.OrderRepository;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * REST endpoints for the Order Search API.
 *
 * Endpoints:
 *   GET /api/health
 *   GET /api/orders/stats
 *   GET /api/orders/search?email=customer_001@shopmail.test&status=DELIVERED&limit=20
 */
@RestController
@RequestMapping("/api")
public class OrderController {

    private final OrderRepository orderRepository;

    public OrderController(OrderRepository orderRepository) {
        this.orderRepository = orderRepository;
    }

    /** Simple health check used by startup scripts before running JMeter. */
    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("status", "UP");
    }

    /** Returns total row count so you can confirm the 10,000 orders are seeded. */
    @GetMapping("/orders/stats")
    public Map<String, Long> stats() {
        return Map.of("totalOrders", orderRepository.countOrders());
    }

    /**
     * Main endpoint hit by Apache JMeter during BEFORE and AFTER load tests.
     * Filters by customer email + status and sorts newest orders first.
     */
    @GetMapping("/orders/search")
    public ResponseEntity<Map<String, Object>> searchOrders(
            @RequestParam String email,
            @RequestParam String status,
            @RequestParam(defaultValue = "20") int limit
    ) {
        if (email.isBlank() || status.isBlank()) {
            return ResponseEntity.badRequest().body(
                    Map.of("error", "Both 'email' and 'status' query parameters are required.")
            );
        }

        // Keep limit within a safe range (1 to 100)
        int safeLimit = Math.max(1, Math.min(limit, 100));
        String normalizedEmail = email.trim().toLowerCase();
        String normalizedStatus = status.trim().toUpperCase();

        List<Order> orders = orderRepository.searchOrders(normalizedEmail, normalizedStatus, safeLimit);

        Map<String, Object> response = new LinkedHashMap<>();
        response.put("email", normalizedEmail);
        response.put("status", normalizedStatus);
        response.put("count", orders.size());
        response.put("orders", orders);

        return ResponseEntity.ok(response);
    }
}
