# API surface

The current frontend uses Supabase Auth and PostgREST. Sensitive order changes
are routed through database functions rather than client-supplied prices.

## Database RPCs

| Function | Current purpose |
| --- | --- |
| `create_marketplace_order(p_order jsonb)` | Validate a customer order and decrement stock transactionally. |
| `publish_vendor_product(p_product jsonb)` | Validate and publish a vendor product. |
| `update_vendor_product(p_product_id uuid, p_stock integer, p_is_active boolean)` | Update a vendor's own listing. |
| `claim_delivery(p_order_id uuid)` | Atomically claim an eligible delivery for an approved rider. |
| `update_order_status(p_order_id uuid, p_status order_status)` | Record an order/delivery status change. |
| `review_vendor_application(p_application_id uuid, p_decision text)` | Admin review of a vendor application. |
| `submit_vendor_application(p_application jsonb)` | Customer submission/update of a pending vendor application; status is set by the server. |
| `reconcile_mpesa_payment(...)` | Service-role-only update after a Daraja STK status query; introduced by migration 003. |

These are not a complete API contract. Input/output validation and transition
rules are still incomplete for several functions; do not expose additional
financial operations until those controls and tests are implemented.

## Edge Functions

- `mpesa-stk` authenticates the caller, confirms order ownership/status, creates
  an attempt and requests a Daraja STK Push using server secrets.
- `mpesa-callback` treats the incoming notification as a signal, queries the
  Daraja STK status endpoint, checks callback amount against stored order/payment
  totals, then calls the service-role-only reconciliation RPC.

The callback must remain publicly reachable by Safaricom but must not accept
client-authenticated payment state changes. Keep callback secrets in Supabase
function configuration. The payment flow still requires sandbox integration
tests and manual reconciliation procedures.
