create table if not exists public.audit_logs(
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles(id),
  actor_role text,
  action_type text not null,
  target_entity text not null,
  target_entity_id text,
  previous_values jsonb,
  new_values jsonb,
  reason text,
  request_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.audit_logs enable row level security;

create policy "audit logs admin read"
on public.audit_logs
for select
using(public.is_admin());

revoke insert, update, delete on public.audit_logs from public, anon, authenticated;
grant select on public.audit_logs to authenticated;

create table if not exists public.ledger_accounts(
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  normal_balance text not null check(normal_balance in ('debit','credit')),
  is_active boolean not null default true
);

insert into public.ledger_accounts(code,name,normal_balance) values
('customer_payments','Customer payments liability','credit'),
('vendor_payments','Vendor settlement liability','credit'),
('rider_payments','Rider settlement liability','credit'),
('platform_revenue','Platform revenue','credit'),
('payment_processor','Payment processor and collection','debit'),
('refunds','Refunds payable','debit')
on conflict(code) do nothing;

alter table public.ledger_accounts enable row level security;
create policy "admin ledger account read"
on public.ledger_accounts for select using(public.is_admin());

create table if not exists public.ledger_transactions(
  id uuid primary key default gen_random_uuid(),
  reference_type text not null,
  reference_id uuid not null,
  description text not null,
  status text not null default 'posted' check(status in ('posted','voided')),
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  unique(reference_type, reference_id)
);

alter table public.ledger_transactions enable row level security;
create policy "admin ledger transaction read"
on public.ledger_transactions for select using(public.is_admin());

create table if not exists public.ledger_entries(
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.ledger_transactions(id),
  account_id uuid not null references public.ledger_accounts(id),
  debit_kes integer not null default 0 check(debit_kes >= 0),
  credit_kes integer not null default 0 check(credit_kes >= 0),
  created_at timestamptz not null default now(),
  check((debit_kes > 0 and credit_kes = 0) or (credit_kes > 0 and debit_kes = 0))
);

alter table public.ledger_entries enable row level security;
create policy "admin ledger entry read"
on public.ledger_entries for select using(public.is_admin());

revoke insert, update, delete on public.ledger_transactions from public, anon, authenticated;
revoke insert, update, delete on public.ledger_entries from public, anon, authenticated;

create or replace function public.post_order_payment_ledger(p_order_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_transaction_id uuid;
  v_collection_account uuid;
  v_vendor_account uuid;
  v_rider_account uuid;
  v_revenue_account uuid;
  v_vendor_commission integer;
  v_rider_commission integer;
  v_vendor_net integer;
  v_rider_net integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Service role required';
  end if;
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.payment_status <> 'paid' then raise exception 'Order payment is not verified'; end if;
  if exists(select 1 from public.ledger_transactions where reference_type='order_payment' and reference_id=p_order_id) then
    select id into v_transaction_id
    from public.ledger_transactions
    where reference_type='order_payment' and reference_id=p_order_id;
    return v_transaction_id;
  end if;

  select id into v_collection_account from public.ledger_accounts where code='payment_processor';
  select id into v_vendor_account from public.ledger_accounts where code='vendor_payments';
  select id into v_rider_account from public.ledger_accounts where code='rider_payments';
  select id into v_revenue_account from public.ledger_accounts where code='platform_revenue';

  v_vendor_commission := round(v_order.subtotal_kes * 0.10);
  v_rider_commission := round(v_order.delivery_fee_kes * 0.10);
  v_vendor_net := v_order.subtotal_kes - v_vendor_commission;
  v_rider_net := v_order.delivery_fee_kes - v_rider_commission;

  insert into public.ledger_transactions(reference_type,reference_id,description)
  values('order_payment',p_order_id,'Verified customer payment and settlement allocation')
  returning id into v_transaction_id;

  insert into public.ledger_entries(transaction_id,account_id,debit_kes)
  values(v_transaction_id,v_collection_account,v_order.total_kes);

  if v_vendor_net > 0 then
    insert into public.ledger_entries(transaction_id,account_id,credit_kes)
    values(v_transaction_id,v_vendor_account,v_vendor_net);
  end if;
  if v_rider_net > 0 then
    insert into public.ledger_entries(transaction_id,account_id,credit_kes)
    values(v_transaction_id,v_rider_account,v_rider_net);
  end if;
  if v_vendor_commission + v_rider_commission + v_order.service_fee_kes > 0 then
    insert into public.ledger_entries(transaction_id,account_id,credit_kes)
    values(v_transaction_id,v_revenue_account,
      v_vendor_commission + v_rider_commission + v_order.service_fee_kes);
  end if;

  if (
    select coalesce(sum(debit_kes),0) - coalesce(sum(credit_kes),0)
    from public.ledger_entries
    where transaction_id=v_transaction_id
  ) <> 0 then
    raise exception 'Ledger transaction is unbalanced';
  end if;

  insert into public.audit_logs(actor_id,actor_role,action_type,target_entity,target_entity_id,new_values,reason)
  values(auth.uid(),'service_role','ledger_posted','order',p_order_id::text,
    jsonb_build_object('transaction_id',v_transaction_id,'order_total',v_order.total_kes),
    'Verified payment allocation');
  return v_transaction_id;
end;
$$;

revoke all on function public.post_order_payment_ledger(uuid) from public, anon, authenticated;
grant execute on function public.post_order_payment_ledger(uuid) to service_role;

create table if not exists public.payout_requests(
  id uuid primary key default gen_random_uuid(),
  recipient_type text not null check(recipient_type in ('vendor','rider')),
  recipient_id uuid not null references public.profiles(id),
  amount_kes integer not null check(amount_kes > 0),
  status text not null default 'pending_review'
    check(status in ('pending_review','approved','rejected','processing','paid','failed','reconciliation_required')),
  approved_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  review_reason text,
  provider_reference text,
  created_at timestamptz not null default now()
);

alter table public.payout_requests enable row level security;

create policy "payout recipient or finance admin read"
on public.payout_requests
for select
using(recipient_id=auth.uid() or public.is_admin());

revoke insert, update, delete on public.payout_requests from public, anon, authenticated;
grant select on public.payout_requests to authenticated;

create or replace function public.request_payout(p_recipient_type text,p_amount_kes integer)
returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare
  v_request_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_recipient_type not in ('vendor','rider') then raise exception 'Invalid recipient type'; end if;
  if p_amount_kes is null or p_amount_kes <= 0 then raise exception 'Invalid payout amount'; end if;
  if p_recipient_type='vendor' and not public.has_role('vendor') then raise exception 'Vendor role required'; end if;
  if p_recipient_type='rider' and not public.has_role('rider') then raise exception 'Rider role required'; end if;
  if exists(select 1 from public.payout_requests where recipient_id=auth.uid() and recipient_type=p_recipient_type and status='pending_review') then
    raise exception 'A pending payout request already exists';
  end if;
  insert into public.payout_requests(recipient_type,recipient_id,amount_kes)
  values(p_recipient_type,auth.uid(),p_amount_kes)
  returning id into v_request_id;
  return v_request_id;
end;
$$;

create or replace function public.review_payout(p_request_id uuid,p_decision text,p_reason text default null)
returns void
language plpgsql
security definer
set search_path=public
as $$
declare
  v_request public.payout_requests%rowtype;
begin
  if not public.is_admin() then raise exception 'Administrator account required'; end if;
  if p_decision not in ('approve','reject') then raise exception 'Invalid payout decision'; end if;
  select * into v_request from public.payout_requests where id=p_request_id for update;
  if not found then raise exception 'Payout request not found'; end if;
  if v_request.recipient_id=auth.uid() then raise exception 'Cannot approve your own payout'; end if;
  if v_request.status<> 'pending_review' then raise exception 'Payout is no longer pending'; end if;
  update public.payout_requests
  set status=case when p_decision='approve' then 'approved' else 'rejected' end,
      approved_by=case when p_decision='approve' then auth.uid() else null end,
      reviewed_at=now(),
      review_reason=nullif(trim(coalesce(p_reason,'')),'')
  where id=p_request_id;
  insert into public.audit_logs(actor_id,actor_role,action_type,target_entity,target_entity_id,previous_values,new_values,reason)
  values(auth.uid(),'admin','payout_'||p_decision,'payout_request',p_request_id::text,
    jsonb_build_object('status',v_request.status),
    jsonb_build_object('status',case when p_decision='approve' then 'approved' else 'rejected' end),
    p_reason);
end;
$$;

revoke all on function public.request_payout(text,integer) from public, anon;
grant execute on function public.request_payout(text,integer) to authenticated;
revoke all on function public.review_payout(uuid,text,text) from public, anon, authenticated;
grant execute on function public.review_payout(uuid,text,text) to authenticated;
