create or replace function public.is_order_customer(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path=public
as $$
  select exists(
    select 1
    from public.orders
    where id=p_order_id and customer_id=auth.uid()
  );
$$;

create or replace function public.is_order_rider(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path=public
as $$
  select exists(
    select 1
    from public.orders
    where id=p_order_id and rider_id=auth.uid()
  );
$$;

create or replace function public.is_vendor_on_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path=public
as $$
  select exists(
    select 1
    from public.order_items
    where order_id=p_order_id and vendor_id=auth.uid()
  );
$$;

revoke all on function public.is_order_customer(uuid) from public, anon, authenticated;
revoke all on function public.is_order_rider(uuid) from public, anon, authenticated;
revoke all on function public.is_vendor_on_order(uuid) from public, anon, authenticated;
grant execute on function public.is_order_customer(uuid) to authenticated;
grant execute on function public.is_order_rider(uuid) to authenticated;
grant execute on function public.is_vendor_on_order(uuid) to authenticated;

drop policy if exists "customer vendor rider admin order read" on public.orders;
create policy "customer vendor rider admin order read"
on public.orders
for select
using(
  customer_id=auth.uid()
  or rider_id=auth.uid()
  or public.is_admin()
  or public.is_vendor_on_order(id)
);

drop policy if exists "order items related users read" on public.order_items;
create policy "order items related users read"
on public.order_items
for select
using(
  public.is_admin()
  or public.is_order_customer(order_id)
  or public.is_order_rider(order_id)
  or vendor_id=auth.uid()
);
