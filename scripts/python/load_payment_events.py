"""Load the payment events into Cosmos DB, then compare a point read with queries (Module 5).

    python3 scripts/python/load_payment_events.py <cosmos-account-endpoint> [events.jsonl]
    python3 scripts/python/load_payment_events.py <cosmos-account-endpoint> --count   (read-only: documents per tenant)

- Signs in with your Azure identity (DefaultAzureCredential: in Cloud Shell that's
  your az login). No account key is used or needed: the setup script gives you
  the "Cosmos DB Built-in Data Contributor" role on the account instead.
- UPSERTs every line of datasets/events/payment_events.jsonl into
  payments/payment_events. Upsert = insert, or replace the document with the
  same id in the same partition. So a duplicated event, or running the script
  twice, never creates a second copy (idempotent).
- Cosmos DB stores the documents as they are: the v2 event with an extra field
  and the event with a missing field are both fine (schema-on-read). Checking
  amounts and codes is the Silver layer's job (Module 10).
- Then it prints the Request Units (RU) of three ways to read data, so you can
  see why the partition key matters.

Needs:  pip install --user azure-cosmos azure-identity
"""
import json
import sys
import time
from collections import Counter

from azure.cosmos import CosmosClient, PartitionKey  # noqa: F401  (PartitionKey: see the theory page)
from azure.cosmos.exceptions import CosmosHttpResponseError
from azure.identity import DefaultAzureCredential

DATABASE = "payments"
CONTAINER = "payment_events"
DEFAULT_FILE = "datasets/events/payment_events.jsonl"
RBAC_RETRIES = 10          # a new role assignment can take a few minutes to work


def request_charge(container) -> float:
    """RU charged for the last operation on this container."""
    headers = container.client_connection.last_response_headers
    return float(headers.get("x-ms-request-charge", 0))


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit("usage: load_payment_events.py <cosmos-account-endpoint> [events.jsonl]")
    endpoint = sys.argv[1]
    count_only = len(sys.argv) > 2 and sys.argv[2] == "--count"
    path = sys.argv[2] if len(sys.argv) > 2 and not count_only else DEFAULT_FILE

    client = CosmosClient(endpoint, credential=DefaultAzureCredential())
    container = client.get_database_client(DATABASE).get_container_client(CONTAINER)

    with open(path, encoding="utf-8") as f:
        events = [json.loads(line) for line in f if line.strip()]
    if count_only:
        tenants = sorted({e["tenantId"] for e in events if e.get("tenantId")})
        counts = {t: list(container.query_items("SELECT VALUE COUNT(1) FROM c", partition_key=t))[0] for t in tenants}
        print(" ".join(f"{t}={n}" for t, n in counts.items()), f"total={sum(counts.values())}")
        return
    print(f"read     : {len(events)} events from {path}")

    # Wait until our data-plane role works (403 = not yet).
    for attempt in range(1, RBAC_RETRIES + 1):
        try:
            container.read()
            break
        except CosmosHttpResponseError as err:
            if err.status_code != 403 or attempt == RBAC_RETRIES:
                raise
            print(f"  waiting for the Cosmos DB data role to take effect ({attempt}/{RBAC_RETRIES})...")
            time.sleep(30)

    total_ru = 0.0
    skipped = []
    for event in events:
        if not event.get("id") or not event.get("tenantId"):
            # Without an id or a partition key value, Cosmos DB can't store it.
            skipped.append(event.get("id", "(no id)"))
            continue
        container.upsert_item(event)
        total_ru += request_charge(container)
    print(f"upserted : {len(events) - len(skipped)} events, {total_ru:,.0f} RU in total")
    if skipped:
        print(f"skipped  : {len(skipped)} without id or tenantId: {', '.join(skipped)}")

    # What is in the container now?
    # One single-partition COUNT per tenant (the partition key value).
    per_tenant = {}
    for tenant in sorted({e["tenantId"] for e in events if e.get("tenantId")}):
        per_tenant[tenant] = list(container.query_items(
            "SELECT VALUE COUNT(1) FROM c", partition_key=tenant))[0]
    stored = sum(per_tenant.values())
    print(f"stored   : {stored} documents  " + "  ".join(f"{t}={n}" for t, n in per_tenant.items()))
    dup = [i for i, n in Counter(e.get("id") for e in events).items() if n > 1]
    if dup:
        print(f"note     : id {', '.join(dup)} appears more than once in the file; upsert kept one document per id")

    # Three ways to read: compare the RU cost.
    print("\nRequest units (RU) for three ways to read:")
    sample = next(e for e in events if e.get("id") and e.get("tenantId"))
    container.read_item(item=sample["id"], partition_key=sample["tenantId"])
    print(f"  point read (id + partition key)        : {request_charge(container):6.2f} RU")
    list(container.query_items("SELECT * FROM c WHERE c.status = @s",
                               parameters=[{"name": "@s", "value": sample["status"]}],
                               partition_key=sample["tenantId"]))
    print(f"  {'query inside ONE partition (' + sample['tenantId'] + ')':<39}: {request_charge(container):6.2f} RU")
    list(container.query_items("SELECT * FROM c WHERE c.status = @s",
                               parameters=[{"name": "@s", "value": sample["status"]}],
                               enable_cross_partition_query=True))
    print(f"  cross-partition query (all tenants)    : {request_charge(container):6.2f} RU (last page)")


if __name__ == "__main__":
    main()
