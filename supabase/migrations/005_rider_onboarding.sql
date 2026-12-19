create table if not exists public.rider_applications(
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  full_name text not null,
  phone text not null,
  transport_type text not null,
  vehicle_registration text,
  county text not null references public.counties(name),
  town text not null,
  operating_areas text not null,
  emergency_contact text,
  payout_phone text,
  status text not null default 'pending'
    check(status in ('pending','under_review','additional_information_required','approved','rejected','suspended','revoked')),
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.rider_applications enable row level security;

create policy "rider application owner or admin read"
on public.rider_applications
for select
using(user_id = auth.uid() or public.is_admin());

create table if not exists public.user_roles(
  user_id uuid not null references public.profiles(id) on delete cascade,
  role public.app_role not null,
  granted_by uuid references public.profiles(id),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key(user_id, role)
);

alter table public.user_roles enable row level security;

create policy "own or admin role grants read"
on public.user_roles
for select
using(user_id = auth.uid() or public.is_admin());

insert into public.user_roles(user_id, role)
select id, role from public.profiles
on conflict(user_id, role) do nothing;

create or replace function public.has_role(p_role public.app_role)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists(
    select 1
      from public.user_roles
     where user_id = auth.uid()
       and role = p_role
       and is_active = true
  );
$$;

create or replace function public.submit_rider_application(p_application jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_application_id uuid;
  v_full_name text := trim(coalesce(p_application->>'full_name', ''));
  v_phone text := trim(coalesce(p_application->>'phone', ''));
  v_transport text := trim(coalesce(p_application->>'transport_type', ''));
  v_vehicle text := nullif(trim(coalesce(p_application->>'vehicle_registration', '')), '');
  v_county text := p_application->>'county';
  v_town text := trim(coalesce(p_application->>'town', ''));
  v_areas text := trim(coalesce(p_application->>'operating_areas', ''));
  v_emergency text := nullif(trim(coalesce(p_application->>'emergency_contact', '')), '');
  v_payout text := nullif(trim(coalesce(p_application->>'payout_phone', '')), '');
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not exists(
    select 1 from public.profiles
     where id = v_user and is_active = true
  ) then raise exception 'An active account is required'; end if;
  if v_full_name = '' or v_phone = '' or v_transport = ''
     or v_town = '' or v_areas = '' then
    raise exception 'Full name, phone, transport type, town and operating areas are required';
  end if;
  if not exists(select 1 from public.counties where name = v_county) then
    raise exception 'Select a valid county';
  end if;

  insert into public.rider_applications(
    user_id, full_name, phone, transport_type, vehicle_registration,
    county, town, operating_areas, emergency_contact, payout_phone, status
  )
  values(
    v_user, v_full_name, v_phone, v_transport, v_vehicle,
    v_county, v_town, v_areas, v_emergency, v_payout, 'pending'
  )
  on conflict(user_id) do update
  set full_name = excluded.full_name,
      phone = excluded.phone,
      transport_type = excluded.transport_type,
      vehicle_registration = excluded.vehicle_registration,
      county = excluded.county,
      town = excluded.town,
      operating_areas = excluded.operating_areas,
      emergency_contact = excluded.emergency_contact,
      payout_phone = excluded.payout_phone,
      review_note = null,
      status = 'pending',
      updated_at = now()
  where public.rider_applications.status in ('pending','rejected','additional_information_required')
  returning id into v_application_id;

  if v_application_id is null then
    raise exception 'This application is no longer editable';
  end if;
  return v_application_id;
end;
$$;

create or replace function public.review_rider_application(
  p_application_id uuid,
  p_decision text,
  p_review_note text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_application public.rider_applications%rowtype;
  v_note text := nullif(trim(coalesce(p_review_note, '')), '');
begin
  if not public.is_admin() then
    raise exception 'Administrator account required';
  end if;
  if p_decision not in ('approve','reject','request_information') then
    raise exception 'Invalid rider application decision';
  end if;

  select * into v_application
  from public.rider_applications
  where id = p_application_id
  for update;
  if not found then raise exception 'Rider application not found'; end if;

  if p_decision = 'approve' then
    insert into public.rider_profiles(
      user_id, transport_type, id_verification_status,
      licence_verification_status, availability
    )
    values(v_application.user_id, v_application.transport_type, 'approved', 'approved', false)
    on conflict(user_id) do update
    set transport_type = excluded.transport_type,
        id_verification_status = 'approved',
        licence_verification_status = 'approved',
        availability = false,
        updated_at = now();

    insert into public.user_roles(user_id, role, granted_by)
    values(v_application.user_id, 'rider', auth.uid())
    on conflict(user_id, role) do update
    set is_active = true, granted_by = auth.uid();

    update public.rider_applications
    set status = 'approved', review_note = v_note, updated_at = now()
    where id = p_application_id;
  elsif p_decision = 'reject' then
    update public.rider_applications
    set status = 'rejected', review_note = v_note, updated_at = now()
    where id = p_application_id;
  else
    update public.rider_applications
    set status = 'additional_information_required',
        review_note = v_note,
        updated_at = now()
    where id = p_application_id;
  end if;
end;
$$;

revoke all on function public.submit_rider_application(jsonb) from public, anon;
grant execute on function public.submit_rider_application(jsonb) to authenticated;
revoke all on function public.review_rider_application(uuid, text, text) from public, anon, authenticated;
grant execute on function public.review_rider_application(uuid, text, text) to authenticated;

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values(
  'rider-verification',
  'rider-verification',
  false,
  10485760,
  array['image/jpeg','image/png','image/webp','application/pdf']
)
on conflict(id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy "rider verification owner read"
on storage.objects
for select
using(
  bucket_id = 'rider-verification'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.is_admin()
  )
);

create policy "rider verification owner upload"
on storage.objects
for insert
with check(
  bucket_id = 'rider-verification'
  and (storage.foldername(name))[1] = auth.uid()::text
);

create or replace function public.review_vendor_application(p_application_id uuid,p_decision text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_application public.vendor_applications%rowtype;
begin
  if not public.is_admin() then raise exception 'Administrator account required'; end if;
  if p_decision not in ('approve','reject') then raise exception 'Invalid vendor application decision'; end if;
  select * into v_application
  from public.vendor_applications
  where id = p_application_id
  for update;
  if not found then raise exception 'Vendor application not found'; end if;

  if p_decision = 'approve' then
    insert into public.vendor_profiles(user_id,business_name,category,approval_status)
    values(
      v_application.user_id,
      v_application.business_name,
      case
        when v_application.business_category in ('Groceries','Food','Pharmacy','Home essentials')
        then v_application.business_category
        else 'Groceries'
      end,
      'approved'
    )
    on conflict(user_id) do update
    set business_name = excluded.business_name,
        category = excluded.category,
        approval_status = 'approved';

    insert into public.user_roles(user_id, role, granted_by)
    values(v_application.user_id, 'vendor', auth.uid())
    on conflict(user_id, role) do update
    set is_active = true, granted_by = auth.uid();

    update public.vendor_applications
    set status = 'approved', updated_at = now()
    where id = p_application_id;
  else
    update public.vendor_applications
    set status = 'rejected', updated_at = now()
    where id = p_application_id;
  end if;
end;
$$;

revoke all on function public.review_vendor_application(uuid,text) from public, anon;
grant execute on function public.review_vendor_application(uuid,text) to authenticated;

create or replace function public.claim_delivery(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
begin
  if not public.has_role('rider') then
    raise exception 'Rider account required';
  end if;
  if not exists(
    select 1
      from public.rider_profiles rp
     where rp.user_id = auth.uid()
       and rp.availability = true
       and rp.id_verification_status = 'approved'
       and rp.licence_verification_status = 'approved'
  ) then
    raise exception 'Rider must be approved and available';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id
  for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.status <> 'ready_for_pickup' or v_order.rider_id is not null then
    raise exception 'Job no longer available';
  end if;
  if not exists(
    select 1
      from public.profiles p
     where p.id = auth.uid()
       and p.county = v_order.county
  ) then
    raise exception 'Job is outside your registered county';
  end if;

  update public.orders
  set rider_id = auth.uid(), status = 'assigned', updated_at = now()
  where id = p_order_id;
  insert into public.delivery_events(order_id, actor_id, status, note)
  values(p_order_id, auth.uid(), 'assigned', 'Rider accepted delivery');
end;
$$;

revoke all on function public.claim_delivery(uuid) from public, anon;
grant execute on function public.claim_delivery(uuid) to authenticated;
