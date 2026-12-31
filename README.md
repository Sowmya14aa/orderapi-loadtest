# OrderAPI LoadTest

**Live dashboard:** https://sowmya14aa.github.io/orderapi-loadtest/

A Spring Boot and MySQL 8 order search API tested under load with Apache JMeter 5.6.3. I seeded 10,000 orders, tested the search endpoint with 5, 50, and 100 concurrent users before and after adding one composite index, and compared the response times, throughput, and MySQL `EXPLAIN` output.

![OrderAPI LoadTest: BEFORE vs. AFTER SQL Composite Index](results/before_vs_after_chart.png)

---

## Table of Contents

1. [What This Project Is (In Simple Words)](#1-what-this-project-is-in-simple-words)
2. [How Everything Works Step by Step](#2-how-everything-works-step-by-step)
3. [What Each Term Means](#3-what-each-term-means)
4. [Real Benchmark Results (Before vs. After)](#4-real-benchmark-results-before-vs-after)
5. [Why the Database Got Faster (`EXPLAIN` Output)](#5-why-the-database-got-faster-explain-output)
6. [What Happened at 100 Users?](#6-what-happened-at-100-users)
7. [API Endpoints and Sample Response](#7-api-endpoints-and-sample-response)
8. [Folder Structure](#8-folder-structure)
9. [How to Run It Locally](#9-how-to-run-it-locally)
10. [Live Deployment](#10-live-deployment)
11. [Trade-offs and Next Steps](#11-trade-offs-and-next-steps)
12. [License](#12-license)

---

## 1. What This Project Is (In Simple Words)

Think of an online shopping app that stores **10,000 orders** in a MySQL database.

When a customer opens their order history and searches for orders matching their **email address** and a **status** (like `DELIVERED`), newest first, the backend app runs a SQL query to fetch those rows.

When I first created the table, I did **not** add a search index on `customer_email`, `status`, and `created_at`. Because of that, every time someone searched:
- MySQL read through **all 10,000 rows** one by one to find the matches.
- Then MySQL sorted the matching rows by date before returning them.
- When only 1 person searched, this took about 15 ms — easy to miss.
- When 50 people searched at the exact same time, every request slowed down badly (`263 ms` at p95).

Then I added **one single database index** (`idx_orders_email_status_created`). Think of an index like the **table of contents at the front of a book**:
- Instead of flipping through all 10,000 pages, MySQL checks the index and jumps straight to the **4 matching rows**.
- Because the index also stores `created_at` in newest-first order, MySQL does not need to sort anything either.

To prove how much difference that one change makes, I used **Apache JMeter 5.6.3** to send real HTTP traffic before and after adding the index, saved every raw result file, and generated the comparison table, charts, and live dashboard in this repo.

---

## 2. How Everything Works Step by Step

```mermaid
flowchart LR
    A["Apache JMeter 5.6.3<br/>(5, 50, 100 virtual users)"] -->|"HTTP GET /api/orders/search<br/>+ 500 CSV email/status pairs"| B["Spring Boot 3.4 API<br/>(Java 21 + JdbcTemplate<br/>HikariCP pool: 20)"]
    B -->|"SQL SELECT query"| C[("MySQL 8.0<br/>10,000 orders")]
    A -->|"Saves raw .jtl CSV logs"| D["generate_report.py<br/>+ generate_chart.ps1"]
    D --> E["summary.json, Table,<br/>PNG/SVG Charts &amp;<br/>Live Dashboard"]
```

Here is the exact flow the project follows from start to finish:

1. **Create the database table (`db/01_schema.sql`)**
   Creates the `orders` table with realistic columns (`order_number`, `customer_name`, `customer_email`, `status`, `category`, `city`, `payment_method`, `total_amount`, `notes`, `created_at`). Only the primary key (`id`) and unique order number exist — no search index yet.

2. **Load 10,000 fake orders (`db/02_seed_orders.sql`)**
   Uses a MySQL 8 recursive query to insert 10,000 orders automatically:
   - 500 customers (`customer_001@shopmail.test` through `customer_500@shopmail.test`).
   - 20 orders per customer.
   - 5 statuses (`PENDING`, `PROCESSING`, `SHIPPED`, `DELIVERED`, `CANCELLED`).
   - Every customer has exactly **4 orders in each status**, so every valid search returns real rows.

3. **Start the Spring Boot API (`app/`)**
   A small Java 21 web server using `JdbcTemplate` (so the exact SQL query is easy to see right in `OrderRepository.java`, with no hidden ORM magic) and a HikariCP connection pool of 20 database connections.

4. **Run the BEFORE load test (no index)**
   JMeter starts in non-GUI mode (`jmeter -n`) because the GUI uses extra memory and slows down timings. It reads 500 different `(email, status)` pairs from `jmeter/search_params.csv` so every request is not just repeating the same query. It runs three stages of 15 seconds each:
   - **5 users** hitting the API at the same time (2s ramp-up)
   - **50 users** hitting the API at the same time (5s ramp-up)
   - **100 users** hitting the API at the same time (10s ramp-up)

   Every single response is checked with two assertions: status must be `200 OK`, and the JSON body must contain `"count":4`.

5. **Save MySQL's query plan (`db/05_explain_queries.sql`)**
   Runs `EXPLAIN` and `EXPLAIN ANALYZE` on the exact search query to show how many rows MySQL had to read and how long the database query itself took.

6. **Add one composite index (`db/03_add_index.sql`)**
   Runs one `CREATE INDEX` statement on `(customer_email, status, created_at DESC)` and refreshes MySQL's statistics with `ANALYZE TABLE orders`.

7. **Run the AFTER load test (same exact test)**
   Nothing in the Java code, data, or JMeter file changes. JMeter runs the exact same 5, 50, and 100 user tests again, and saves the new `.jtl` logs and `EXPLAIN` output.

8. **Build the table and charts (`scripts/generate_report.py` and `scripts/generate_chart.ps1`)**
   A Python script reads the raw `.jtl` CSV files, calculates the exact numbers (average, median, p95, p99, min, max, RPS, error %), and writes `results/summary.json`, `results/comparison_table.md`, and `results/before_vs_after_chart.svg`. A PowerShell script then renders `results/before_vs_after_chart.png`.

---

## 3. What Each Term Means

| Term | Simple Meaning |
| :--- | :--- |
| **Virtual Users (Threads)** | Simulated users sending requests at the same time (`5`, `50`, or `100`). |
| **Ramp-up Time** | How many seconds JMeter takes to start all users gradually instead of all in 1 millisecond. |
| **Average Latency** | Mean time one request took. Useful overview, but a few very slow requests can pull it up. |
| **p50 (Median)** | The middle request: half were faster than this number and half were slower. |
| **p95 Latency** | 95 out of 100 requests finished faster than this time; only the slowest 5% took longer. |
| **p99 / Max Latency** | Shows how bad the slowest requests get under heavy load. |
| **Throughput (RPS)** | Requests completed per second. Higher means the API handled more traffic. |
| **Error Rate (%)** | Percent of requests that failed HTTP `200` or the JSON check. Stayed **0.00%** in every run. |
| **JTL File** | JMeter's raw CSV log file with one row per request (`timeStamp`, `elapsed`, `success`). |
| **Composite Index** | A single database index built across multiple columns together. |
| **Leftmost Prefix Rule** | Put exact-match filters first (`customer_email`, `status`), then the sort column (`created_at DESC`). |

---

## 4. Real Benchmark Results (Before vs. After)

All numbers below come directly from the raw Apache JMeter `.jtl` files in [`results/before/`](results/before/) and [`results/after/`](results/after/).

**Test setup:** Same machine, same 10,000-row table, same Spring Boot JAR (`HikariCP max-pool-size=20`), same `jmeter/search_params.csv` (500 email/status pairs), same `.jmx` test plan, warm-up requests before each run, and `15s` per user level.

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

Raw files: [`results/summary.json`](results/summary.json) &middot; [`results/comparison_table.md`](results/comparison_table.md) &middot; [`results/before_vs_after_chart.svg`](results/before_vs_after_chart.svg) &middot; [`results/before/`](results/before/) &middot; [`results/after/`](results/after/)

---

## 5. Why the Database Got Faster (`EXPLAIN` Output)

This is the exact query inside [`OrderRepository.java`](app/src/main/java/com/orderapi/repository/OrderRepository.java):

```sql
SELECT id, order_number, customer_name, customer_email, status,
       category, city, payment_method, total_amount, notes, created_at
FROM orders
WHERE customer_email = ?
  AND status = ?
ORDER BY created_at DESC
LIMIT 20;
```

This is the only SQL change in [`db/03_add_index.sql`](db/03_add_index.sql):

```sql
CREATE INDEX idx_orders_email_status_created
ON orders (customer_email, status, created_at DESC);
```

Column order matters here (the Leftmost Prefix Rule):
1. `customer_email` comes first because it narrows 10,000 rows down to 20 rows (500 distinct emails).
2. `status` comes second because it narrows those 20 rows down to 4 rows (5 statuses).
3. `created_at DESC` comes last so the matching rows are already in newest-first order and MySQL skips sorting.

| MySQL `EXPLAIN` Field | What It Means | BEFORE ([`explain_before.txt`](results/before/explain_before.txt)) | AFTER ([`explain_after.txt`](results/after/explain_after.txt)) |
| :--- | :--- | :--- | :--- |
| `type` | How MySQL finds rows | `ALL` (full table scan) | **`ref`** (direct index lookup) |
| `key` | Which index was used | `NULL` (none) | **`idx_orders_email_status_created`** |
| `rows` | Rows examined | `9,864` est. (`10,000` actual) | **`4`** est. (`4` actual) |
| `Extra` | Extra work needed | `Using where; Using filesort` | **`NULL`** (no sorting step) |
| Optimizer Cost | Estimated cost | `1,043` | **`1.4`** |
| `EXPLAIN ANALYZE` | Actual SQL run time | **`28.0 ms`** | **`0.0493 ms`** (~568x faster) |

---

## 6. What Happened at 100 Users?

The 100-user result is worth explaining clearly instead of hiding:

- At **5 and 50 users**, the database was the main bottleneck. Removing the full table scan cut p95 latency by **90% to 93%** and pushed throughput up to **4,225.93 RPS**.
- At **100 concurrent users** with no pause between requests, **JMeter**, **Spring Boot** (Tomcat + `HikariCP max-pool-size=20`), and **MySQL 8** were all running on the same Windows laptop. Median (`p50`) still dropped from `32 ms` to `14 ms`, `p99` dropped from `1,821 ms` to `949 ms`, and max dropped from `6,935 ms` to `1,886 ms`. However, CPU contention between seconds 4 and 11 pushed `p95` up to `497 ms`. In the final second, throughput recovered to `2,593 req/s` at `5.4 ms` average.
- Once the database query was fast, the local machine became the bottleneck. In a real setup, JMeter runs on a separate machine from the API and database.

---

## 7. API Endpoints and Sample Response

| Method & Path | What It Does |
| :--- | :--- |
| `GET /api/health` | Returns `{"status": "UP"}` so scripts know the server is ready. |
| `GET /api/orders/stats` | Returns `{"totalOrders": 10000}` to confirm the database was seeded. |
| `GET /api/orders/search?email=...&status=...&limit=20` | Returns matching orders sorted newest first (`limit` is kept between `1` and `100`). |

Sample response:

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

## 8. Folder Structure

```text
orderapi-loadtest/
├── app/                              # Spring Boot 3.4 + MySQL 8 Order Search API
│   ├── Dockerfile                    # Multi-stage Docker build for hosting the API
│   ├── pom.xml                       # Java 21 + Web + JdbcTemplate + MySQL driver
│   └── src/
│       ├── main/java/com/orderapi/
│       │   ├── OrderApiApplication.java          # App entry point
│       │   ├── model/Order.java                  # Java record for one order row
│       │   ├── repository/OrderRepository.java   # SQL search query via JdbcTemplate
│       │   └── controller/OrderController.java   # REST endpoints & input validation
│       ├── main/resources/application.properties # DB URL, port, and HikariCP settings
│       └── test/java/com/orderapi/
│           └── OrderControllerTest.java          # 5 unit tests (no MySQL needed)
├── db/                               # SQL scripts
│   ├── 01_schema.sql                 # Creates `orders` table (no search index yet)
│   ├── 02_seed_orders.sql            # Inserts 10,000 realistic fake orders
│   ├── 03_add_index.sql              # Adds the single composite index (AFTER)
│   ├── 04_drop_index.sql             # Drops the index to reset back to BEFORE
│   └── 05_explain_queries.sql        # Runs EXPLAIN and EXPLAIN ANALYZE
├── jmeter/
│   ├── order_search_load_test.jmx    # JMeter 5.6.3 test plan
│   └── search_params.csv             # 500 (email, status) search pairs
├── scripts/
│   ├── run_benchmark.ps1             # Runs the full BEFORE -> Index -> AFTER test
│   ├── generate_search_csv.py        # Regenerates jmeter/search_params.csv
│   ├── generate_report.py            # Parses .jtl CSVs into JSON, table & SVG chart
│   └── generate_chart.ps1            # Renders PNG chart (Windows System.Drawing)
├── results/                          # Saved outputs from the executed run
│   ├── before/                       # explain_before.txt, results_{5,50,100}.jtl
│   ├── after/                        # explain_after.txt, results_{5,50,100}.jtl
│   ├── summary.json                  # Exact metrics (avg, p50, p95, p99, max, RPS)
│   ├── comparison_table.md           # Generated Markdown comparison table
│   ├── before_vs_after_chart.svg     # Vector chart
│   └── before_vs_after_chart.png     # PNG chart shown at the top of this README
├── docs/                             # Live GitHub Pages dashboard
│   ├── index.html                    # Interactive results & row-scan simulator
│   ├── styles.css
│   ├── app.js
│   └── data/                         # Copies of summary.json, charts & EXPLAIN files
├── .gitignore
├── LICENSE
└── README.md
```

---

## 9. How to Run It Locally

### What You Need
- **Java 21** and **Apache Maven 3.9+**
- **MySQL Server 8.0**
- **Apache JMeter 5.6.3**
- **Python 3.10+** (standard library only, no extra packages needed)

### Step 1: Clone and Run Unit Tests
```powershell
git clone https://github.com/Sowmya14aa/orderapi-loadtest.git
cd orderapi-loadtest/app
mvn test package
```
Runs 5 unit tests in `OrderControllerTest.java` (no database needed) and builds `target/orderapi-loadtest-1.0.0.jar`.

### Step 2: Run the Full Before vs. After Benchmark
`scripts/run_benchmark.ps1` starts a temporary isolated MySQL 8 instance (it does not touch your existing MySQL databases), seeds 10,000 orders, captures `EXPLAIN`, runs JMeter at 5, 50, and 100 users before and after adding the index, generates the table and charts, and cleans up automatically:

```powershell
cd ..
powershell -ExecutionPolicy Bypass -File scripts/run_benchmark.ps1 `
  -MySqlBin "C:\Program Files\MySQL\MySQL Server 8.0\bin" `
  -JavaHome "C:\path\to\jdk-21" `
  -JMeterHome "C:\path\to\apache-jmeter-5.6.3" `
  -PythonExe "python" `
  -DurationSec 15
```

### Step 3: Regenerate the Table and Charts
```powershell
python scripts/generate_report.py
powershell -ExecutionPolicy Bypass -File scripts/generate_chart.ps1
```

---

## 10. Live Deployment

- **Live Dashboard (GitHub Pages):** https://sowmya14aa.github.io/orderapi-loadtest/
  - Served straight from `main` / `/docs`.
  - Lets you switch between **5, 50, and 100 users**, toggle chart metrics (`Avg`, `p50`, `p95`, `p99`, `Max`, `RPS`), watch the **row-scan simulator**, and inspect raw MySQL `EXPLAIN` output.
- **Backend API (Docker):**
  - Build and run [`app/Dockerfile`](app/Dockerfile) on any container host (Render, Railway, Fly.io, etc.) with a MySQL 8 database initialized using `db/01_schema.sql`, `db/02_seed_orders.sql`, and `db/03_add_index.sql`.
  - Pass `DB_URL`, `DB_USER`, `DB_PASSWORD`, and `SERVER_PORT` as environment variables.

---

## 11. Trade-offs and Next Steps

- **Downside of indexes:** Each index takes extra disk/memory and makes `INSERT`, `UPDATE`, and `DELETE` slightly slower because MySQL has to update the index too. Only add indexes for queries that actually need them.
- **What to test next:**
  - Run JMeter on a separate machine from the API and MySQL server to remove CPU contention at 100+ users.
  - Try larger datasets (100k to 1M+ rows) and longer soak tests (30 minutes) to check memory usage over time.
  - Tune the HikariCP connection pool size and compare results under high concurrency.

---

## 12. License

MIT License — see [`LICENSE`](LICENSE).
