begin;
alter table public.rabbit_sightings alter column lat type numeric(8,5), alter column lng type numeric(8,5);
create or replace function public.submit_sighting(p_lat numeric,p_lng numeric,p_day date,p_minute integer,p_count integer,p_key uuid,p_precision text,p_band text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_day > (now() at time zone 'Asia/Tokyo')::date or (p_precision='exact' and (p_day + make_interval(mins=>coalesce(p_minute,0))) > (now() at time zone 'Asia/Tokyo')) then raise exception 'future date'; end if;
 insert into public.rabbit_sightings(lat,lng,day,minute,count,precision,band,delete_hash) values(round(p_lat,5),round(p_lng,5),p_day,p_minute,p_count,p_precision,p_band,encode(sha256(convert_to(p_key::text,'UTF8')),'hex'));
 return true;
end; $$;
create function public.update_sighting(p_lat numeric,p_lng numeric,p_day date,p_minute integer,p_count integer,p_key uuid,p_precision text,p_band text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_day > (now() at time zone 'Asia/Tokyo')::date or (p_precision='exact' and (p_day + make_interval(mins=>coalesce(p_minute,0))) > (now() at time zone 'Asia/Tokyo')) then raise exception 'future date'; end if;
 update public.rabbit_sightings set lat=round(p_lat,5),lng=round(p_lng,5),day=p_day,minute=p_minute,count=p_count,precision=p_precision,band=p_band,created_at=now() where delete_hash=encode(sha256(convert_to(p_key::text,'UTF8')),'hex');
 if not found then raise exception 'not found'; end if;
 return true;
end; $$;
create function public.get_own_sighting(p_key uuid) returns table(id uuid,lat numeric,lng numeric,day date,minute integer,count integer,precision text,band text) language sql stable security definer set search_path='' as $$ select s.id,s.lat,s.lng,s.day,s.minute,s.count,s.precision,s.band from public.rabbit_sightings s where s.delete_hash=encode(sha256(convert_to(p_key::text,'UTF8')),'hex'); $$;
revoke all on function public.get_own_sighting(uuid),public.update_sighting(numeric,numeric,date,integer,integer,uuid,text,text) from public,anon,authenticated;
grant execute on function public.get_own_sighting(uuid),public.update_sighting(numeric,numeric,date,integer,integer,uuid,text,text) to anon;
commit;
