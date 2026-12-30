package com.orderapi;

import com.orderapi.controller.OrderController;
import com.orderapi.model.Order;
import com.orderapi.repository.OrderRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Simple, fast unit tests for OrderController (no MySQL required to run `mvn test`).
 * Uses a plain in-memory stub instead of heavy mocking so tests stay easy to read.
 */
class OrderControllerTest {

    private StubOrderRepository stubRepository;
    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        stubRepository = new StubOrderRepository();
        mockMvc = MockMvcBuilders.standaloneSetup(new OrderController(stubRepository)).build();
    }

    @Test
    void healthEndpointReturnsUp() throws Exception {
        mockMvc.perform(get("/api/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
    }

    @Test
    void statsEndpointReturnsOrderCount() throws Exception {
        mockMvc.perform(get("/api/orders/stats"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalOrders").value(10000));
    }

    @Test
    void searchEndpointNormalizesInputsAndReturnsOrders() throws Exception {
        mockMvc.perform(get("/api/orders/search")
                        .param("email", " Customer_001@ShopMail.Test ")
                        .param("status", "delivered"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.count").value(1))
                .andExpect(jsonPath("$.orders[0].orderNumber").value("ORD-00001"))
                .andExpect(jsonPath("$.orders[0].status").value("DELIVERED"));

        assertEquals("customer_001@shopmail.test", stubRepository.lastEmail);
        assertEquals("DELIVERED", stubRepository.lastStatus);
        assertEquals(20, stubRepository.lastLimit);
    }

    @Test
    void searchEndpointClampsLimitToMaximum100() throws Exception {
        mockMvc.perform(get("/api/orders/search")
                        .param("email", "customer_001@shopmail.test")
                        .param("status", "SHIPPED")
                        .param("limit", "999"))
                .andExpect(status().isOk());

        assertEquals(100, stubRepository.lastLimit);
    }

    @Test
    void searchEndpointRejectsBlankParameters() throws Exception {
        mockMvc.perform(get("/api/orders/search")
                        .param("email", "   ")
                        .param("status", "DELIVERED"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.error").exists());
    }

    private static class StubOrderRepository extends OrderRepository {
        String lastEmail;
        String lastStatus;
        int lastLimit;

        StubOrderRepository() {
            super(null);
        }

        @Override
        public List<Order> searchOrders(String customerEmail, String status, int limit) {
            this.lastEmail = customerEmail;
            this.lastStatus = status;
            this.lastLimit = limit;
            return List.of(new Order(
                    1L,
                    "ORD-00001",
                    "Aarav Sharma",
                    customerEmail,
                    status,
                    "Electronics",
                    "Bengaluru",
                    "UPI",
                    new BigDecimal("1499.00"),
                    "Standard delivery requested",
                    LocalDateTime.of(2026, 12, 1, 10, 30)
            ));
        }

        @Override
        public long countOrders() {
            return 10000L;
        }
    }
}
