# OrderAPI LoadTest — API Performance & Load Testing Lab

A clean, beginner-friendly **Apache JMeter + MySQL 8 SQL Index Optimization** project built for QA Engineer, Software Test Engineer, Performance Tester, and Junior SDET roles.

Every single metric below comes from an **actual executed benchmark run** on this repository — no mock or invented numbers.

---

## The 3-Step Story

1. **Build the API**: A small **Spring Boot 3.4 + MySQL 8** Order Search API seeded deterministically with **10,000 realistic fake orders** (`500` customers × `20` orders each).
2. **Load Test BEFORE Optimization**: Use **Apache JMeter 5.6.3** (non-GUI mode) to simulate **5, 50, and 100 concurrent users** hitting `GET /api/orders/search` with **no search index**. Capture real latency, p95, RPS, error %, and MySQL `EXPLAIN` / `EXPLAIN ANALYZE`.
3. **Add ONE Composite Index & Re-Test**: Add one SQL composite index (`db/03_add_index.sql`), run the **exact same JMeter test plan** again, and compare **BEFORE vs. AFTER** with an auto-generated table and chart.

![OrderAPI LoadTest: BEFORE vs. AFTER SQL Composite Index](results/before_vs_after_chart.png)

---

## Real Benchmark Results (Executed Run)

Test setup: Spring Boot 3.4.2 (`HikariCP max-pool-size=20`), MySQL 8.0 (`10,000` rows), Apache JMeter 5.6.3 (`-n` non-GUI mode), `15s` per concurrency level, randomized `500` `(email, status)` pairs from `jmeter/search_params.csv`, HTTP `200` + JSON `"count":4` assertions.

| Users | Metric | BEFORE (No Index) | AFTER (Composite Index) | Change |
| ---: | :--- | ---: | ---: | ---: |
| 5 | Avg Latency | 15.41 ms | 1.20 ms | 92.2% faster |
| 5 | p95 Latency | 20.00 ms | 2.00 ms | 90.0% faster |
| 5 | Throughput | 303.07 RPS | 3545.40 RPS | 11.70x (+1069.8%) |
| 5 | Error Rate | 0.00% | 0.00% | 0 -> 0 errors |
| 5 | Total Requests | 4456 | 52440 | 14.7s / 14.8s |
| 50 | Avg Latency | 72.47 ms | 9.58 ms | 86.8% faster |
| 50 | p95 Latency | 263.00 ms | 18.00 ms | 93.2% faster |
| 50 | Throughput | 576.15 RPS | 4225.93 RPS | 7.33x (+633.5%) |
| 50 | Error Rate | 0.00% | 0.00% | 0 -> 0 errors |
| 50 | Total Requests | 8516 | 62024 | 14.8s / 14.7s |
| 100 | Avg Latency | 109.19 ms | 96.56 ms | 11.6% faster |
| 100 | p95 Latency | 369.00 ms | 497.00 ms | 34.7% slower |
| 100 | Throughput | 591.17 RPS | 607.14 RPS | 1.03x (+2.7%) |
| 100 | Error Rate | 0.00% | 0.00% | 0 -> 0 errors |
| 100 | Total Requests | 8806 | 8390 | 14.9s / 13.8s |

> **Honest Performance Finding (100 Users — Bottleneck Shifting):**
> At **5 and 50 concurrent users**, the composite index cut p95 latency by **90.0% – 93.2%** and boosted throughput by **7.33x – 11.70x** (peaking at **4,225.93 RPS**).
> At **100 zero-think-time concurrent users** on a single Windows machine (JMeter + Spring Boot + HikariCP pool of `20` + MySQL 8 sharing the same CPU), the database was **no longer the bottleneck**: median (`p50`) latency still improved from `32.0 ms` to `14.0 ms` and max latency dropped from `6,935 ms` to `1,886 ms`, but CPU/thread contention caused mid-run spikes (`p95 = 497.00 ms`, recovering to `2,593 req/s` at `5.4 ms` avg in the final second). In real production testing, load generators run on separate machines from the server under test.

Raw proof files:
- [`results/summary.json`](results/summary.json) (includes `min`, `p50`, `p95`, `p99`, `max`)
- [`results/comparison_table.md`](results/comparison_table.md)
- [`results/before_vs_after_chart.svg`](results/before_vs_after_chart.svg) (vector chart)
- [`results/before/`](results/before/) and [`results/after/`](results/after/) (raw JMeter `.jtl` CSVs and MySQL `EXPLAIN` outputs)

---

## Why It Got Faster: MySQL `EXPLAIN` Comparison

The exact API query (`app/src/main/java/com/orderapi/repository/OrderRepository.java`):

```sql
SELECT id, order_number, customer_name, customer_email, status,
       category, city, payment_method, total_amount, notes, created_at
FROM orders
WHERE customer_email = ?
  AND status = ?
ORDER BY created_at DESC
LIMIT 20;
```

The **single optimization** (`db/03_add_index.sql`) — like adding a sorted Table of Contents to a 10,000-page book:

```sql
CREATE INDEX idx_orders_email_status_created
ON orders (customer_email, status, created_at DESC);
```

| MySQL `EXPLAIN` Field | BEFORE (`explain_before.txt`) | AFTER (`explain_after.txt`) |
| :--- | :--- | :--- |
| `type` | `ALL` (Full Table Scan) | **`ref`** (Index Lookup) |
| `key` | `NULL` | **`idx_orders_email_status_created`** |
| Estimated `rows` | `9,864` (actual `10,000`) | **`4`** (actual `4`) |
| `Extra` | `Using where; Using filesort` | **`NULL`** (no filesort!) |
| Optimizer Cost | `1,043` | **`1.4`** |
| `EXPLAIN ANALYZE` Actual Time | **`28.0 ms`** | **`0.0493 ms`** (~568x faster!) |

---

## Folder Structure

```text
orderapi-loadtest/
├── app/                          # Simple Spring Boot 3.4 + MySQL 8 Order Search API
│   ├── pom.xml
│   └── src/
│       ├── main/java/com/orderapi/
│       │   ├── OrderApiApplication.java
│       │   ├── model/Order.java
│       │   ├── repository/OrderRepository.java
│       │   └── controller/OrderController.java
│       ├── main/resources/application.properties
│       └── test/java/com/orderapi/OrderControllerTest.java
├── db/                           # SQL scripts (schema, seed, index add/drop, EXPLAIN)
│   ├── 01_schema.sql
│   ├── 02_seed_orders.sql        # 10,000 deterministic realistic orders
│   ├── 03_add_index.sql          # Adds ONE composite index
│   ├── 04_drop_index.sql         # Resets back to BEFORE state
│   └── 05_explain_queries.sql    # Runs EXPLAIN and EXPLAIN ANALYZE
├── jmeter/                       # Apache JMeter 5.6.3 test plan & CSV data
│   ├── order_search_load_test.jmx
│   └── search_params.csv         # 500 diverse (email, status) pairs
├── scripts/                      # Automation & chart generation
│   ├── run_benchmark.ps1         # Runs full BEFORE vs. AFTER benchmark
│   ├── generate_search_csv.py    # Regenerates search_params.csv
│   ├── generate_report.py        # Parses JTL CSVs -> summary.json, table, SVG chart
│   └── generate_chart.ps1        # Renders crisp PNG chart via System.Drawing
├── results/                      # Actual executed outputs
│   ├── before/                   # explain_before.txt, results_{5,50,100}.jtl
│   ├── after/                    # explain_after.txt, results_{5,50,100}.jtl
│   ├── summary.json
│   ├── comparison_table.md
│   ├── before_vs_after_chart.svg
│   └── before_vs_after_chart.png
├── docs/
│   └── INTERVIEW_GUIDE.md        # Beginner-friendly walkthrough & QA interview Q&A
├── .gitignore
├── LICENSE
└── README.md
```

---

## How to Run It Yourself

### Prerequisites
- **Java 21** and **Apache Maven 3.9+**
- **MySQL Server 8.0**
- **Apache JMeter 5.6.3**
- **Python 3.10+** (standard library only — no `pip install` needed!)

### 1. Build & Run Unit Tests
```powershell
cd app
mvn test package
```
Runs 5 fast unit tests in `OrderControllerTest.java` (no database needed) and builds `app/target/orderapi-loadtest-1.0.0.jar`.

### 2. Run the Full BEFORE vs. AFTER Benchmark
`scripts/run_benchmark.ps1` starts a temporary isolated MySQL 8 instance (it does **not** touch your existing MySQL databases), seeds 10,000 orders, runs JMeter for 5/50/100 users BEFORE and AFTER adding the index, captures `EXPLAIN` outputs, generates the comparison table + charts, and cleans up automatically:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/run_benchmark.ps1 `
  -MySqlBin "C:\Program Files\MySQL\MySQL Server 8.0\bin" `
  -JavaHome "C:\path\to\jdk-21" `
  -JMeterHome "C:\path\to\apache-jmeter-5.6.3" `
  -PythonExe "python" `
  -DurationSec 15
```

### 3. Regenerate Table & Charts Anytime
```powershell
python scripts/generate_report.py
powershell -ExecutionPolicy Bypass -File scripts/generate_chart.ps1
```

---

## Interview Prep

See [`docs/INTERVIEW_GUIDE.md`](docs/INTERVIEW_GUIDE.md) for plain-English explanations of:
- Why we used non-GUI JMeter mode (`-n`)
- Average vs. p95 latency vs. Throughput (RPS)
- The Leftmost Prefix Rule for composite indexes
- Why the 100-user run shows bottleneck shifting
- Honest trade-offs of database indexing

---

## License

MIT — see [`LICENSE`](LICENSE).
