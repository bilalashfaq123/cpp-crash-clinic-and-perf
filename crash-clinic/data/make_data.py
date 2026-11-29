"""Regenerate accounts.csv and transfers.csv (deterministic, fictional data)."""
import random
from pathlib import Path

HERE = Path(__file__).resolve().parent
rng = random.Random(2026)

owners = [
    "Harbor Street Bakery Ltd", "Juniper Logistics GmbH", "Ana Lucia Ferreira",
    "Northgate Dental Clinic", "Tomasz Wieczorek", "Blue Kettle Coffee Co",
    "Riverside Climbing Gym", "Mei Lin Okafor", "Oakfield Print Studio",
    "Copperline Electrical", "Samir Haddad", "Lakeshore Veterinary Group",
]

accounts = [(1001 + i, name, rng.randint(8_000_00, 2_400_000_00)) for i, name in enumerate(owners)]
with open(HERE / "accounts.csv", "w", newline="\n") as f:
    f.write("id,owner,balance\n")
    for acc_id, owner, cents in accounts:
        f.write(f"{acc_id},{owner},{cents // 100}.{cents % 100:02d}\n")

memos = [
    "invoice {n} settlement", "monthly rent for unit {n}", "payroll batch {n}",
    "supplier refund ref {n}", "equipment lease payment {n}", "consulting fee for project {n}",
]
ids = [a[0] for a in accounts]
with open(HERE / "transfers.csv", "w", newline="\n") as f:
    f.write("from,to,amount,memo\n")
    for _ in range(400):
        src, dst = rng.sample(ids, 2)
        cents = rng.randint(50_00, 25_000_00)
        memo = rng.choice(memos).format(n=rng.randint(1000, 9999))
        f.write(f"{src},{dst},{cents // 100}.{cents % 100:02d},{memo}\n")
