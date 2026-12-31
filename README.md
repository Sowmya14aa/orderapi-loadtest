# OrderAPI LoadTest

**Live dashboard:** https://sowmya14aa.github.io/orderapi-loadtest/

A simple order search API built with **Spring Boot**, **MySQL 8**, and **Apache JMeter 5.6.3**.

It has 10,000 orders in MySQL. I tested the search endpoint with 5, 50, and 100 users at the same time — first **without** an index, and then **with** one composite index — and saved the results.

![Before vs After Chart](results/before_vs_after_chart.png)

## Tools Used

- Java 21 + Spring Boot 3.4
- MySQL 8
- Apache JMeter 5.6.3
- Python 3 (for generating the table and SVG chart)

## API Endpoints

- `GET /api/health` — checks if the API is running
- `GET /api/orders/stats` — shows total number of orders (`10000`)
- `GET /api/orders/search?email=...&status=...&limit=20` — searches orders by email and status, newest first

## SQL Change Made

Before the index, MySQL checked all **10,000 rows** on every search (`28.0 ms`).

After adding this one index in `db/03_add_index.sql`, MySQL checked only **4 rows** (`0.0493 ms`):

```sql
CREATE INDEX idx_orders_email_status_created
ON orders (customer_email, status, created_at DESC);
```

## Results (Before vs. After)

Each test ran for 15 seconds with 5, 50, and 100 users using `jmeter/order_search_load_test.jmx` and `jmeter/search_params.csv`.

| Users | Metric | Before (No Index) | After (With Index) |
| ---: | :--- | ---: | ---: |
| 5 | Avg Time | 15.41 ms | 1.20 ms |
| 5 | p95 Time | 20.00 ms | 2.00 ms |
| 5 | Requests/sec | 303.07 | 3545.40 |
| 5 | Errors | 0% | 0% |
| 50 | Avg Time | 72.47 ms | 9.58 ms |
| 50 | p95 Time | 263.00 ms | 18.00 ms |
| 50 | Requests/sec | 576.15 | 4225.93 |
| 50 | Errors | 0% | 0% |
| 100 | Avg Time | 109.19 ms | 96.56 ms |
| 100 | p95 Time | 369.00 ms | 497.00 ms |
| 100 | Requests/sec | 591.17 | 607.14 |
| 100 | Errors | 0% | 0% |

At 100 users, JMeter, Spring Boot, and MySQL were all running on the same laptop, so CPU limits slowed down the 95th percentile. Full raw files are in [`results/`](results/).

## Folder Structure

```text
orderapi-loadtest/
├── app/       # Spring Boot API and unit tests (+ Dockerfile)
├── db/        # SQL files: schema, 10,000 rows seed, add/drop index, EXPLAIN
├── jmeter/    # JMeter test plan and CSV search data
├── scripts/   # Scripts to run the benchmark and build charts
├── results/   # Real JMeter .jtl files, EXPLAIN output, table, and charts
└── docs/      # Live GitHub Pages dashboard
```

## How to Run

1. **Build and test the API**
   ```powershell
   cd app
   mvn test package
   ```

2. **Run the full benchmark (before and after)**
   ```powershell
   cd ..
   powershell -ExecutionPolicy Bypass -File scripts/run_benchmark.ps1 `
     -MySqlBin "C:\Program Files\MySQL\MySQL Server 8.0\bin" `
     -JavaHome "C:\path\to\jdk-21" `
     -JMeterHome "C:\path\to\apache-jmeter-5.6.3" `
     -PythonExe "python" `
     -DurationSec 15
   ```

3. **Rebuild table and charts**
   ```powershell
   python scripts/generate_report.py
   powershell -ExecutionPolicy Bypass -File scripts/generate_chart.ps1
   ```

## License

MIT — see [LICENSE](LICENSE).
