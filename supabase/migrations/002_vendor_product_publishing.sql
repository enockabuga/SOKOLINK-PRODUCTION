-- Repair and complete vendor product publishing.
-- Run this migration after 001_marketplace.sql in the Supabase SQL editor.

alter table public.profiles add column if not exists avatar_url text;

create table if not exists public.vendor_applications(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null unique references public.profiles(id) on delete cascade,
 business_name text not null,
 business_category text not null,
 business_phone text not null,
 county text not null references public.counties(name),
 town text not null,
 physical_address text not null,
 description text,
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

alter table public.vendor_applications enable row level security;

drop policy if exists "vendor application owner or admin read" on public.vendor_applications;
create policy "vendor application owner or admin read" on public.vendor_applications
for select using(user_id=auth.uid() or public.is_admin());

drop policy if exists "customer submits own vendor application" on public.vendor_applications;
create policy "customer submits own vendor application" on public.vendor_applications
for insert with check(user_id=auth.uid());

drop policy if exists "customer updates pending vendor application" on public.vendor_applications;
create policy "customer updates pending vendor application" on public.vendor_applications
for update using(user_id=auth.uid() or public.is_admin())
with check(user_id=auth.uid() or public.is_admin());

create or replace function public.publish_vendor_product(p_product jsonb) returns uuid
language plpgsql security definer set search_path=public as $$
declare
 v_vendor uuid := auth.uid();
 v_profile public.profiles%rowtype;
 v_product_id uuid;
 v_name text;
 v_description text;
 v_category text;
 v_county text;
 v_town text;
 v_price integer;
 v_stock integer;
 v_vendor_profile public.vendor_profiles%rowtype;
begin
 if v_vendor is null then raise exception 'Authentication required'; end if;
 select * into v_profile from public.profiles where id=v_vendor;
 if not found or v_profile.role <> 'vendor' then
  raise exception 'Approved vendor account required';
 end if;

 v_name := trim(coalesce(p_product->>'name',''));
 v_description := nullif(trim(coalesce(p_product->>'description','')), '');
 v_category := p_product->>'category';
 v_county := coalesce(p_product->>'county', v_profile.county);
 v_town := trim(coalesce(p_product->>'town', v_profile.town, ''));
 v_price := (p_product->>'price_kes')::integer;
 v_stock := (p_product->>'stock_quantity')::integer;

 if v_name='' then raise exception 'Product name is required'; end if;
 if v_category not in ('Groceries','Food','Pharmacy','Home essentials') then raise exception 'Invalid product category'; end if;
 if v_county is null or not exists(select 1 from public.counties where name=v_county) then raise exception 'Valid county is required'; end if;
 if v_town='' then raise exception 'Town or area is required'; end if;
 if v_price is null or v_price<=0 then raise exception 'Valid product price is required'; end if;
 if v_stock is null or v_stock<0 then raise exception 'Valid stock quantity is required'; end if;

 select * into v_vendor_profile
 from public.vendor_profiles
 where user_id=v_vendor;

 if not found then
  insert into public.vendor_profiles(user_id,business_name,category,approval_status)
  values(v_vendor,v_profile.full_name,v_category,'approved');
 elsif v_vendor_profile.approval_status <> 'approved' then
  raise exception 'Vendor account is not approved';
 end if;

 insert into public.products(
  vendor_id,name,description,category,price_kes,stock_quantity,county,town,is_active
 ) values (
  v_vendor,v_name,v_description,v_category,v_price,v_stock,v_county,v_town,true
 ) returning id into v_product_id;

 return v_product_id;
end;
$$;

grant execute on function public.publish_vendor_product(jsonb) to authenticated;

create or replace function public.update_vendor_product(
 p_product_id uuid,
 p_stock integer,
 p_is_active boolean
) returns void
language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_stock is null or p_stock<0 then raise exception 'Valid stock quantity is required'; end if;
 if not exists(
  select 1
  from public.products
  where id=p_product_id and vendor_id=auth.uid()
 ) then
  raise exception 'Product not found';
 end if;
 update public.products
 set stock_quantity=p_stock,is_active=p_is_active
 where id=p_product_id and vendor_id=auth.uid();
end;
$$;

grant execute on function public.update_vendor_product(uuid,integer,boolean) to authenticated;
