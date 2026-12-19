create or replace function public.calculate_delivery_quote(p_order_id uuid)
returns integer
language plpgsql
security definer
set search_path=public
as $$
declare
  v_order public.orders%rowtype;
  v_rule public.delivery_pricing_rules%rowtype;
  v_fee integer;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_order from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.customer_id<>auth.uid() and not public.is_admin() then raise exception 'Not authorised'; end if;
  select * into v_rule
  from public.delivery_pricing_rules
  where is_active=true
  order by created_at desc
  limit 1;
  if not found then raise exception 'No active delivery pricing rule'; end if;
  v_fee:=greatest(v_rule.minimum_fee_kes,v_rule.base_fee_kes);
  update public.orders
  set delivery_fee_kes=v_fee,total_kes=subtotal_kes+v_fee+service_fee_kes,updated_at=now()
  where id=p_order_id;
  return v_fee;
end;
$$;
revoke all on function public.calculate_delivery_quote(uuid) from public,anon;
grant execute on function public.calculate_delivery_quote(uuid) to authenticated;
