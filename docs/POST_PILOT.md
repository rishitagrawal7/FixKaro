# Deferred to after the pilot

Decided 2026-12-10. Not built for the Gwalior pilot; revisit with pilot data.

| Item | Why not now | What it needs |
|---|---|---|
| Priced add-ons (extra items chosen at booking, priced by the server) | Needs new booking add-on lines in the database, which is a schema change and needs approval. Extra work found on site is already covered by the worker's extra-work quote that the customer approves. | Schema for add-on lines, server-side pricing, coupon and refund rules for add-ons, customer and worker UI, tests. |
| Tips for workers | No clean path: cash tips go straight to the worker, and online tips would need Razorpay collection plus a payout to the worker with records. | A payout method to workers, how tips show in earnings and statements, GST/TDS advice from the CA, tests. |

Payments for the pilot: cash on service (default) and Razorpay online. YouPI-PG is out of the pilot (see `YOUPI_PG_ASSESSMENT.md`).
