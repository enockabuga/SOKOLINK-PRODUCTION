-- Callback notifications are not payment proof. Only the server-side Daraja
-- query flow may call this function after it verifies the provider result.
create unique index if not exists payments_one_initiated_attempt_per_order
  on public.payments(order_id)
  where status = 'initiated';

create or replace function public.reconcile_mpesa_payment(
  p_checkout_request_id text,
  p_result_code integer,
  p_callback_amount integer,
  p_provider_result jsonb
) returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_payment public.payments%rowtype;
  v_order_total integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Service role required';
  end if;

  select *
    into v_payment
    from public.payments
   where checkout_request_id = p_checkout_request_id
   for update;

  if not found then
    raise exception 'Payment reference not found';
  end if;

  select total_kes
    into v_order_total
    from public.orders
   where id = v_payment.order_id
   for update;

  if not found then
    raise exception 'Order not found';
  end if;

  if v_payment.status = 'paid' then
    return 'already_verified';
  end if;

  if p_result_code = 0 then
    if p_callback_amount is null
       or p_callback_amount <> v_payment.amount_kes
       or p_callback_amount <> v_order_total then
      update public.payments
         set status = 'reconciliation_required',
             provider_result = coalesce(p_provider_result, '{}'::jsonb)
       where id = v_payment.id;
      return 'reconciliation_required';
    end if;

    if exists (
      select 1 from public.orders
       where id = v_payment.order_id
         and payment_status = 'refunded'
    ) then
      update public.payments
         set status = 'reconciliation_required',
             provider_result = coalesce(p_provider_result, '{}'::jsonb)
       where id = v_payment.id;
      return 'reconciliation_required';
    end if;

    update public.payments
       set status = 'paid',
           provider_result = coalesce(p_provider_result, '{}'::jsonb)
     where id = v_payment.id;
    update public.orders
       set payment_status = 'paid',
           updated_at = now()
     where id = v_payment.order_id;
    return 'verified';
  end if;

  if p_result_code is not null then
    update public.payments
       set status = 'failed',
           provider_result = coalesce(p_provider_result, '{}'::jsonb)
     where id = v_payment.id;
    update public.orders
       set payment_status = 'failed',
           updated_at = now()
     where id = v_payment.order_id
       and payment_status <> 'paid';
    return 'failed';
  end if;

  update public.payments
     set status = 'reconciliation_required',
         provider_result = coalesce(p_provider_result, '{}'::jsonb)
   where id = v_payment.id;
  return 'reconciliation_required';
end;
$$;

revoke all on function public.reconcile_mpesa_payment(text, integer, integer, jsonb) from public;
revoke all on function public.reconcile_mpesa_payment(text, integer, integer, jsonb) from anon, authenticated;
grant execute on function public.reconcile_mpesa_payment(text, integer, integer, jsonb) to service_role;
