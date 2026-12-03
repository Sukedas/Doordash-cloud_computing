# First Floci run (Linux sandbox, 3 Dec 2026, 15:00 – 15:41 UTC) — archive

These files are the evidence of the **first** execution of the slice on Floci 2.6.0. That run used a Linux
sandbox without registry access: locally built Lambda and PostgreSQL images (`prototype/floci/offline-images/`,
PostgreSQL with TLS on, `DB_SSL=require`) and OpenTofu instead of Terraform.

It is kept because it is the source of **finding F9**: `02_load_test.md` was measured *before* the event-routing
change (every outbox event went to the merchant queue; asynchronous completion p95 57.4 s), and
`06_load_test_after_f9.md` is the re-run of the same load test after the change (p95 50.1 s).
`00_deployment_pre_drills.md` and `00_deployment.md` are the state before and after its drills.

The evidence embedded in the reports (`delivery_4/evidence/floci/*.md`, one level up) comes from the
**second** run, on a Windows 11 workstation with Docker Desktop, the stock Floci images and Terraform 1.17
(3 Dec 2026, 16:52 – 17:47 UTC), with F9 and F11 already in the code. Both runs gave the same functional
result: every failed first attempt recovered with its original Idempotency-Key, 0 lost orders and 0 duplicate
payment intents.
