"""Generate the fictional, multi-tenant banking datasets for the project.

Every value is invented. Tenants use Microsoft's fictional company names (Northwind, Contoso,
Fabrikam); emails use example.com; IFSC codes start with FAKE. Data-quality problems are planted
on purpose (duplicates, nulls, bad dates, orphan keys, wrong case...) for the Silver layer to fix.

Seeded random generator: running it again produces exactly the same files.

Usage:  python scripts/generate_datasets.py datasets
"""
import csv, json, os, random, sys
from datetime import date, datetime, timedelta

random.seed(2026)
OUT = sys.argv[1] if len(sys.argv) > 1 else "datasets"

TENANTS = [
    {"tenant_id": "T001", "tenant_name": "Northwind Bank", "home_city": "Pune",      "plan": "ENTERPRISE", "onboarded_date": "2021-04-01", "status": "ACTIVE"},
    {"tenant_id": "T002", "tenant_name": "Contoso Bank",   "home_city": "Bengaluru", "plan": "STANDARD",   "onboarded_date": "2022-09-15", "status": "ACTIVE"},
    {"tenant_id": "T003", "tenant_name": "Fabrikam Bank",  "home_city": "Hyderabad", "plan": "STANDARD",   "onboarded_date": "2024-01-10", "status": "ACTIVE"},
]
FIRST = ["Aarav", "Vivaan", "Aditya", "Vihaan", "Arjun", "Sai", "Reyansh", "Krishna", "Ishaan", "Rohan", "Ananya", "Diya", "Aadhya", "Saanvi",
         "Pari", "Myra", "Anika", "Navya", "Kiara", "Riya", "Rahul", "Priya", "Amit", "Sneha", "Karan", "Pooja", "Nikhil", "Meera", "Varun", "Kavya"]
LAST = ["Sharma", "Verma", "Patel", "Iyer", "Reddy", "Nair", "Gupta", "Kulkarni", "Deshmukh", "Joshi", "Mehta", "Shah", "Rao", "Pillai", "Bose", "Das"]
CITIES = {"T001": [("Pune", "Maharashtra"), ("Mumbai", "Maharashtra"), ("Nashik", "Maharashtra"), ("Nagpur", "Maharashtra"), ("Aurangabad", "Maharashtra"), ("Kolhapur", "Maharashtra")],
          "T002": [("Bengaluru", "Karnataka"), ("Mysuru", "Karnataka"), ("Mangaluru", "Karnataka"), ("Chennai", "Tamil Nadu"), ("Coimbatore", "Tamil Nadu"), ("Hubballi", "Karnataka")],
          "T003": [("Hyderabad", "Telangana"), ("Warangal", "Telangana"), ("Vijayawada", "Andhra Pradesh"), ("Visakhapatnam", "Andhra Pradesh"), ("Guntur", "Andhra Pradesh"), ("Nizamabad", "Telangana")]}
CHANNELS = ["ATM", "UPI", "NEFT", "IMPS", "BRANCH", "NETBANKING", "POS"]
MERCHANTS = [("Flipkart", "SHOPPING"), ("Amazon", "SHOPPING"), ("Swiggy", "FOOD"), ("Zomato", "FOOD"), ("BigBasket", "GROCERY"),
             ("IndianOil", "FUEL"), ("MakeMyTrip", "TRAVEL"), ("IRCTC", "TRAVEL"), ("Apollo Pharmacy", "HEALTH"), ("PVR Cinemas", "ENTERTAINMENT")]
START, END = datetime(2026, 1, 1), datetime(2026, 3, 31, 23, 59)


def d(s): return datetime.strptime(s, "%Y-%m-%d").date()
def rdate(a, b): return a + timedelta(days=random.randint(0, (b - a).days))
def rts(a=START, b=END): return a + timedelta(minutes=random.randint(0, int((b - a).total_seconds() // 60)))
def fmt(ts): return ts.strftime("%Y-%m-%d %H:%M:%S")


branches, customers, accounts, loans, cards, card_txn, txns_by_file, payments = [], [], [], [], [], [], {}, []
acc_index = {}  # (tenant, account_id) -> customer_id

for t in TENANTS:
    tid = t["tenant_id"]
    # ---------------- branches: 6 per tenant ----------------
    tb = []
    for i, (city, state) in enumerate(CITIES[tid], start=1):
        tb.append({"tenant_id": tid, "branch_id": f"BR{i:03d}", "branch_name": f"{city} Branch", "city": city, "state": state,
                   "ifsc_code": f"FAKE{tid[1:]}{i:04d}", "opened_date": str(rdate(d("2008-01-01"), d("2021-12-31"))),
                   "manager_name": f"{random.choice(FIRST)} {random.choice(LAST)}",
                   "updated_at": fmt(datetime(2025, 12, 31, 18, 0) - timedelta(days=random.randint(0, 300)))})
    branches += tb
    bids = [b["branch_id"] for b in tb]

    # ---------------- customers: 200 per tenant (IDs restart per tenant!) ----------------
    tc = []
    for i in range(1, 201):
        fn, ln = random.choice(FIRST), random.choice(LAST); city, state = random.choice(CITIES[tid])
        created = rdate(d("2016-01-01"), d("2025-12-31"))
        tc.append({"tenant_id": tid, "customer_id": f"C{i:05d}", "first_name": fn, "last_name": ln,
                   "date_of_birth": str(rdate(d("1955-01-01"), d("2005-12-31"))), "gender": random.choice(["M", "F"]),
                   "email": f"{fn.lower()}.{ln.lower()}.{tid.lower()}{i}@example.com", "phone": f"+91-9{random.randint(100000000, 999999999)}",
                   "city": city, "state": state, "segment": random.choices(["RETAIL", "PREMIUM", "CORPORATE"], [70, 22, 8])[0],
                   "kyc_status": random.choices(["VERIFIED", "PENDING", "REJECTED"], [86, 11, 3])[0], "home_branch_id": random.choice(bids),
                   "created_at": f"{created} 10:00:00",
                   "updated_at": fmt(datetime.combine(created, datetime.min.time()) + timedelta(days=random.randint(0, 400), hours=11))})
    for c in tc:  # keep updated_at within 2025
        if c["updated_at"] > "2025-12-31 23:59:59": c["updated_at"] = "2025-12-31 12:00:00"
    customers += tc
    cids = [c["customer_id"] for c in tc]

    # ---------------- accounts: 300 per tenant ----------------
    ta = []
    for i in range(1, 301):
        atype = random.choices(["SAVINGS", "CURRENT", "SALARY", "FIXED_DEPOSIT"], [55, 20, 15, 10])[0]
        cid = cids[(i - 1) % 200] if i <= 200 else random.choice(cids)
        ta.append({"tenant_id": tid, "account_id": f"A{i:06d}", "customer_id": cid, "branch_id": random.choice(bids), "account_type": atype,
                   "currency": "INR", "open_date": str(rdate(d("2016-01-01"), d("2025-12-31"))),
                   "status": random.choices(["ACTIVE", "DORMANT", "CLOSED"], [86, 9, 5])[0],
                   "current_balance": round(random.uniform(500, 1000000 if atype == "FIXED_DEPOSIT" else 250000), 2),
                   "interest_rate": {"SAVINGS": 3.5, "CURRENT": 0.0, "SALARY": 3.0, "FIXED_DEPOSIT": 7.1}[atype],
                   "updated_at": fmt(datetime(2025, 12, 31, 20, 0) - timedelta(minutes=random.randint(0, 60 * 24 * 200)))})
    accounts += ta
    for a in ta: acc_index[(tid, a["account_id"])] = a["customer_id"]
    open_acc = [a["account_id"] for a in ta if a["status"] != "CLOSED"]

    # ---------------- loans: 50 per tenant ----------------
    for i in range(1, 51):
        ltype = random.choices(["HOME", "PERSONAL", "AUTO", "EDUCATION", "BUSINESS"], [30, 30, 20, 10, 10])[0]
        principal = round({"HOME": random.uniform(1.5e6, 9e6), "PERSONAL": random.uniform(5e4, 1.5e6), "AUTO": random.uniform(3e5, 2.5e6),
                           "EDUCATION": random.uniform(2e5, 3e6), "BUSINESS": random.uniform(5e5, 1e7)}[ltype], 2)
        tenure = random.choice([12, 24, 36, 60, 120, 180, 240]); rate = {"HOME": 8.5, "PERSONAL": 12.5, "AUTO": 9.2, "EDUCATION": 10.0, "BUSINESS": 11.0}[ltype]
        start = rdate(d("2019-01-01"), d("2025-12-31")); r = rate / 1200
        emi = round(principal * r * (1 + r) ** tenure / ((1 + r) ** tenure - 1), 2)
        paid = min(tenure, max(0, (2026 - start.year) * 12 - start.month + 1))
        loans.append({"tenant_id": tid, "loan_id": f"L{i:05d}", "customer_id": random.choice(cids), "branch_id": random.choice(bids), "loan_type": ltype,
                      "principal_amount": principal, "interest_rate": rate, "tenure_months": tenure, "start_date": str(start), "emi_amount": emi,
                      "outstanding_amount": round(max(0, principal - emi * paid * 0.6), 2),
                      "loan_status": random.choices(["ACTIVE", "CLOSED", "DEFAULTED", "NPA"], [76, 14, 7, 3])[0],
                      "days_past_due": random.choices([0, random.randint(1, 30), random.randint(31, 90), random.randint(91, 365)], [80, 10, 6, 4])[0],
                      "updated_at": fmt(datetime(2025, 12, 31, 21, 0) - timedelta(minutes=random.randint(0, 60 * 24 * 120)))})

    # ---------------- cards (on Azure SQL card platform) ----------------
    for n, cid in enumerate(random.sample(cids, 50), start=1):
        cards.append((tid, f"CARD{tid[1:]}{n:04d}", cid))

    # ---------------- core-ledger transactions: monthly CSV files per tenant ----------------
    for month in (1, 2, 3):
        rows = []
        m_start = datetime(2026, month, 1); m_end = datetime(2026, month + 1, 1) - timedelta(minutes=1) if month < 12 else END
        for i in range(500):
            ttype = random.choices(["DEPOSIT", "WITHDRAWAL", "TRANSFER_OUT", "TRANSFER_IN"], [30, 30, 25, 15])[0]
            ch = random.choice(CHANNELS if ttype != "DEPOSIT" else ["ATM", "BRANCH", "NEFT", "UPI"])
            amt = round(random.choice([random.uniform(100, 5000), random.uniform(5000, 50000), random.uniform(5e4, 3e5)]), 2)
            rows.append({"tenant_id": tid, "transaction_id": f"T{month}{i + 1:05d}", "account_id": random.choice(open_acc),
                         "transaction_ts": fmt(rts(m_start, m_end)), "transaction_type": ttype, "amount": amt, "currency": "INR", "channel": ch,
                         "counterparty_account": random.choice(open_acc) if ttype.startswith("TRANSFER") else "",
                         "status": random.choices(["SUCCESS", "FAILED", "REVERSED"], [94, 4, 2])[0],
                         "description": f"{ttype.title().replace('_', ' ')} via {ch}"})
        rows.sort(key=lambda r: r["transaction_ts"])
        txns_by_file[f"transactions_{tid}_2026-{month:02d}.csv"] = rows

# ---------------- card transactions (Azure SQL, CDC source) ----------------
for i in range(1, 1501):
    tid, card_id, cid = random.choice(cards); m, cat = random.choice(MERCHANTS); ts = rts()
    card_txn.append({"tenant_id": tid, "card_txn_id": f"CT{i:07d}", "card_id": card_id, "customer_id": cid, "txn_ts": fmt(ts),
                     "merchant_name": m, "merchant_category": cat, "amount": round(random.uniform(99, 45000), 2), "currency": "INR",
                     "city": random.choice(CITIES[tid])[0], "status": random.choices(["APPROVED", "DECLINED"], [95, 5])[0],
                     "is_international": random.choices(["N", "Y"], [96, 4])[0]})
card_txn.sort(key=lambda r: r["txn_ts"])

# ---------------- payment events (JSON Lines, arrive through an Azure Function into Cosmos DB) ----------------
open_accounts = [(a["tenant_id"], a["account_id"]) for a in accounts if a["status"] != "CLOSED"]
for i in range(1, 601):
    tid, acc = random.choice(open_accounts); kind = random.choices(["BILL_PAYMENT", "LOAN_EMI", "CARD_BILL"], [50, 30, 20])[0]
    payee = {"BILL_PAYMENT": random.choice(["MSEDCL Electricity", "Airtel Postpaid", "Jio Fiber", "Mahanagar Gas", "LIC Premium"]),
             "LOAN_EMI": random.choice([l["loan_id"] for l in loans if l["tenant_id"] == tid]),
             "CARD_BILL": random.choice([c[1] for c in cards if c[0] == tid])}[kind]
    payments.append({"id": f"P{i:06d}", "tenantId": tid, "eventType": "PaymentCompleted", "paymentType": kind,
                     "eventTime": rts().strftime("%Y-%m-%dT%H:%M:%SZ"),
                     "payer": {"customerId": acc_index[(tid, acc)], "accountId": acc}, "payee": {"reference": payee},
                     "amount": {"value": round(random.uniform(200, 60000), 2), "currency": "INR"},
                     "mode": random.choice(["UPI", "NETBANKING", "AUTO_DEBIT", "NEFT"]),
                     "status": random.choices(["SUCCESS", "FAILED", "PENDING"], [90, 6, 4])[0], "schemaVersion": 1})
payments.sort(key=lambda p: p["eventTime"])

# =============== planted data-quality problems ===============
def tfind(rows, tid, key, val): return next(r for r in rows if r["tenant_id"] == tid and r[key] == val)
# branches
tfind(branches, "T002", "branch_id", "BR004")["manager_name"] = ""                        # missing manager
branches.append(dict(tfind(branches, "T001", "branch_id", "BR003")))                       # exact duplicate
# customers
tfind(customers, "T001", "customer_id", "C00005")["email"] = "not-an-email"
tfind(customers, "T001", "customer_id", "C00010")["email"] = ""
tfind(customers, "T001", "customer_id", "C00020")["date_of_birth"] = "1990-02-30"          # impossible date
tfind(customers, "T002", "customer_id", "C00025")["date_of_birth"] = "2030-05-01"          # future
c = tfind(customers, "T002", "customer_id", "C00030"); c["first_name"] = "  rahul "; c["last_name"] = "SHARMA "
tfind(customers, "T003", "customer_id", "C00035")["gender"] = "Male"
tfind(customers, "T003", "customer_id", "C00040")["gender"] = ""
tfind(customers, "T001", "customer_id", "C00045")["kyc_status"] = "verified"
tfind(customers, "T002", "customer_id", "C00050")["home_branch_id"] = "BR999"              # orphan FK
tfind(customers, "T003", "customer_id", "C00055")["date_of_birth"] = "15/08/1985"          # other format
customers.append(dict(tfind(customers, "T001", "customer_id", "C00060")))                  # exact duplicate
dup = dict(tfind(customers, "T002", "customer_id", "C00065")); dup["phone"] = "+91-9000000001"; dup["updated_at"] = "2025-12-31 23:00:00"
customers.append(dup)                                                                       # same key, newer version
customers.append({**tfind(customers, "T003", "customer_id", "C00070"), "tenant_id": "", "first_name": "NoTenant"})  # missing tenant!
# accounts
tfind(accounts, "T001", "account_id", "A000008")["customer_id"] = "C99999"                 # orphan
tfind(accounts, "T002", "account_id", "A000018")["current_balance"] = -2500.00
tfind(accounts, "T003", "account_id", "A000028")["account_type"] = "savings "
tfind(accounts, "T001", "account_id", "A000038")["status"] = ""
tfind(accounts, "T002", "account_id", "A000048")["currency"] = "USD"
tfind(accounts, "T003", "account_id", "A000058")["open_date"] = "2026-13-01"
accounts.append(dict(tfind(accounts, "T001", "account_id", "A000078")))
# loans
tfind(loans, "T001", "loan_id", "L00006")["customer_id"] = "C88888"
tfind(loans, "T002", "loan_id", "L00016")["principal_amount"] = -500000
tfind(loans, "T003", "loan_id", "L00026")["interest_rate"] = ""
l = tfind(loans, "T001", "loan_id", "L00036"); l["outstanding_amount"] = round(l["principal_amount"] * 2, 2)
tfind(loans, "T002", "loan_id", "L00046")["start_date"] = "2031-01-01"
# transaction files
f = txns_by_file["transactions_T001_2026-01.csv"]
f[11]["amount"] = -abs(f[11]["amount"]); f[21]["amount"] = 0; f[31]["amount"] = ""; f[41]["account_id"] = "A999999"
f[61]["transaction_ts"] = "2026-01-32 10:15:00"; f[71]["transaction_ts"] = "15-01-2026 09:30"; f[81]["transaction_type"] = "deposit"
f[91]["transaction_type"] = "UNKNOWN"; f[101]["amount"] = "1,250.50"; f[111]["currency"] = ""
for k in (121, 131, 141): f.append(dict(f[k]))                                            # exact duplicates
f = txns_by_file["transactions_T002_2026-02.csv"]
late = dict(f[171]); late["status"] = "REVERSED"; f.append(late)                           # same id, status changed
f[201]["tenant_id"] = "T003"                                                                # row in the wrong tenant's file!
# card transactions
card_txn[3]["amount"] = -1200; card_txn[13]["merchant_category"] = ""; card_txn[23]["customer_id"] = "C77777"
card_txn[43]["status"] = "approved"; card_txn[53]["amount"] = "abc"
# payment events
payments[7]["amount"]["value"] = -300; payments[17]["payer"]["accountId"] = None; payments[27]["eventTime"] = "2026/02/10 10:00"
payments[37]["status"] = "success"; del payments[47]["mode"]; payments[57]["amount"] = {"value": "NaN", "currency": "INR"}
payments.append(json.loads(json.dumps(payments[67])))                                      # duplicate event (at-least-once delivery)
p = json.loads(json.dumps(payments[77])); p["schemaVersion"] = 2; p["channelDevice"] = "MOBILE_APP"; payments[77] = p  # schema drift

# =============== write files ===============
def write_csv(path, rows):
    full = os.path.join(OUT, path); os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()), lineterminator="\n"); w.writeheader(); w.writerows(rows)
    print(f"{path}: {len(rows)} rows")

write_csv("tenants.csv", TENANTS)
write_csv("postgres/branches.csv", branches)
write_csv("postgres/customers.csv", customers)
write_csv("postgres/accounts.csv", accounts)
write_csv("postgres/loans.csv", loans)
write_csv("azure_sql/card_transactions.csv", card_txn)
for name, rows in sorted(txns_by_file.items()):
    write_csv(f"files/transactions/{name}", rows)
os.makedirs(os.path.join(OUT, "events"), exist_ok=True)
with open(os.path.join(OUT, "events", "payment_events.jsonl"), "w", encoding="utf-8", newline="\n") as fh:
    for p in payments: fh.write(json.dumps(p) + "\n")
print(f"events/payment_events.jsonl: {len(payments)} events")
