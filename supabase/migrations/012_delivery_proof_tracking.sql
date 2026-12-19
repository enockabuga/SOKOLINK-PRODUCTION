create table if not exists public.delivery_pricing_rules (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  base_fee_kes integer not null default 50 check(base_fee_kes>=50),
  rate_per_km_kes integer not null default 0 check(rate_per_km_kes>=0),
  weight_rate_per_kg_kes integer not null default 0 check(weight_rate_per_kg_kes>=0),
  minimum_fee_kes integer not null default 50 check(minimum_fee_kes>=50),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.delivery_pricing_rules(name,base_fee_kes,rate_per_km_kes,weight_rate_per_kg_kes,minimum_fee_kes,is_active)
select 'Kenya standard fallback',50,0,0,50,true
where not exists(select 1 from public.delivery_pricing_rules where is_active=true);

alter table public.delivery_pricing_rules enable row level security;
create policy "delivery pricing admin read"
on public.delivery_pricing_rules
for select
using(public.is_admin());

create table if not exists public.delivery_location_updates (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  rider_id uuid not null references public.profiles(id),
  latitude double precision not null check(latitude between -90 and 90),
  longitude double precision not null check(longitude between -180 and 180),
  accuracy_m double precision,
  captured_at timestamptz not null default now()
);

alter table public.delivery_location_updates enable row level security;
create policy "delivery location related read"
on public.delivery_location_updates
for select
using(
  public.is_admin()
  or rider_id=auth.uid()
  or exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid())
);
revoke insert,update,delete on public.delivery_location_updates from public,anon,authenticated;
grant select on public.delivery_location_updates to authenticated;

create table if not exists public.delivery_proofs (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  rider_id uuid not null references public.profiles(id),
  otp_hash text not null,
  verified_at timestamptz,
  verified_by uuid references public.profiles(id),
  latitude double precision check(latitude between -90 and 90),
  longitude double precision check(longitude between -180 and 180),
  photo_path text,
  created_at timestamptz not null default now()
);

alter table public.delivery_proofs enable row level security;
create policy "delivery proof related read"
on public.delivery_proofs
for select
using(
  public.is_admin()
  or rider_id=auth.uid()
  or exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid())
);
revoke insert,update,delete on public.delivery_proofs from public,anon,authenticated;
grant select on public.delivery_proofs to authenticated;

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

create or replace function public.create_delivery_otp(p_order_id uuid)
returns text
language plpgsql
security definer
set search_path=public
as $$
declare
  v_order public.orders%rowtype;
  v_otp text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_order from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.customer_id<>auth.uid() and not public.is_admin() then raise exception 'Not authorised'; end if;
  if v_order.rider_id is null then raise exception 'Rider not assigned'; end if;
  v_otp:=lpad(floor(random()*1000000)::text,6,'0');
  insert into public.delivery_proofs(order_id,rider_id,otp_hash)
  values(p_order_id,v_order.rider_id,encode(digest(v_otp,'sha256'),'hex'))
  on conflict(order_id) do update
  set otp_hash=excluded.otp_hash,verified_at=null,verified_by=null;
  return v_otp;
end;
$$;
revoke all on function public.create_delivery_otp(uuid) from public,anon,authenticated;
grant execute on function public.create_delivery_otp(uuid) to authenticated;

create or replace function public.record_rider_location(
  p_order_id uuid,
  p_latitude double precision,
  p_longitude double precision,
  p_accuracy double precision default null
)
returns void
language plpgsql
security definer
set search_path=public
as $$
declare v_order public.orders%rowtype;
begin
  if not public.has_role('rider') then raise exception 'Rider role required'; end if;
  select * into v_order from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.rider_id<>auth.uid() then raise exception 'Not assigned to this rider'; end if;
  if v_order.status not in ('assigned','picked_up') then raise exception 'Location updates unavailable for this order status'; end if;
  insert into public.delivery_location_updates(order_id,rider_id,latitude,longitude,accuracy_m)
  values(p_order_id,auth.uid(),p_latitude,p_longitude,p_accuracy);
  update public.rider_profiles
  set last_lat=p_latitude,last_lng=p_longitude,updated_at=now()
  where user_id=auth.uid();
end;
$$;
revoke all on function public.record_rider_location(uuid,double precision,double precision,double precision) from public,anon;
grant execute on function public.record_rider_location(uuid,double precision,double precision,double precision) to authenticated;

create or replace function public.verify_delivery_otp(
  p_order_id uuid,
  p_otp text,
  p_latitude double precision default null,
  p_longitude double precision default null,
  p_photo_path text default null
)
returns void
language plpgsql
security definer
set search_path=public
as $$
declare
  v_order public.orders%rowtype;
  v_proof public.delivery_proofs%rowtype;
begin
  if not public.has_role('rider') then raise exception 'Rider role required'; end if;
  select * into v_order from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.rider_id<>auth.uid() then raise exception 'Not assigned to this rider'; end if;
  if v_order.status<> 'picked_up' then raise exception 'Order must be collected before proof verification'; end if;
  select * into v_proof from public.delivery_proofs where order_id=p_order_id for update;
  if not found then raise exception 'Delivery OTP not created'; end if;
  if v_proof.verified_at is not null then raise exception 'Delivery already verified'; end if;
  if encode(digest(trim(p_otp),'sha256'),'hex')<>v_proof.otp_hash then raise exception 'Invalid delivery OTP'; end if;
  update public.delivery_proofs
  set verified_at=now(),verified_by=v_order.customer_id,
      latitude=p_latitude,longitude=p_longitude,photo_path=p_photo_path
  where order_id=p_order_id;
  update public.orders set status='delivered',payment_status='paid',updated_at=now() where id=p_order_id;
  insert into public.delivery_events(order_id,actor_id,status,note)
  values(p_order_id,auth.uid(),'delivered','OTP verified delivery proof');
end;
$$;
revoke all on function public.verify_delivery_otp(uuid,text,double precision,double precision,text) from public,anon;
grant execute on function public.verify_delivery_otp(uuid,text,double precision,double precision,text) to authenticated;
