-- Gym: Duell-Modus. Einmal komplett im SQL-Editor ausführen (mehrfach ausführen schadet nicht).
-- Gespeichert werden nur Name, Elo, Duelle und Punkte, keine Gewichte oder Messungen.
create schema if not exists duell;
revoke all on schema duell from public;

create table if not exists duell.players(
  id uuid primary key default gen_random_uuid(), code text unique not null, name text not null,
  secret bytea not null, elo int not null default 1000, wins int not null default 0, losses int not null default 0,
  draws int not null default 0, created timestamptz not null default now(), seen timestamptz not null default now());
create table if not exists duell.friends(
  a uuid not null references duell.players on delete cascade, b uuid not null references duell.players on delete cascade,
  primary key(a,b), check(a<>b));
create table if not exists duell.duels(
  id uuid primary key default gen_random_uuid(),
  a uuid not null references duell.players on delete cascade, b uuid not null references duell.players on delete cascade,
  state text not null default 'pending' check(state in('pending','active','done','void')),
  created timestamptz not null default now(), starts timestamptz, ends timestamptz,
  a_tr int not null default 0, a_pr int not null default 0, b_tr int not null default 0, b_pr int not null default 0,
  a_at timestamptz, b_at timestamptz, a_delta int not null default 0, b_delta int not null default 0, check(a<>b));
create unique index if not exists duel_pair on duell.duels(least(a,b),greatest(a,b)) where state in('pending','active');
create index if not exists duel_a on duell.duels(a); create index if not exists duel_b on duell.duels(b);
alter table duell.players enable row level security; alter table duell.friends enable row level security; alter table duell.duels enable row level security;

create or replace function duell.auth(p_id uuid,p_secret text) returns void language plpgsql security definer set search_path='' as $$
begin
  update duell.players set seen=now() where id=p_id and secret=sha256(convert_to(p_secret,'UTF8'));
  if not found then raise exception 'auth'; end if;
end $$;

create or replace function duell.clean_name(p text) returns text language sql immutable set search_path='' as
$$ select left(btrim(regexp_replace(coalesce(p,''),'[[:cntrl:]<>]','','g')),24) $$;

-- Beendet abgelaufene Duelle genau einmal und verrechnet Elo (K=32)
create or replace function duell.settle(p_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare d record; ea int; eb int; pa int; pb int; sc numeric; x int;
begin
  delete from duell.duels where state='pending' and created<now()-interval '7 days' and p_id in(a,b);
  for d in select * from duell.duels where state='active' and p_id in(a,b) and now()>=ends
      and (now()>ends+interval '12 hours' or (a_at>=ends and b_at>=ends)) order by ends for update skip locked loop
    perform 1 from duell.players where id in(d.a,d.b) order by id for update;
    select elo into ea from duell.players where id=d.a; select elo into eb from duell.players where id=d.b;
    if d.a_tr=0 and d.b_tr=0 then update duell.duels set state='void' where id=d.id; continue; end if;
    pa:=d.a_tr*10+d.a_pr; pb:=d.b_tr*10+d.b_pr;
    sc:=case when pa>pb then 1 when pa<pb then 0 else .5 end;
    x:=round(32*(sc-1/(1+power(10::numeric,(eb-ea)/400.0))));
    if sc=1 then x:=greatest(x,1); elsif sc=0 then x:=least(x,-1); end if;
    update duell.players set elo=greatest(100,elo+x),wins=wins+(sc=1)::int,losses=losses+(sc=0)::int,draws=draws+(sc=.5)::int where id=d.a;
    update duell.players set elo=greatest(100,elo-x),wins=wins+(sc=0)::int,losses=losses+(sc=1)::int,draws=draws+(sc=.5)::int where id=d.b;
    update duell.duels set state='done',a_delta=x,b_delta=-x where id=d.id;
  end loop;
end $$;

create or replace function duell.view(p_id uuid) returns json language sql stable security definer set search_path='' as $$
  select json_build_object('now',(extract(epoch from now())*1000)::bigint,
    'me',(select json_build_object('id',id,'name',name,'code',code,'elo',elo,'w',wins,'l',losses,'d',draws) from duell.players where id=p_id),
    'friends',coalesce((select json_agg(json_build_object('id',p.id,'name',p.name,'elo',p.elo,'w',p.wins,'l',p.losses,'d',p.draws) order by p.elo desc,p.name)
      from duell.friends f join duell.players p on p.id=f.b where f.a=p_id),'[]'),
    'duels',coalesce((select json_agg(x order by x.t desc) from (select d.id,d.state,d.a=p_id mine,p.id opp,p.name,
      (extract(epoch from coalesce(d.starts,d.created))*1000)::bigint t,(extract(epoch from d.starts)*1000)::bigint starts,(extract(epoch from d.ends)*1000)::bigint ends,
      case when d.a=p_id then d.a_tr else d.b_tr end tr,case when d.a=p_id then d.a_pr else d.b_pr end pr,
      case when d.a=p_id then d.b_tr else d.a_tr end otr,case when d.a=p_id then d.b_pr else d.a_pr end opr,
      case when d.a=p_id then d.a_delta else d.b_delta end delta
      from duell.duels d join duell.players p on p.id=case when d.a=p_id then d.b else d.a end
      where p_id in(d.a,d.b) order by d.created desc limit 30) x),'[]')) $$;

create or replace function public.vs_join(p_name text,p_secret text) returns json language plpgsql security definer set search_path='' as $$
declare c text; n text:=duell.clean_name(p_name); i uuid; z text:='ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  if n='' then raise exception 'name'; end if;
  if length(coalesce(p_secret,''))<32 or length(p_secret)>200 then raise exception 'secret'; end if;
  if (select count(*) from duell.players)>=500 then raise exception 'full'; end if;
  loop
    select string_agg(substr(z,1+floor(random()*length(z))::int,1),'') into c from generate_series(1,6);
    begin insert into duell.players(code,name,secret) values(c,n,sha256(convert_to(p_secret,'UTF8'))) returning id into i; exit;
    exception when unique_violation then null; end;
  end loop;
  return duell.view(i);
end $$;

create or replace function public.vs_state(p_id uuid,p_secret text) returns json language plpgsql security definer set search_path='' as $$
begin perform duell.auth(p_id,p_secret); perform duell.settle(p_id); return duell.view(p_id); end $$;

create or replace function public.vs_name(p_id uuid,p_secret text,p_name text) returns json language plpgsql security definer set search_path='' as $$
begin perform duell.auth(p_id,p_secret); if duell.clean_name(p_name)='' then raise exception 'name'; end if;
  update duell.players set name=duell.clean_name(p_name) where id=p_id; return duell.view(p_id); end $$;

create or replace function public.vs_add(p_id uuid,p_secret text,p_code text) returns json language plpgsql security definer set search_path='' as $$
declare o uuid;
begin perform duell.auth(p_id,p_secret);
  select id into o from duell.players where code=upper(regexp_replace(coalesce(p_code,''),'[^A-Za-z0-9]','','g'));
  if o is null then raise exception 'code'; end if; if o=p_id then raise exception 'self'; end if;
  if (select count(*) from duell.friends where a=p_id)>=50 then raise exception 'full'; end if;
  insert into duell.friends values(p_id,o),(o,p_id) on conflict do nothing; return duell.view(p_id); end $$;

create or replace function public.vs_unfriend(p_id uuid,p_secret text,p_opp uuid) returns json language plpgsql security definer set search_path='' as $$
begin perform duell.auth(p_id,p_secret);
  if exists(select 1 from duell.duels where state='active' and least(a,b)=least(p_id,p_opp) and greatest(a,b)=greatest(p_id,p_opp)) then raise exception 'running'; end if;
  delete from duell.friends where (a=p_id and b=p_opp) or (a=p_opp and b=p_id);
  delete from duell.duels where state='pending' and least(a,b)=least(p_id,p_opp) and greatest(a,b)=greatest(p_id,p_opp);
  return duell.view(p_id); end $$;

create or replace function public.vs_challenge(p_id uuid,p_secret text,p_opp uuid) returns json language plpgsql security definer set search_path='' as $$
begin perform duell.auth(p_id,p_secret); perform duell.settle(p_id);
  if not exists(select 1 from duell.friends where a=p_id and b=p_opp) then raise exception 'friend'; end if;
  insert into duell.duels(a,b) values(p_id,p_opp) on conflict do nothing;
  return duell.view(p_id); end $$;

create or replace function public.vs_answer(p_id uuid,p_secret text,p_duel uuid,p_yes boolean) returns json language plpgsql security definer set search_path='' as $$
begin perform duell.auth(p_id,p_secret);
  if p_yes then update duell.duels set state='active',starts=now(),ends=now()+interval '7 days' where id=p_duel and b=p_id and state='pending';
  else delete from duell.duels where id=p_duel and p_id in(a,b) and state='pending'; end if;
  return duell.view(p_id); end $$;

create or replace function public.vs_report(p_id uuid,p_secret text,p_duel uuid,p_tr int,p_pr int) returns json language plpgsql security definer set search_path='' as $$
declare t int:=least(3,greatest(0,coalesce(p_tr,0))); q int:=least(70,greatest(0,coalesce(p_pr,0)));
begin perform duell.auth(p_id,p_secret);
  update duell.duels set a_tr=t,a_pr=q,a_at=now() where id=p_duel and a=p_id and state='active' and now()<=ends+interval '12 hours';
  update duell.duels set b_tr=t,b_pr=q,b_at=now() where id=p_duel and b=p_id and state='active' and now()<=ends+interval '12 hours';
  perform duell.settle(p_id); return duell.view(p_id); end $$;

create or replace function public.vs_leave(p_id uuid,p_secret text) returns json language plpgsql security definer set search_path='' as $$
begin perform duell.auth(p_id,p_secret); delete from duell.players where id=p_id; return '{"ok":true}'::json; end $$;

-- Nur diese Funktionen sind von außen erreichbar, die Tabellen nie
revoke all on all tables in schema duell from public,anon,authenticated;
revoke execute on all functions in schema duell from public,anon,authenticated;
do $$ declare f text; begin
  for f in select oid::regprocedure::text from pg_proc where pronamespace='public'::regnamespace and proname like 'vs\_%' loop
    execute format('revoke execute on function %s from public',f); execute format('grant execute on function %s to anon,authenticated',f);
  end loop; end $$;
