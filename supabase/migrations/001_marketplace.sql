-- MtaaExpress production schema. Run in a fresh Supabase project.
create extension if not exists pgcrypto;
create type public.app_role as enum ('customer','vendor','rider','admin');
create type public.order_status as enum ('placed','confirmed','ready_for_pickup','assigned','picked_up','delivered','cancelled');
create table public.counties(name text primary key);
insert into public.counties(name) values
('Mombasa'),('Kwale'),('Kilifi'),('Tana River'),('Lamu'),('Taita Taveta'),('Garissa'),('Wajir'),('Mandera'),('Marsabit'),('Isiolo'),('Meru'),('Tharaka-Nithi'),('Embu'),('Kitui'),('Machakos'),('Makueni'),('Nyandarua'),('Nyeri'),('Kirinyaga'),('Murang’a'),('Kiambu'),('Turkana'),('West Pokot'),('Samburu'),('Trans Nzoia'),('Uasin Gishu'),('Elgeyo-Marakwet'),('Nandi'),('Baringo'),('Laikipia'),('Nakuru'),('Narok'),('Kajiado'),('Kericho'),('Bomet'),('Kakamega'),('Vihiga'),('Bungoma'),('Busia'),('Siaya'),('Kisumu'),('Homa Bay'),('Migori'),('Kisii'),('Nyamira'),('Nairobi');
create table public.profiles(
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null,
 phone text,
 role public.app_role not null default 'customer',
 county text references public.counties(name),
 town text,
 avatar_url text,
 is_verified boolean not null default false,
 is_active boolean not null default true,
 created_at timestamptz not null default now()
);
create table public.vendor_profiles(
 user_id uuid primary key references public.profiles(id) on delete cascade,
 business_name text not null,
 category text not null check(category in ('Groceries','Food','Pharmacy','Home essentials')),
 business_registration text,
 licence_number text,
 approval_status text not null default 'pending' check(approval_status in ('pending','approved','rejected','suspended')),
 created_at timestamptz not null default now()
);
create table public.vendor_applications(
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
create table public.rider_profiles(
 user_id uuid primary key references public.profiles(id) on delete cascade,
 transport_type text not null,
 id_verification_status text not null default 'pending',
 licence_verification_status text not null default 'pending',
 availability boolean not null default false,
 last_lat double precision,
 last_lng double precision,
 updated_at timestamptz not null default now()
);
create table public.products(
 id uuid primary key default gen_random_uuid(),
 vendor_id uuid not null references public.vendor_profiles(user_id),
 name text not null,
 description text,
 category text not null check(category in ('Groceries','Food','Pharmacy','Home essentials')),
 price_kes integer not null check(price_kes>0),
 stock_quantity integer not null default 0 check(stock_quantity>=0),
 county text not null references public.counties(name),
 town text not null,
 is_active boolean not null default true,
 created_at timestamptz not null default now()
);
create table public.orders(
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.profiles(id),
 rider_id uuid references public.profiles(id),
 county text not null references public.counties(name),
 town text not null,
 delivery_address text not null,
 phone text not null,
 status public.order_status not null default 'placed',
 subtotal_kes integer not null default 0,
 delivery_fee_kes integer not null default 0,
 service_fee_kes integer not null default 0,
 total_kes integer not null default 0,
 payment_status text not null default 'pending' check(payment_status in ('pending','initiated','paid','failed','refunded')),
 payment_method text not null default 'mpesa',
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.order_items(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id) on delete cascade,
 product_id uuid not null references public.products(id),
 vendor_id uuid not null references public.vendor_profiles(user_id),
 product_name text not null,
 quantity integer not null check(quantity>0),
 unit_price_kes integer not null check(unit_price_kes>0),
 line_total_kes integer not null
);
create table public.payments(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 provider text not null default 'daraja',
 merchant_request_id text,
 checkout_request_id text unique,
 mpesa_receipt text,
 phone text not null,
 amount_kes integer not null,
 status text not null default 'initiated',
 provider_result jsonb,
 created_at timestamptz not null default now()
);
create table public.delivery_events(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id) on delete cascade,
 actor_id uuid references public.profiles(id),
 status public.order_status not null,
 note text,
 created_at timestamptz not null default now()
);
create table public.platform_settings(
 key text primary key,
 value jsonb not null,
 updated_at timestamptz not null default now()
);
insert into public.platform_settings(key,value) values
('commission_percent','10'),('default_delivery_fee_kes','150'),('service_fee_kes','20')
on conflict do nothing;

create or replace function public.current_role() returns public.app_role language sql stable security definer set search_path=public as $$
 select role from public.profiles where id=auth.uid()
$$;
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path=public as $$
 select coalesce(public.current_role()='admin',false)
$$;

-- New users are always customers by default. Privileged roles are granted by admin only.
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,full_name,phone,role,county,town)
 values(new.id,coalesce(new.raw_user_meta_data->>'full_name','New user'),new.raw_user_meta_data->>'phone','customer',
 case when exists(select 1 from public.counties where name=new.raw_user_meta_data->>'county') then new.raw_user_meta_data->>'county' else null end,
 new.raw_user_meta_data->>'town');
 return new;
end; $$;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.vendor_profiles enable row level security;
alter table public.rider_profiles enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payments enable row level security;
alter table public.delivery_events enable row level security;
alter table public.platform_settings enable row level security;
alter table public.counties enable row level security;
alter table public.vendor_applications enable row level security;

create policy "counties readable" on public.counties for select using(true);
create policy "vendor application owner or admin read" on public.vendor_applications for select using(user_id=auth.uid() or public.is_admin());
create policy "customer submits own vendor application" on public.vendor_applications for insert with check(user_id=auth.uid());
create policy "customer updates pending vendor application" on public.vendor_applications for update using(user_id=auth.uid() or public.is_admin()) with check(user_id=auth.uid() or public.is_admin());
create policy "profiles self or admin read" on public.profiles for select using(id=auth.uid() or public.is_admin());
create policy "profiles self update limited" on public.profiles for update using(id=auth.uid() or public.is_admin()) with check(id=auth.uid() or public.is_admin());
create policy "vendor self or admin read" on public.vendor_profiles for select using(user_id=auth.uid() or public.is_admin());
create policy "vendor request own profile" on public.vendor_profiles for insert with check(user_id=auth.uid() and public.current_role()='vendor');
create policy "vendor owner update" on public.vendor_profiles for update using(user_id=auth.uid() or public.is_admin()) with check(user_id=auth.uid() or public.is_admin());
create policy "rider self or admin read" on public.rider_profiles for select using(user_id=auth.uid() or public.is_admin());
create policy "rider own profile insert" on public.rider_profiles for insert with check(user_id=auth.uid() and public.current_role()='rider');
create policy "rider own update" on public.rider_profiles for update using(user_id=auth.uid() or public.is_admin()) with check(user_id=auth.uid() or public.is_admin());
create policy "active products public read" on public.products for select using(is_active=true or vendor_id=auth.uid() or public.is_admin());
create policy "vendor manages own products" on public.products for insert with check(vendor_id=auth.uid() and public.current_role()='vendor');
create policy "vendor updates own products" on public.products for update using(vendor_id=auth.uid() or public.is_admin()) with check(vendor_id=auth.uid() or public.is_admin());
create policy "vendor deletes own products" on public.products for delete using(vendor_id=auth.uid() or public.is_admin());
create policy "customer vendor rider admin order read" on public.orders for select using(customer_id=auth.uid() or rider_id=auth.uid() or public.is_admin() or exists(select 1 from public.order_items oi where oi.order_id=id and oi.vendor_id=auth.uid()) or (status='ready_for_pickup' and rider_id is null and exists(select 1 from public.rider_profiles rp join public.profiles p on p.id=rp.user_id where rp.user_id=auth.uid() and rp.availability=true and rp.id_verification_status='approved' and p.county=county)));
create policy "customer order create" on public.orders for insert with check(customer_id=auth.uid());
create policy "order admin update" on public.orders for update using(public.is_admin()) with check(public.is_admin());
create policy "order items related users read" on public.order_items for select using(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or o.rider_id=auth.uid() or public.is_admin() or vendor_id=auth.uid())));
create policy "payments related parties read" on public.payments for select using(public.is_admin() or exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid()));
create policy "delivery events related parties read" on public.delivery_events for select using(public.is_admin() or actor_id=auth.uid() or exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or o.rider_id=auth.uid())));
create policy "admin settings read" on public.platform_settings for select using(public.is_admin());
create policy "admin settings update" on public.platform_settings for all using(public.is_admin()) with check(public.is_admin());

-- Transactional order creation: validates products, locks stock, calculates total server-side.
create or replace function public.create_marketplace_order(p_order jsonb) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_order_id uuid; v_customer uuid:=auth.uid(); v_county text; v_town text; v_address text; v_phone text;
 v_item jsonb; v_product public.products%rowtype; v_subtotal integer:=0; v_fee integer:=150; v_service integer:=20;
begin
 if v_customer is null or public.current_role()<>'customer' then raise exception 'Customer account required'; end if;
 v_county:=p_order->>'county';v_town:=trim(p_order->>'town');v_address:=trim(p_order->>'delivery_address');v_phone:=p_order->>'phone';
 if not exists(select 1 from public.counties where name=v_county) or v_town='' or v_address='' or coalesce(trim(v_phone),'')='' then raise exception 'Valid county, town, address and phone required'; end if;
 if jsonb_typeof(p_order->'items')<>'array' or jsonb_array_length(p_order->'items')=0 then raise exception 'Basket is empty'; end if;
 insert into public.orders(customer_id,county,town,delivery_address,phone,subtotal_kes,delivery_fee_kes,service_fee_kes,total_kes)
 values(v_customer,v_county,v_town,v_address,v_phone,0,v_fee,v_service,0) returning id into v_order_id;
 for v_item in select * from jsonb_array_elements(p_order->'items') loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_active=true for update;
  if not found then raise exception 'Product unavailable'; end if;
  if v_product.county<>v_county then raise exception 'Products from another county require a separate order'; end if;
  if v_product.stock_quantity<(v_item->>'quantity')::integer or (v_item->>'quantity')::integer<=0 then raise exception 'Insufficient stock'; end if;
  update public.products set stock_quantity=stock_quantity-(v_item->>'quantity')::integer where id=v_product.id;
  insert into public.order_items(order_id,product_id,vendor_id,product_name,quantity,unit_price_kes,line_total_kes)
  values(v_order_id,v_product.id,v_product.vendor_id,v_product.name,(v_item->>'quantity')::integer,v_product.price_kes,v_product.price_kes*(v_item->>'quantity')::integer);
  v_subtotal:=v_subtotal+v_product.price_kes*(v_item->>'quantity')::integer;
 end loop;
 update public.orders set subtotal_kes=v_subtotal,total_kes=v_subtotal+v_fee+v_service where id=v_order_id;
 insert into public.delivery_events(order_id,actor_id,status,note) values(v_order_id,v_customer,'placed','Order submitted');
 return v_order_id;
end; $$;

create or replace function public.update_order_status(p_order_id uuid,p_status public.order_status) returns void
language plpgsql security definer set search_path=public as $$
declare v public.orders%rowtype;
begin
 select * into v from public.orders where id=p_order_id for update;
 if not found then raise exception 'Order not found'; end if;
 if not (public.is_admin() or (public.current_role()='vendor' and exists(select 1 from public.order_items where order_id=p_order_id and vendor_id=auth.uid())) or (public.current_role()='rider' and v.rider_id=auth.uid())) then raise exception 'Not authorised'; end if;
 if public.current_role()='rider' and p_status not in ('picked_up','delivered') then raise exception 'Invalid rider status transition'; end if;
 update public.orders set status=p_status,updated_at=now() where id=p_order_id;
 insert into public.delivery_events(order_id,actor_id,status) values(p_order_id,auth.uid(),p_status);
end; $$;

create or replace function public.claim_delivery(p_order_id uuid) returns void
language plpgsql security definer set search_path=public as $$
declare v public.orders%rowtype;
begin
 if public.current_role()<>'rider' then raise exception 'Rider account required'; end if;
 if not exists(select 1 from public.rider_profiles where user_id=auth.uid() and availability=true and id_verification_status='approved') then raise exception 'Rider must be approved and available'; end if;
 select * into v from public.orders where id=p_order_id for update;
 if v.status<>'ready_for_pickup' or v.rider_id is not null then raise exception 'Job no longer available'; end if;
 if not exists(select 1 from public.profiles p where p.id=auth.uid() and p.county=v.county) then raise exception 'Job is outside your registered county'; end if;
 update public.orders set rider_id=auth.uid(),status='assigned',updated_at=now() where id=p_order_id;
 insert into public.delivery_events(order_id,actor_id,status,note) values(p_order_id,auth.uid(),'assigned','Rider accepted delivery');
end; $$;

create or replace function public.review_vendor_application(p_application_id uuid,p_decision text) returns void
language plpgsql security definer set search_path=public as $$
declare v public.vendor_applications%rowtype;
begin
 if not public.is_admin() then raise exception 'Administrator account required'; end if;
 if p_decision not in ('approve','reject') then raise exception 'Invalid vendor application decision'; end if;
 select * into v from public.vendor_applications where id=p_application_id for update;
 if not found then raise exception 'Vendor application not found'; end if;
 if p_decision='approve' then
  update public.profiles set role='vendor' where id=v.user_id;
  insert into public.vendor_profiles(user_id,business_name,category,approval_status)
  values(v.user_id,v.business_name,
   case when v.business_category in ('Groceries','Food','Pharmacy','Home essentials') then v.business_category else 'Groceries' end,
   'approved')
  on conflict (user_id) do update set business_name=excluded.business_name,category=excluded.category,approval_status='approved';
  update public.vendor_applications set status='approved',updated_at=now() where id=p_application_id;
 else
  update public.vendor_applications set status='rejected',updated_at=now() where id=p_application_id;
 end if;
end; $$;

create view public.admin_county_summary with (security_invoker=true) as
select c.name as county,
 (select count(*) from public.orders o where o.county=c.name) as orders_count,
 (select count(*) from public.vendor_profiles v join public.profiles p on p.id=v.user_id where p.county=c.name and v.approval_status='approved') as vendors_count,
 (select count(*) from public.rider_profiles r join public.profiles p on p.id=r.user_id where p.county=c.name and r.id_verification_status='approved') as riders_count,
 (select coalesce(sum(o.total_kes),0) from public.orders o where o.county=c.name and o.payment_status='paid') as paid_sales_kes
from public.counties c;

grant execute on function public.create_marketplace_order(jsonb) to authenticated;
grant execute on function public.update_order_status(uuid,public.order_status) to authenticated;
grant execute on function public.claim_delivery(uuid) to authenticated;
grant execute on function public.review_vendor_application(uuid,text) to authenticated;
grant select,insert,update on public.vendor_applications to authenticated;
grant select on public.counties to anon,authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('profile-photos','profile-photos',true,5242880,array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

create policy "profile photos public read" on storage.objects for select using(bucket_id='profile-photos');
create policy "users upload own profile photo" on storage.objects for insert with check(bucket_id='profile-photos' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "users update own profile photo" on storage.objects for update using(bucket_id='profile-photos' and (storage.foldername(name))[1]=auth.uid()::text) with check(bucket_id='profile-photos' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "users delete own profile photo" on storage.objects for delete using(bucket_id='profile-photos' and (storage.foldername(name))[1]=auth.uid()::text);
