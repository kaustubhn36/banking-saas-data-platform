# AI Prompt Log

A record of how AI assistants were used in this project: what was asked, what came back, what was wrong, and what was changed. It shows the judgement behind the code, which is exactly what the "AI-assisted engineering" skill means.

**Rules for every entry**

- Never paste secrets, real customer data or company code into a prompt, or into this log.
- Record the problems you found **before** fixing them, even small ones.
- Keep entries short: 5–10 lines each.

**Entry format**

| Field | What to write |
|---|---|
| Date · Module | When, and which module |
| Tool | Copilot, Claude, ChatGPT, ... |
| Prompt | What you asked (shortened) |
| Result | What it produced, in one line |
| Problems found | Checklist items that failed: correctness, edge cases, **multi-tenancy**, incremental logic, **security**, performance, hallucination |
| Fix | What you changed and why |
| Lesson | One sentence you'd tell another engineer |

---

## Example entry (Module 1 exercise)

| Field | Value |
|---|---|
| Date · Module | 2026-12 · Module 1 |
| Tool | AI chat assistant |
| Prompt | "Write SQL to count accounts per customer, joining customers and accounts." |
| Result | `JOIN accounts a ON a.customer_id = c.customer_id`, grouped by `customer_id` |
| Problems found | **Multi-tenancy:** `customer_id` repeats in every bank, so `C00001` joined to the accounts of all three banks and the counts were roughly 3× too high |
| Fix | Joined and grouped on `tenant_id` **and** `customer_id` |
| Lesson | In a multi-tenant system, the tenant column is part of every key, join and group-by |

---

## My entries

Add yours below, newest first.
