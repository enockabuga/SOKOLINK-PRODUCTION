-- Limit client updates to non-privileged profile fields.
revoke all on table public.profiles from authenticated;
grant select on table public.profiles to authenticated;
grant update (full_name, phone, county, town, avatar_url) on table public.profiles to authenticated;

-- Partner verification and order/payment state must only be changed by trusted functions.
revoke all on table public.vendor_profiles from authenticated;
grant select on table public.vendor_profiles to authenticated;
revoke all on table public.rider_profiles from authenticated;
grant select on table public.rider_profiles to authenticated;
revoke all on table public.vendor_applications from authenticated;
grant select on table public.vendor_applications to authenticated;
revoke all on table public.orders from authenticated;
grant select on table public.orders to authenticated;

drop policy if exists "customer submits own vendor application" on public.vendor_applications;
drop policy if exists "customer updates pending vendor application" on public.vendor_applications;

create or replace function public.submit_vendor_application(p_application jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_application public.vendor_applications%rowtype;
  v_application_id uuid;
  v_business_name text := trim(coalesce(p_application->>'business_name', ''));
  v_category text := trim(coalesce(p_application->>'business_category', ''));
  v_phone text := trim(coalesce(p_application->>'business_phone', ''));
  v_county text := p_application->>'county';
  v_town text := trim(coalesce(p_application->>'town', ''));
  v_address text := trim(coalesce(p_application->>'physical_address', ''));
  v_description text := nullif(trim(coalesce(p_application->>'description', '')), '');
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if not exists (
    select 1 from public.profiles
     where id = v_user_id and role = 'customer' and is_active = true
  ) then
    raise exception 'An active customer account is required to apply';
  end if;
  if v_business_name = '' or v_category = '' or v_phone = ''
     or v_town = '' or v_address = '' then
    raise exception 'Business name, category, phone, town and address are required';
  end if;
  if not exists (select 1 from public.counties where name = v_county) then
    raise exception 'Select a valid county';
  end if;

  select *
    into v_application
    from public.vendor_applications
   where user_id = v_user_id
   for update;

  if found then
    if v_application.status <> 'pending' then
      raise exception 'This application is no longer editable';
    end if;
    update public.vendor_applications
       set business_name = v_business_name,
           business_category = v_category,
           business_phone = v_phone,
           county = v_county,
           town = v_town,
           physical_address = v_address,
           description = v_description,
           updated_at = now()
     where id = v_application.id
     returning id into v_application_id;
  else
    insert into public.vendor_applications (
      user_id, business_name, business_category, business_phone,
      county, town, physical_address, description, status
    )
    values (
      v_user_id, v_business_name, v_category, v_phone,
      v_county, v_town, v_address, v_description, 'pending'
    )
    returning id into v_application_id;
  end if;

  return v_application_id;
end;
$$;

revoke all on function public.submit_vendor_application(jsonb) from public;
revoke all on function public.submit_vendor_application(jsonb) from anon;
grant execute on function public.submit_vendor_application(jsonb) to authenticated;

-- Direct product writes cannot bypass vendor approval; the publishing RPC
-- applies the same check and will no longer auto-approve a missing profile.
drop policy if exists "vendor manages own products" on public.products;
drop policy if exists "vendor updates own products" on public.products;
drop policy if exists "vendor deletes own products" on public.products;

create policy "approved vendors insert own products" on public.products
for insert with check (
  vendor_id = auth.uid()
  and public.current_role() = 'vendor'
  and exists (
    select 1 from public.vendor_profiles vp
     where vp.user_id = auth.uid() and vp.approval_status = 'approved'
  )
);
create policy "approved vendors update own products" on public.products
for update using (
  vendor_id = auth.uid()
  and public.current_role() = 'vendor'
  and exists (
    select 1 from public.vendor_profiles vp
     where vp.user_id = auth.uid() and vp.approval_status = 'approved'
  )
  or public.is_admin()
)
with check (
  vendor_id = auth.uid()
  and public.current_role() = 'vendor'
  and exists (
    select 1 from public.vendor_profiles vp
     where vp.user_id = auth.uid() and vp.approval_status = 'approved'
  )
  or public.is_admin()
);
create policy "approved vendors delete own products" on public.products
for delete using (
  vendor_id = auth.uid()
  and public.current_role() = 'vendor'
  and exists (
    select 1 from public.vendor_profiles vp
     where vp.user_id = auth.uid() and vp.approval_status = 'approved'
  )
  or public.is_admin()
);

create or replace function public.publish_vendor_product(p_product jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_vendor uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_vendor_profile public.vendor_profiles%rowtype;
  v_product_id uuid;
  v_name text := trim(coalesce(p_product->>'name', ''));
  v_description text := nullif(trim(coalesce(p_product->>'description', '')), '');
  v_category text := p_product->>'category';
  v_county text := p_product->>'county';
  v_town text := trim(coalesce(p_product->>'town', ''));
  v_price integer;
  v_stock integer;
begin
  if v_vendor is null then
    raise exception 'Authentication required';
  end if;
  select * into v_profile from public.profiles where id = v_vendor;
  if not found or v_profile.role <> 'vendor' or not v_profile.is_active then
    raise exception 'Approved vendor account required';
  end if;
  select * into v_vendor_profile
    from public.vendor_profiles
   where user_id = v_vendor and approval_status = 'approved';
  if not found then
    raise exception 'Vendor verification is not approved';
  end if;

  v_county := coalesce(v_county, v_profile.county);
  v_town := coalesce(nullif(v_town, ''), v_profile.town, '');
  v_price := (p_product->>'price_kes')::integer;
  v_stock := (p_product->>'stock_quantity')::integer;
  if v_name = '' then raise exception 'Product name is required'; end if;
  if v_category not in ('Groceries', 'Food', 'Pharmacy', 'Home essentials') then
    raise exception 'Invalid product category';
  end if;
  if v_county is null or not exists (select 1 from public.counties where name = v_county) then
    raise exception 'Valid county is required';
  end if;
  if v_town = '' then raise exception 'Town or area is required'; end if;
  if v_price is null or v_price <= 0 then raise exception 'Valid product price is required'; end if;
  if v_stock is null or v_stock < 0 then raise exception 'Valid stock quantity is required'; end if;

  insert into public.products (
    vendor_id, name, description, category, price_kes, stock_quantity,
    county, town, is_active
  )
  values (
    v_vendor, v_name, v_description, v_category, v_price, v_stock,
    v_county, v_town, true
  )
  returning id into v_product_id;
  return v_product_id;
end;
$$;

create or replace function public.update_vendor_product(
  p_product_id uuid,
  p_stock integer,
  p_is_active boolean
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_stock is null or p_stock < 0 then raise exception 'Valid stock quantity is required'; end if;
  if public.is_admin() then
    update public.products
       set stock_quantity = p_stock, is_active = p_is_active
     where id = p_product_id;
  elsif public.current_role() = 'vendor'
     and exists (
       select 1 from public.vendor_profiles
        where user_id = auth.uid() and approval_status = 'approved'
     ) then
    update public.products
       set stock_quantity = p_stock, is_active = p_is_active
     where id = p_product_id and vendor_id = auth.uid();
  else
    raise exception 'Approved vendor account required';
  end if;

  if not found then raise exception 'Product not found'; end if;
end;
$$;

-- Keep order insert/update access behind transaction-safe database functions.
-- Validate the workflow rather than accepting arbitrary status jumps.
create or replace function public.update_order_status(
  p_order_id uuid,
  p_status public.order_status
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_is_vendor boolean;
  v_is_rider boolean;
  v_allowed boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;
  select * into v_order from public.orders where id = p_order_id for update;
  if not found then raise exception 'Order not found'; end if;

  v_is_vendor := exists (
    select 1 from public.order_items
     where order_id = p_order_id and vendor_id = auth.uid()
  );
  v_is_rider := v_order.rider_id = auth.uid();

  if p_status = 'confirmed'
     and v_order.status = 'placed'
     and v_order.payment_status = 'paid'
     and (public.is_admin() or (public.current_role() = 'vendor' and v_is_vendor)) then
    v_allowed := true;
  elsif p_status = 'ready_for_pickup'
     and v_order.status = 'confirmed'
     and v_order.payment_status = 'paid'
     and (public.is_admin() or (public.current_role() = 'vendor' and v_is_vendor)) then
    v_allowed := true;
  elsif p_status = 'cancelled'
     and v_order.status in ('placed', 'confirmed')
     and v_order.payment_status <> 'paid'
     and (public.is_admin() or (public.current_role() = 'vendor' and v_is_vendor)) then
    v_allowed := true;
  elsif p_status = 'picked_up'
     and v_order.status = 'assigned'
     and (public.is_admin() or (public.current_role() = 'rider' and v_is_rider)) then
    v_allowed := true;
  elsif p_status = 'delivered'
     and v_order.status = 'picked_up'
     and v_order.payment_status = 'paid'
     and (public.is_admin() or (public.current_role() = 'rider' and v_is_rider)) then
    v_allowed := true;
  end if;

  if not v_allowed then
    raise exception 'Invalid or unauthorised order status transition';
  end if;

  update public.orders
     set status = p_status, updated_at = now()
   where id = p_order_id;
  insert into public.delivery_events(order_id, actor_id, status)
  values (p_order_id, auth.uid(), p_status);
end;
$$;
