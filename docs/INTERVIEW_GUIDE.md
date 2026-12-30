# Interview Guide: OrderAPI LoadTest

A beginner-friendly guide so you can explain **every part of this project** clearly in a **QA Engineer, Software Test Engineer, Performance Tester, or Junior SDET** interview.

---

## 1. The 30-Second Elevator Pitch

> "I built a small Order Search REST API using Spring Boot and MySQL 8, seeded it with 10,000 realistic orders, and load-tested it with Apache JMeter 5.6.3 at 5, 50, and 100 concurrent users.
> First I ran a baseline **without** a search index and captured MySQL `EXPLAIN` output showing a full table scan (`type = ALL`) with a filesort.
> Then I added **one composite index** matching the query's filter and sort columns, re-ran the **exact same JMeter test**, and measured the real improvement in average latency, p95 latency, and throughput (RPS)."

---

## 2. Why Did We Pick These Tools?

- **Spring Boot + `JdbcTemplate`**: Simple, lightweight, and lets anyone read the exact SQL query inside `OrderRepository.java` without ORM magic hiding what happens in the database.
- **MySQL 8**: Industry-standard relational database with `EXPLAIN` and `EXPLAIN ANALYZE` built in.
- **Apache JMeter 5.6.3**: Widely used open-source load testing tool in QA interviews; we run it in **non-GUI mode** (`jmeter -n`) because JMeter's GUI wastes memory and distorts timings under load.
- **CSV Data Set Config (`search_params.csv`)**: Rotates through 500 different `(email, status)` combinations so we don't accidentally test only a single cached query.
- **Python (`generate_report.py`)**: Standard-library script that parses raw JMeter `.jtl` CSV files so every metric, table, and chart comes directly from real test output.

---

## 3. Common Performance Testing Terms (Plain English)

| Term | Plain-English Meaning |
| :--- | :--- |
| **Virtual Users (Threads)** | Simulated users hitting the API at the same time (5, 50, 100). |
| **Ramp-up Time** | How many seconds JMeter takes to start all virtual users gradually instead of spiking all at once. |
| **Average Latency** | Mean response time across all requests. Easy to read, but can hide slow outliers. |
| **p95 Latency (95th Percentile)** | 95% of requests finished faster than this number; only the slowest 5% were slower. **More realistic than average!** |
| **Throughput (RPS)** | Requests per second the API completed. Higher is better. |
| **Error Rate (%)** | Percentage of requests that failed HTTP 200 or failed our JSON response assertion. |
| **JTL File** | JMeter's raw CSV log with one row per HTTP request (`timeStamp`, `elapsed`, `success`, etc.). |

---

## 4. Why Did ONE Composite Index Help So Much?

Think of the `orders` table like a **10,000-page book**:

- **BEFORE (No Index)**: Every search flips through **all 10,000 rows** (`type = ALL`), keeps only the matching email + status rows, and then sorts them (`Using filesort`).
- **AFTER (Composite Index)**: Adding `idx_orders_email_status_created (customer_email, status, created_at DESC)` is like adding a **sorted Table of Contents**. MySQL jumps straight to the ~4 matching rows (`type = ref`) already sorted newest-first — **no full table scan and no filesort**.

### Interview Bonus: Why This Exact Column Order?
This follows the **Leftmost Prefix Rule**:
1. `customer_email` — equality filter (`=`), highest cardinality (500 distinct values).
2. `status` — equality filter (`=`), 5 distinct values.
3. `created_at DESC` — sort column (`ORDER BY created_at DESC`), placed last after equality filters so MySQL can read rows directly in descending order.

---

## 5. Why Do We Run JMeter in Non-GUI Mode?

- GUI mode renders charts and listeners in real time, consuming CPU and RAM on the load generator.
- Non-GUI mode (`jmeter -n -t test.jmx -l results.jtl`) keeps overhead low so timings reflect the **API under test**, not JMeter's UI.

---

## 6. Key Files You Should Be Able to Walk Through

- `app/src/main/java/com/orderapi/controller/OrderController.java` — validates params, clamps `limit` (1–100), calls the repository.
- `app/src/main/java/com/orderapi/repository/OrderRepository.java` — runs the exact parameterized SQL query (safe from SQL injection!).
- `db/02_seed_orders.sql` — uses a MySQL 8 recursive CTE to deterministically insert 10,000 orders (500 customers × 20 orders, 4 per status).
- `db/03_add_index.sql` — the single one-line optimization.
- `db/05_explain_queries.sql` — proves *why* it got faster via `EXPLAIN` and `EXPLAIN ANALYZE`.
- `jmeter/order_search_load_test.jmx` — reusable test plan parameterized with `-Jthreads`, `-Jrampup`, `-Jduration`, `-Jport`, `-JcsvFile`.
- `scripts/generate_report.py` — parses real `.jtl` files into `results/summary.json`, `results/comparison_table.md`, and `results/before_vs_after_chart.svg`.

---

## 7. Quick Interview Q&A

**Q: Did you use any mock/fake metrics?**
A: No. Every number in `results/comparison_table.md` and `README.md` is computed by `scripts/generate_report.py` directly from raw Apache JMeter `.jtl` CSV files stored in `results/before/` and `results/after/`.

**Q: How did you make sure BEFORE and AFTER tests were fair?**
A: Same machine, same 10,000-row dataset, same Spring Boot JAR, same HikariCP pool size (`20`), same `search_params.csv`, same `.jmx` file, same ramp-up and duration, and warm-up requests before both phases. The **only** change was running `db/03_add_index.sql`.

**Q: Why was the 100-user AFTER run only slightly faster than BEFORE, while 5 and 50 users improved massively?**
A: Great observation — this is **bottleneck shifting** in real performance testing! With the composite index, the SQL query itself dropped from **28.0 ms to 0.049 ms (568× faster)**, driving **92.2% faster avg latency at 5 users** and **93.2% faster p95 at 50 users** (reaching **4,225.93 RPS**). At 100 zero-think-time users all running on **one laptop** (JMeter + Spring Boot + HikariCP pool of `20` connections + MySQL 8 sharing the same CPU), seconds 4–11 experienced CPU/thread contention spikes (before recovering to `2,593 req/s` at `5.4 ms` avg in the final second). In real production testing, fixing the database reveals the next bottleneck — which is why load generators run on separate machines.

**Q: Is there any downside to adding indexes?**
A: Yes! Indexes use extra disk/memory and slightly slow down `INSERT`/`UPDATE`/`DELETE` writes because MySQL must update the index too. So you should add indexes selectively for important read queries — not on every column.

**Q: What would you test next in a real company project?**
A: Run the load generator on a separate machine from the API/DB, add a longer soak test (e.g., 30 minutes) to check memory leaks, test with larger realistic data (1M+ rows), and add automated CI performance thresholds.
