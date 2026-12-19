create table if not exists public.vendor_orders (
  id uuid primary key default gen_random_uuid(),
  parent_order_id uuid not null references public.orders(id) on delete cascade,
  vendor_id uuid not null references public.vendor_profiles(user_id),
  status text not null default 'awaiting_vendor_acceptance'
    check(status in ('awaiting_vendor_acceptance','accepted','preparing','ready_for_collection','cancelled','completed')),
  subtotal_kes integer not null default 0 check(subtotal_kes >= 0),
  delivery_fee_kes integer not null default 0 check(delivery_fee_kes >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(parent_order_id, vendor_id)
);

alter table public.vendor_orders enable row level security;
drop policy if exists "vendor orders related users read" on public.vendor_orders;
create policy "vendor orders related users read"
on public.vendor_orders
for select
using(
  public.is_admin()
  or vendor_id = auth.uid()
  or exists(
    select 1
    from public.orders o
    where o.id = parent_order_id
      and o.customer_id = auth.uid()
  )
);
grant select on table public.vendor_orders to authenticated;

create table if not exists public.inventory_movements (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id),
  vendor_id uuid not null references public.vendor_profiles(user_id),
  movement_type text not null
    check(movement_type in ('checkout_reservation','checkout_cancel_restore','manual_adjustment','sale_confirmed')),
  quantity_change integer not null,
  reference_type text,
  reference_id uuid,
  reason text,
  actor_id uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

alter table public.inventory_movements enable row level security;
drop policy if exists "inventory movement related read" on public.inventory_movements;
create policy "inventory movement related read"
on public.inventory_movements
for select
using(public.is_admin() or vendor_id = auth.uid());
revoke insert, update, delete on public.inventory_movements from public, anon, authenticated;
grant select on public.inventory_movements to authenticated;

create or replace function public.create_marketplace_order(p_order jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order_id uuid;
  v_customer uuid := auth.uid();
  v_county text;
  v_town text;
  v_address text;
  v_phone text;
  v_item jsonb;
  v_product public.products%rowtype;
  v_subtotal integer := 0;
  v_vendor_count integer := 0;
  v_vendor_id uuid;
  v_vendor_subtotal integer;
  v_vendor_fee integer := 150;
  v_service integer := 20;
  v_quantity integer;
begin
  if v_customer is null or public.current_role() <> 'customer' then
    raise exception 'Customer account required';
  end if;

  v_county := trim(p_order->>'county');
  v_town := trim(p_order->>'town');
  v_address := trim(p_order->>'delivery_address');
  v_phone := regexp_replace(trim(coalesce(p_order->>'phone','')), '[^0-9]', '', 'g');
  if v_phone like '0%' then
    v_phone := '254' || substr(v_phone, 2);
  end if;

  if not exists(select 1 from public.counties where name = v_county)
     or v_town = ''
     or v_address = ''
     or v_phone !~ '^254[17][0-9]{8}$'
  then
    raise exception 'Valid county, town, address and Kenyan phone required';
  end if;

  if jsonb_typeof(p_order->'items') <> 'array'
     or jsonb_array_length(p_order->'items') = 0
  then
    raise exception 'Basket is empty';
  end if;

  insert into public.orders(
    customer_id,county,town,delivery_address,phone,
    subtotal_kes,delivery_fee_kes,service_fee_kes,total_kes,status,payment_status
  ) values (
    v_customer,v_county,v_town,v_address,v_phone,
    0,0,v_service,0,'placed','pending'
  ) returning id into v_order_id;

  for v_item in select * from jsonb_array_elements(p_order->'items') loop
    v_quantity := coalesce((v_item->>'quantity')::integer, 0);
    if v_quantity <= 0 then raise exception 'Quantity must be positive'; end if;

    select * into v_product
    from public.products
    where id=(v_item->>'product_id')::uuid
      and is_active=true
    for update;
    if not found then raise exception 'Product unavailable'; end if;

    if not exists(
      select 1
      from public.vendor_profiles
      where user_id=v_product.vendor_id
        and approval_status='approved'
    ) then
      raise exception 'Vendor is not approved';
    end if;

    if v_product.stock_quantity < v_quantity then
      raise exception 'Insufficient stock for %', v_product.name;
    end if;

    update public.products
    set stock_quantity=stock_quantity-v_quantity
    where id=v_product.id;

    insert into public.inventory_movements(
      product_id,vendor_id,movement_type,quantity_change,
      reference_type,reference_id,reason,actor_id
    ) values (
      v_product.id,v_product.vendor_id,'checkout_reservation',-v_quantity,
      'order',v_order_id,'Reserved by checkout',v_customer
    );

    insert into public.order_items(
      order_id,product_id,vendor_id,product_name,quantity,unit_price_kes,line_total_kes
    ) values (
      v_order_id,v_product.id,v_product.vendor_id,v_product.name,
      v_quantity,v_product.price_kes,v_product.price_kes*v_quantity
    );

    v_subtotal := v_subtotal+(v_product.price_kes*v_quantity);
  end loop;

  select count(distinct oi.vendor_id)
  into v_vendor_count
  from public.order_items oi
  where oi.order_id=v_order_id;

  for v_vendor_id,v_vendor_subtotal in
    select oi.vendor_id,sum(oi.line_total_kes)
    from public.order_items oi
    where oi.order_id=v_order_id
    group by oi.vendor_id
  loop
    insert into public.vendor_orders(
      parent_order_id,vendor_id,status,subtotal_kes,delivery_fee_kes
    ) values (
      v_order_id,v_vendor_id,'awaiting_vendor_acceptance',v_vendor_subtotal,v_vendor_fee
    );
  end loop;

  update public.orders
  set subtotal_kes=v_subtotal,
      delivery_fee_kes=v_vendor_count*v_vendor_fee,
      service_fee_kes=v_service,
      total_kes=v_subtotal+(v_vendor_count*v_vendor_fee)+v_service,
      updated_at=now()
  where id=v_order_id;

  insert into public.delivery_events(order_id,actor_id,status,note)
  values(v_order_id,v_customer,'placed','Multi-vendor order submitted');

  return v_order_id;
end;
$$;

revoke all on function public.create_marketplace_order(jsonb) from public, anon;
grant execute on function public.create_marketplace_order(jsonb) to authenticated;

create or replace function public.cancel_unpaid_marketplace_order(p_order_id uuid,p_reason text default null)
returns void
language plpgsql
security definer
set search_path=public
as $$
declare
  v_order public.orders%rowtype;
  v_item record;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select * into v_order
  from public.orders
  where id=p_order_id
  for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.customer_id<>auth.uid() and not public.is_admin() then
    raise exception 'Not authorised';
  end if;
  if v_order.status<> 'placed' or v_order.payment_status='paid' then
    raise exception 'Only unpaid placed orders may be cancelled';
  end if;

  for v_item in
    select oi.product_id,oi.quantity,oi.vendor_id
    from public.order_items oi
    where oi.order_id=p_order_id
  loop
    update public.products
    set stock_quantity=stock_quantity+v_item.quantity
    where id=v_item.product_id;

    insert into public.inventory_movements(
      product_id,vendor_id,movement_type,quantity_change,
      reference_type,reference_id,reason,actor_id
    ) values (
      v_item.product_id,v_item.vendor_id,'checkout_cancel_restore',v_item.quantity,
      'order',p_order_id,nullif(trim(coalesce(p_reason,'')),''),auth.uid()
    );
  end loop;

  update public.orders
  set status='cancelled',payment_status='failed',updated_at=now()
  where id=p_order_id;

  update public.vendor_orders
  set status='cancelled',updated_at=now()
  where parent_order_id=p_order_id;

  insert into public.delivery_events(order_id,actor_id,status,note)
  values(
    p_order_id,
    auth.uid(),
    'cancelled',
    coalesce(nullif(trim(p_reason),''),'Checkout cancelled')
  );
end;
$$;

revoke all on function public.cancel_unpaid_marketplace_order(uuid,text) from public, anon;
grant execute on function public.cancel_unpaid_marketplace_order(uuid,text) to authenticated;
