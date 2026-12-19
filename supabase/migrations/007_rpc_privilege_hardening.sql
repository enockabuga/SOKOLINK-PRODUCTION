revoke all on function public.create_marketplace_order(jsonb) from public, anon;
grant execute on function public.create_marketplace_order(jsonb) to authenticated;

revoke all on function public.publish_vendor_product(jsonb) from public, anon;
grant execute on function public.publish_vendor_product(jsonb) to authenticated;

revoke all on function public.update_vendor_product(uuid, integer, boolean) from public, anon;
grant execute on function public.update_vendor_product(uuid, integer, boolean) to authenticated;

revoke all on function public.update_order_status(uuid, public.order_status) from public, anon;
grant execute on function public.update_order_status(uuid, public.order_status) to authenticated;

revoke all on function public.claim_delivery(uuid) from public, anon;
grant execute on function public.claim_delivery(uuid) to authenticated;

revoke all on function public.review_vendor_application(uuid, text) from public, anon;
grant execute on function public.review_vendor_application(uuid, text) to authenticated;

revoke all on function public.submit_vendor_application(jsonb) from public, anon;
grant execute on function public.submit_vendor_application(jsonb) to authenticated;

revoke all on function public.submit_rider_application(jsonb) from public, anon;
grant execute on function public.submit_rider_application(jsonb) to authenticated;

revoke all on function public.review_rider_application(uuid, text, text) from public, anon;
grant execute on function public.review_rider_application(uuid, text, text) to authenticated;

revoke all on function public.request_payout(text, integer) from public, anon;
grant execute on function public.request_payout(text, integer) to authenticated;

revoke all on function public.review_payout(uuid, text, text) from public, anon;
grant execute on function public.review_payout(uuid, text, text) to authenticated;

revoke all on function public.reconcile_mpesa_payment(text, integer, integer, jsonb) from public, anon, authenticated;
grant execute on function public.reconcile_mpesa_payment(text, integer, integer, jsonb) to service_role;

revoke all on function public.post_order_payment_ledger(uuid) from public, anon, authenticated;
grant execute on function public.post_order_payment_ledger(uuid) to service_role;
