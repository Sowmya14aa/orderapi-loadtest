"""
Generates jmeter/search_params.csv with 500 diverse (email, status) pairs
matching the 10,000 orders seeded by db/02_seed_orders.sql.
"""

from pathlib import Path

STATUSES = ["PENDING", "PROCESSING", "SHIPPED", "DELIVERED", "CANCELLED"]
OUTPUT_PATH = Path(__file__).resolve().parent.parent / "jmeter" / "search_params.csv"


def main() -> None:
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    with OUTPUT_PATH.open("w", encoding="utf-8", newline="\n") as f:
        f.write("email,status\n")
        for i in range(1, 501):
            email = f"customer_{i:03d}@shopmail.test"
            status = STATUSES[(i - 1) % len(STATUSES)]
            f.write(f"{email},{status}\n")
    print(f"Wrote 500 rows to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
