create or replace function public.set_rider_availability(p_available boolean)
returns void
language plpgsql
security definer
set search_path=public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.has_role('rider') then raise exception 'Rider role required'; end if;
  update public.rider_profiles
  set availability=p_available,updated_at=now()
  where user_id=auth.uid()
    and id_verification_status='approved'
    and licence_verification_status='approved';
  if not found then raise exception 'Rider verification is incomplete'; end if;
end;
$$;

revoke all on function public.set_rider_availability(boolean) from public, anon;
grant execute on function public.set_rider_availability(boolean) to authenticated;
