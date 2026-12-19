create or replace function public.update_vendor_order_status(
  p_vendor_order_id uuid,
  p_status text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path=public
as $$
declare
  v_vendor_order public.vendor_orders%rowtype;
  v_parent public.orders%rowtype;
  v_allowed boolean := false;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_vendor_order
  from public.vendor_orders
  where id=p_vendor_order_id
  for update;
  if not found then raise exception 'Vendor order not found'; end if;
  if v_vendor_order.vendor_id<>auth.uid() and not public.is_admin() then
    raise exception 'Not authorised';
  end if;

  select * into v_parent
  from public.orders
  where id=v_vendor_order.parent_order_id
  for update;
  if not found then raise exception 'Parent order not found'; end if;

  if p_status='accepted'
     and v_vendor_order.status='awaiting_vendor_acceptance'
     and v_parent.payment_status='paid' then
    v_allowed:=true;
  elsif p_status='preparing'
     and v_vendor_order.status='accepted'
     and v_parent.payment_status='paid' then
    v_allowed:=true;
  elsif p_status='ready_for_collection'
     and v_vendor_order.status='preparing'
     and v_parent.payment_status='paid' then
    v_allowed:=true;
  elsif p_status='cancelled'
     and v_vendor_order.status in ('awaiting_vendor_acceptance','accepted','preparing')
     and v_parent.payment_status<> 'paid' then
    v_allowed:=true;
  end if;

  if not v_allowed then raise exception 'Invalid vendor order status transition'; end if;

  update public.vendor_orders
  set status=p_status,updated_at=now()
  where id=p_vendor_order_id;

  insert into public.audit_logs(
    actor_id,actor_role,action_type,target_entity,target_entity_id,
    previous_values,new_values,reason
  ) values (
    auth.uid(),
    case when public.is_admin() then 'admin' else 'vendor' end,
    'vendor_order_status_changed',
    'vendor_order',
    p_vendor_order_id::text,
    jsonb_build_object('status',v_vendor_order.status),
    jsonb_build_object('status',p_status),
    nullif(trim(coalesce(p_reason,'')),'')
  );

  if p_status='ready_for_collection'
     and not exists(
       select 1
       from public.vendor_orders
       where parent_order_id=v_vendor_order.parent_order_id
         and status<> 'ready_for_collection'
     ) then
    update public.orders
    set status='ready_for_pickup',updated_at=now()
    where id=v_vendor_order.parent_order_id;
  end if;
end;
$$;

revoke all on function public.update_vendor_order_status(uuid,text,text) from public,anon;
grant execute on function public.update_vendor_order_status(uuid,text,text) to authenticated;
