package com.orderapi.model;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * Simple immutable representation of one row in the `orders` table.
 * Java records automatically generate constructor, getters, equals, hashCode, and toString.
 */
public record Order(
        Long id,
        String orderNumber,
        String customerName,
        String customerEmail,
        String status,
        String category,
        String city,
        String paymentMethod,
        BigDecimal totalAmount,
        String notes,
        LocalDateTime createdAt
) {
}
