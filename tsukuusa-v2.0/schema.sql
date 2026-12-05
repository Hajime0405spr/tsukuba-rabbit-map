-- 新規 Supabase プロジェクト用。旧版のテーブルとは別に作成する。
begin;
create table public.rabbit_sightings (
 id uuid primary key default gen_random_uuid(),
 lat numeric(8,5) not null check(lat between 36.078 and 36.127),
 lng numeric(8,5) not null check(lng between 140.090 and 140.117),
 day date,
 precision text not null default 'exact' check(precision in ('exact','month','unknown')),
 band text check(band in ('morning','daytime','evening','night')),
 check((precision='unknown' and day is null) or (precision='exact' and day is not null) or (precision='month' and day is not null and extract(day from day)=1)),
 check(band is null or minute is null),
 minute integer check(minute between 0 and 1439 and minute % 15 = 0),
 count integer not null check(count between 1 and 50),
 delete_hash text not null unique,
 created_at timestamptz not null default now(),
 reported boolean not null default false
);
alter table public.rabbit_sightings enable row level security;
revoke all on public.rabbit_sightings from public, anon, authenticated;
create function public.list_sightings(p_after uuid default null)
returns table(id uuid,lat numeric,lng numeric,day date,minute integer,count integer,precision text,band text)
language sql stable security definer set search_path='' as $$
 select s.id,s.lat,s.lng,s.day,s.minute,s.count,s.precision,s.band from public.rabbit_sightings s
 where s.created_at <= now()-interval '24 hours' and (p_after is null or s.id>p_after) order by s.id limit 500;
$$;
create function public.submit_sighting(p_lat numeric,p_lng numeric,p_day date,p_minute integer,p_count integer,p_key uuid,p_precision text,p_band text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_day > (now() at time zone 'Asia/Tokyo')::date or (p_precision='exact' and (p_day + make_interval(mins=>coalesce(p_minute,0))) > (now() at time zone 'Asia/Tokyo')) then raise exception 'future date'; end if;
 insert into public.rabbit_sightings(lat,lng,day,minute,count,precision,band,delete_hash) values(round(p_lat,5),round(p_lng,5),p_day,p_minute,p_count,p_precision,p_band,encode(sha256(convert_to(p_key::text,'UTF8')),'hex'));
 return true;
end; $$;
create function public.delete_sighting(p_key uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin delete from public.rabbit_sightings where delete_hash=encode(sha256(convert_to(p_key::text,'UTF8')),'hex'); return found; end; $$;
create function public.report_sighting(p_id uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin update public.rabbit_sightings set reported=true where id=p_id and created_at<=now()-interval '24 hours'; return found; end; $$;
revoke all on function public.list_sightings(uuid),public.submit_sighting(numeric,numeric,date,integer,integer,uuid,text,text),public.delete_sighting(uuid),public.report_sighting(uuid) from public,anon,authenticated;
grant execute on function public.list_sightings(uuid),public.submit_sighting(numeric,numeric,date,integer,integer,uuid,text,text),public.delete_sighting(uuid),public.report_sighting(uuid) to anon;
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
