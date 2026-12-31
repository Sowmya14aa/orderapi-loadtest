# OrderAPI LoadTest — API Performance & SQL Index Optimization Lab

**Live Interactive Dashboard:** https://sowmya14aa.github.io/orderapi-loadtest/

A simple, beginner-friendly **API Performance & Load Testing** project built with **Spring Boot 3.4, MySQL 8, and Apache JMeter 5.6.3**. It demonstrates — with **100% real, executed test data** — how adding **one well-ordered SQL composite index** turned a slow full-table-scan search API into a high-throughput service running up to **11.7&times; faster**.

> Designed for **QA Engineer, Software Test Engineer, Automation/Performance Tester, and Junior SDET** interviews so anyone can read, run, and explain every single line.

![OrderAPI LoadTest: BEFORE vs. AFTER SQL Composite Index](results/before_vs_after_chart.png)

---

## Table of Contents

1. [What Problem Does This Project Solve? (Plain English)](#1-what-problem-does-this-project-solve-plain-english)
2. [How the Project Works (Architecture & 3-Step Story)](#2-how-the-project-works-architecture--3-step-story)
3. [Key Concepts Explained Simply](#3-key-concepts-explained-simply)
4. [Real Measured Benchmark Results (BEFORE vs. AFTER)](#4-real-measured-benchmark-results-before-vs-after)
5. [Why It Got Faster: MySQL `EXPLAIN` Proof](#5-why-it-got-faster-mysql-explain-proof)
6. [What Happened at 100 Users? (Real-World Bottleneck Shifting)](#6-what-happened-at-100-users-real-world-bottleneck-shifting)
7. [API Reference & Sample Response](#7-api-reference--sample-response)
8. [Folder Structure (What Every File Does)](#8-folder-structure-what-every-file-does)
9. [How to Run It Yourself (Step by Step)](#9-how-to-run-it-yourself-step-by-step)
10. [Live Deployment Details](#10-live-deployment-details)
11. [Trade-offs & What I Would Test Next](#11-trade-offs--what-i-would-test-next)

---

## 1. What Problem Does This Project Solve? (Plain English)

Imagine an e-commerce app with **10,000 orders** in a MySQL database. A customer opens "My Orders" and filters by their **email** and **order status** (for example, `DELIVERED`), sorted newest-first.

- **Without an index (BEFORE):** MySQL acts like someone flipping through **all 10,000 pages of a book** one by one, picking out matching orders, and then sorting them. When 50 customers click search at the same time, every request gets slow.
- **With ONE composite index (AFTER):** We add a **sorted Table of Contents** to the database (`idx_orders_email_status_created`). MySQL jumps directly to the **4 matching rows** already sorted newest-first.

This project proves that difference with **Apache JMeter 5.6.3**, measures the real numbers, explains *why* it happened using MySQL `EXPLAIN`, and publishes an interactive live dashboard you can explore in your browser.

---

## 2. How the Project Works (Architecture & 3-Step Story)

```mermaid
flowchart LR
    A["Apache JMeter 5.6.3<br/>(5, 50, 100 virtual users)"] -->|"HTTP GET /api/orders/search<br/>+ 500 CSV email/status pairs"| B["Spring Boot 3.4 API<br/>(Java 21 + JdbcTemplate<br/>HikariCP pool: 20)"]
    B -->|"Parameterized SQL query"| C[("MySQL 8.0<br/>10,000 seeded orders")]
    A -->|"Saves raw .jtl logs"| D["generate_report.py<br/>+ generate_chart.ps1"]
    D --> E["summary.json, Table,<br/>PNG/SVG Charts &amp;<br/>Live GitHub Pages Dashboard"]
```

1. **Step 1 — Build & Seed:** Create a small Spring Boot REST API and seed MySQL 8 deterministically with **10,000 realistic fake orders** (`500` customers &times; `20` orders each, exactly `4` orders per customer in each of `5` statuses).
2. **Step 2 — Benchmark BEFORE (No Index):** Run Apache JMeter in non-GUI mode (`jmeter -n`) at **5, 50, and 100 concurrent users** for `15s` each. Assert both HTTP `200 OK` and JSON `"count":4` on every response. Save raw `.jtl` logs and MySQL `EXPLAIN` output.
3. **Step 3 — Add ONE Index & Benchmark AFTER:** Execute `db/03_add_index.sql`, refresh statistics with `ANALYZE TABLE orders`, and re-run the **exact same JMeter test plan**. Parse real `.jtl` CSV files into `results/summary.json`, `results/comparison_table.md`, PNG/SVG charts, and the live dashboard.

---

## 3. Key Concepts Explained Simply

If you are new to performance testing, here is every term used in this repo:

| Term | Plain-English Meaning |
| :--- | :--- |
| **Virtual Users (Threads)** | Simulated users calling the API at the exact same moment (`5`, `50`, `100`). |
| **Ramp-up Time** | Seconds JMeter takes to gradually start all users (`2s` for 5, `5s` for 50, `10s` for 100). |
| **Average Latency** | Mean response time across all requests. Easy to read, though slow outliers skew it. |
| **p50 (Median)** | Half of requests finished faster than this number; half took longer. |
| **p95 Latency** | **95% of requests** finished faster than this time — only the slowest 5% were slower. |
| **p99 / Max Latency** | Tail-latency metrics showing worst-case slowdowns under pressure. |
| **Throughput (RPS)** | Requests completed per second. **Higher is better.** |
| **Error Rate (%)** | % of requests failing HTTP `200` or our JSON assertion. Ours stayed **0.00%**. |
| **JTL File** | JMeter's raw CSV log containing one row per HTTP request (`timeStamp`, `elapsed`, `success`). |
| **Composite Index** | One database index covering multiple columns in a specific order. |
| **Leftmost Prefix Rule** | Put equality filters first (`email`, `status`), then sort column (`created_at DESC`). |

---

## 4. Real Measured Benchmark Results (BEFORE vs. AFTER)

Every number below is generated from raw Apache JMeter `.jtl` files inside [`results/before/`](results/before/) and [`results/after/`](results/after/). **Zero mock or invented metrics.**

**Fair Test Setup:** Same machine, same 10,000-row table, same Spring Boot JAR (`HikariCP max-pool-size=20`), same `jmeter/search_params.csv` (500 distinct customer/status pairs), same `.jmx` test plan, warm-up requests before each phase, `15s` duration per concurrency stage.

| Users | Metric | BEFORE (No Index) | AFTER (Composite Index) | Change |
| ---: | :--- | ---: | ---: | ---: |
| 5 | Avg Latency | 15.41 ms | 1.20 ms | **92.2% faster** |
| 5 | p50 (Median) | 15.00 ms | 1.00 ms | **93.3% faster** |
| 5 | p95 Latency | 20.00 ms | 2.00 ms | **90.0% faster** |
| 5 | p99 Latency | 24.00 ms | 3.00 ms | **87.5% faster** |
| 5 | Max Latency | 49.00 ms | 34.00 ms | **30.6% faster** |
| 5 | Throughput | 303.07 RPS | 3545.40 RPS | **11.70x (+1069.8%)** |
| 5 | Error Rate / Samples | 0.00% (4,456) | 0.00% (52,440) | 0 &rarr; 0 errors |
| 50 | Avg Latency | 72.47 ms | 9.58 ms | **86.8% faster** |
| 50 | p50 (Median) | 32.00 ms | 5.00 ms | **84.4% faster** |
| 50 | p95 Latency | 263.00 ms | 18.00 ms | **93.2% faster** |
| 50 | p99 Latency | 889.00 ms | 107.00 ms | **88.0% faster** |
| 50 | Max Latency | 2,816.00 ms | 1,200.00 ms | **57.4% faster** |
| 50 | Throughput | 576.15 RPS | 4225.93 RPS | **7.33x (+633.5%)** |
| 50 | Error Rate / Samples | 0.00% (8,516) | 0.00% (62,024) | 0 &rarr; 0 errors |
| 100 | Avg Latency | 109.19 ms | 96.56 ms | **11.6% faster** |
| 100 | p50 (Median) | 32.00 ms | 14.00 ms | **56.3% faster** |
| 100 | p95 Latency | 369.00 ms | 497.00 ms | 34.7% slower* |
| 100 | p99 Latency | 1,821.00 ms | 949.00 ms | **47.9% faster** |
| 100 | Max Latency | 6,935.00 ms | 1,886.00 ms | **72.8% faster** |
| 100 | Throughput | 591.17 RPS | 607.14 RPS | 1.03x (+2.7%)* |
| 100 | Error Rate / Samples | 0.00% (8,806) | 0.00% (8,390) | 0 &rarr; 0 errors |

*\*Explained in Section 6 below.*

Raw proof files: [`results/summary.json`](results/summary.json) &middot; [`results/comparison_table.md`](results/comparison_table.md) &middot; [`results/before_vs_after_chart.svg`](results/before_vs_after_chart.svg) &middot; [`results/before/`](results/before/) &middot; [`results/after/`](results/after/)

---

## 5. Why It Got Faster: MySQL `EXPLAIN` Proof

This is the **exact SQL query** inside [`OrderRepository.java`](app/src/main/java/com/orderapi/repository/OrderRepository.java):

```sql
SELECT id, order_number, customer_name, customer_email, status,
       category, city, payment_method, total_amount, notes, created_at
FROM orders
WHERE customer_email = ?
  AND status = ?
ORDER BY created_at DESC
LIMIT 20;
```

And this is the **single SQL change** inside [`db/03_add_index.sql`](db/03_add_index.sql):

```sql
CREATE INDEX idx_orders_email_status_created
ON orders (customer_email, status, created_at DESC);
```

Why this column order works (**Leftmost Prefix Rule**):
1. `customer_email` — equality filter (`=`), most selective (`500` distinct values).
2. `status` — equality filter (`=`), `5` distinct values.
3. `created_at DESC` — already stored newest-first, so MySQL skips sorting (`filesort`) completely.

| MySQL `EXPLAIN` Field | What It Means | BEFORE ([`explain_before.txt`](results/before/explain_before.txt)) | AFTER ([`explain_after.txt`](results/after/explain_after.txt)) |
| :--- | :--- | :--- | :--- |
| `type` | Access method | `ALL` (full table scan) | **`ref`** (direct index lookup) |
| `key` | Index used | `NULL` (none) | **`idx_orders_email_status_created`** |
| `rows` | Rows examined | `9,864` est. (`10,000` actual) | **`4`** est. (`4` actual — **2,500x fewer**) |
| `Extra` | Extra work | `Using where; Using filesort` | **`NULL`** (no filesort!) |
| Optimizer Cost | Planner estimate | `1,043` | **`1.4`** (**745x lower**) |
| `EXPLAIN ANALYZE` | Actual query time | **`28.0 ms`** | **`0.0493 ms`** (**~568x faster**) |

---

## 6. What Happened at 100 Users? (Real-World Bottleneck Shifting)

A great lesson from real performance testing is **honesty when numbers aren't uniformly green**:

- At **5 and 50 users**, the database was the clear bottleneck. Removing the full table scan reduced p95 latency by **90% – 93%** and pushed throughput up to **4,225.93 RPS**.
- At **100 zero-think-time concurrent users**, all three heavy processes — **JMeter**, **Spring Boot** (Tomcat + `HikariCP max-pool-size=20`), and **MySQL 8** — were running on **one Windows laptop**. Even though the SQL query stayed fast (`p50` dropped `32 ms` &rarr; `14 ms`, `p99` dropped `1,821 ms` &rarr; `949 ms`, `max` dropped `6,935 ms` &rarr; `1,886 ms`), CPU/thread contention spiked between seconds 4 and 11 (pushing `p95` to `497 ms`, before recovering to `2,593 req/s` at `5.4 ms` avg in the final second).
- **Takeaway for interviews:** Fixing one bottleneck reveals the next. In production, the load generator always runs on a separate machine from the API and database.

---

## 7. API Reference & Sample Response

| Method & Path | Description |
| :--- | :--- |
| `GET /api/health` | Simple health check returning `{"status": "UP"}`. |
| `GET /api/orders/stats` | Returns total row count (`{"totalOrders": 10000}`) to verify seeding. |
| `GET /api/orders/search?email=...&status=...&limit=20` | Filters orders by customer email & status, sorted newest-first (`limit` clamped between `1` and `100`). |

Example response:

```json
{
  "email": "customer_042@shopmail.test",
  "status": "DELIVERED",
  "count": 4,
  "orders": [
    {
      "id": 6542,
      "orderNumber": "ORD-06542",
      "customerName": "Diya Nair",
      "customerEmail": "customer_042@shopmail.test",
      "status": "DELIVERED",
      "category": "Beauty",
      "city": "Chennai",
      "paymentMethod": "CARD",
      "totalAmount": 1294.46,
      "notes": "Standard order packaging verified at warehouse hub #3...",
      "createdAt": "2026-12-01T08:15:00"
    }
  ]
}
```

---

## 8. Folder Structure (What Every File Does)

```text
orderapi-loadtest/
├── app/                              # Spring Boot 3.4 + MySQL 8 Order Search API
│   ├── Dockerfile                    # Simple multi-stage Docker build for cloud deployment
│   ├── pom.xml                       # Java 21 + Web + JdbcTemplate + MySQL driver
│   └── src/
│       ├── main/java/com/orderapi/
│       │   ├── OrderApiApplication.java          # App entry point
│       │   ├── model/Order.java                  # Java record representing an order row
│       │   ├── repository/OrderRepository.java   # Exact SQL query via JdbcTemplate
│       │   └── controller/OrderController.java   # REST endpoints & input validation
│       ├── main/resources/application.properties # Env-var configurable DB/port/HikariCP
│       └── test/java/com/orderapi/
│           └── OrderControllerTest.java          # 5 fast unit tests (no MySQL required)
├── db/                               # SQL scripts
│   ├── 01_schema.sql                 # Creates `orders` table (no search index yet)
│   ├── 02_seed_orders.sql            # Deterministic 10,000-row MySQL 8 recursive CTE seed
│   ├── 03_add_index.sql              # Adds ONE composite index (AFTER state)
│   ├── 04_drop_index.sql             # Drops index to reset back to BEFORE state
│   └── 05_explain_queries.sql        # Captures EXPLAIN & EXPLAIN ANALYZE output
├── jmeter/
│   ├── order_search_load_test.jmx    # Reusable JMeter 5.6.3 plan (CLI-parameterized)
│   └── search_params.csv             # 500 diverse (email, status) search pairs
├── scripts/
│   ├── run_benchmark.ps1             # End-to-end BEFORE -> Index -> AFTER runner
│   ├── generate_search_csv.py        # Regenerates jmeter/search_params.csv
│   ├── generate_report.py            # Parses real .jtl CSVs -> JSON, table & SVG chart
│   └── generate_chart.ps1            # Renders crisp PNG chart (Windows System.Drawing)
├── results/                          # Actual executed outputs
│   ├── before/                       # explain_before.txt, results_{5,50,100}.jtl
│   ├── after/                        # explain_after.txt, results_{5,50,100}.jtl
│   ├── summary.json                  # Exact metrics (avg, p50, p95, p99, max, RPS)
│   ├── comparison_table.md           # Auto-generated Markdown comparison table
│   ├── before_vs_after_chart.svg     # Vector chart
│   └── before_vs_after_chart.png     # PNG chart embedded in this README
├── docs/                             # Live GitHub Pages dashboard + Interview Guide
│   ├── index.html                    # Interactive live results & Book Analogy Simulator
│   ├── styles.css
│   ├── app.js
│   ├── data/                         # Exact copies of summary.json, charts & EXPLAINs
│   └── INTERVIEW_GUIDE.md            # Beginner-friendly Q&A for QA/SDET interviews
├── .gitignore
├── LICENSE
└── README.md
```

---

## 9. How to Run It Yourself (Step by Step)

### Prerequisites
- **Java 21** and **Apache Maven 3.9+**
- **MySQL Server 8.0**
- **Apache JMeter 5.6.3**
- **Python 3.10+** (standard library only — zero `pip install` required)

### Step 1: Clone & Run Unit Tests
```powershell
git clone https://github.com/Sowmya14aa/orderapi-loadtest.git
cd orderapi-loadtest/app
mvn test package
```
Runs 5 unit tests in `OrderControllerTest.java` (no database needed) and builds `target/orderapi-loadtest-1.0.0.jar`.

### Step 2: Run the Full BEFORE vs. AFTER Benchmark
`scripts/run_benchmark.ps1` starts a **temporary isolated MySQL 8 instance** (never touches your existing databases), seeds 10,000 orders, captures `EXPLAIN`, runs JMeter at 5/50/100 users BEFORE and AFTER adding the index, builds the table + charts, and cleans up automatically:

```powershell
cd ..
powershell -ExecutionPolicy Bypass -File scripts/run_benchmark.ps1 `
  -MySqlBin "C:\Program Files\MySQL\MySQL Server 8.0\bin" `
  -JavaHome "C:\path\to\jdk-21" `
  -JMeterHome "C:\path\to\apache-jmeter-5.6.3" `
  -PythonExe "python" `
  -DurationSec 15
```

### Step 3: Regenerate Reports Anytime
```powershell
python scripts/generate_report.py
powershell -ExecutionPolicy Bypass -File scripts/generate_chart.ps1
```

---

## 10. Live Deployment Details

- **Live Interactive Dashboard (GitHub Pages):** https://sowmya14aa.github.io/orderapi-loadtest/
  - Deployed straight from `main` / `/docs` — zero backend fees, always online.
  - Features an interactive **5 / 50 / 100 User switcher**, **Avg / p50 / p95 / p99 / Max / RPS chart**, a visual **Book Analogy Row-Scan Simulator**, and side-by-side raw **MySQL `EXPLAIN`** logs loaded dynamically from `docs/data/`.
- **Optional Live Backend API Deployment (Docker):**
  - Build and run the Spring Boot API on any container host (Render, Railway, Fly.io, AWS, etc.) using [`app/Dockerfile`](app/Dockerfile).
  - Connect it to a MySQL 8 database initialized with `db/01_schema.sql`, `db/02_seed_orders.sql`, and `db/03_add_index.sql`, and set `DB_URL`, `DB_USER`, `DB_PASSWORD`, and `SERVER_PORT`.

---

## 11. Trade-offs & What I Would Test Next

- **Indexing trade-off:** Indexes use extra disk/memory and slightly slow down `INSERT`/`UPDATE`/`DELETE` operations. Add indexes selectively for critical read queries — not blindly on every column.
- **Next steps in a production QA lab:**
  - Run JMeter on a **separate machine** from the API and database to remove local CPU contention at 100+ users.
  - Tune HikariCP pool size and run a **30-minute soak test** to check memory stability.
  - Test against larger datasets (**100k – 1M+ rows**) and add CI performance threshold gates.

---

## Interview Prep & License

- Read [`docs/INTERVIEW_GUIDE.md`](docs/INTERVIEW_GUIDE.md) for concise, interview-ready Q&A covering every design decision and metric.
- Licensed under the **MIT License** — see [`LICENSE`](LICENSE).
