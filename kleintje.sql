-- Reintje 2.0. Eenmalig uitvoeren in de SQL Editor van je eigen Supabase-project.
begin;
create schema if not exists reintje_private;
revoke all on schema reintje_private from public, anon, authenticated;

create table if not exists reintje_private.families (
  id uuid primary key default gen_random_uuid(),
  diary jsonb not null, revision bigint not null default 0
);
create table if not exists reintje_private.members (
  person uuid primary key references auth.users(id) on delete cascade,
  family uuid not null references reintje_private.families(id) on delete cascade,
  kind text not null check (kind in ('owner','parent','guest')),
  started timestamptz not null default now(), expires timestamptz
);
create table if not exists reintje_private.invites (
  code uuid primary key default gen_random_uuid(),
  family uuid not null references reintje_private.families(id) on delete cascade,
  kind text not null check (kind in ('parent','guest')),
  expires timestamptz not null default now()+interval '15 minutes'
);
create index if not exists members_family on reintje_private.members(family);
create index if not exists invites_family on reintje_private.invites(family);
alter table reintje_private.families enable row level security;
alter table reintje_private.members enable row level security;
alter table reintje_private.invites enable row level security;
revoke all on all tables in schema reintje_private from public, anon, authenticated;

-- Alleen via deze functie. De identiteit komt uitsluitend uit Supabase Auth.
create or replace function reintje_private.reintje_sync(op text, payload jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  who uuid := auth.uid();
  member reintje_private.members%rowtype;
  invite reintje_private.invites%rowtype;
  fid uuid;
  data jsonb;
  candidate jsonb := payload->'log';
  rev bigint;
  recent jsonb;
  extra jsonb;
  n int;
begin
  if who is null then raise exception 'login_required'; end if;
  if op = 'create' or op = 'write' then
    if jsonb_typeof(candidate->'entries') is distinct from 'array'
       or jsonb_typeof(candidate->'goal') is distinct from 'number'
       or octet_length(candidate::text)>4000000 then
      raise exception 'bad_log';
    end if;
  end if;
  if op in ('join','create') then
    delete from reintje_private.members where person=who and expires<=now();
    if exists(select from reintje_private.members where person=who) then
      return jsonb_build_object('key','cloud');
    end if;
    if op='create' then
      insert into reintje_private.families(diary) values(candidate) returning id into fid;
      insert into reintje_private.members(person,family,kind) values(who,fid,'owner');
    else
      delete from reintje_private.invites
       where code=(payload->>'code')::uuid and expires>now() returning * into invite;
      if not found then raise exception 'bad_invite'; end if;
      insert into reintje_private.members(person,family,kind,expires)
        values(who,invite.family,invite.kind,
          case when invite.kind='guest' then now()+interval '12 hours' end);
    end if;
    return jsonb_build_object('key','cloud');
  end if;

  select * into member from reintje_private.members where person=who
    and (expires is null or expires>now());
  if not found then raise exception 'no_access'; end if;
  fid := member.family;
  if op='invite' and member.kind='owner' then
    delete from reintje_private.invites where family=fid and (expires<=now() or kind=payload->>'role');
    insert into reintje_private.invites(family,kind) values(fid,payload->>'role')
      returning * into invite;
    return jsonb_build_object('code',invite.code);
  elsif op='revoke' and member.kind='owner' then
    delete from reintje_private.invites where family=fid;
    delete from reintje_private.members where family=fid and person<>who;
    return '{}'::jsonb;
  elsif op='delete' and member.kind='owner' then
    delete from reintje_private.families where id=fid;
    return '{}'::jsonb;
  elsif op='leave' and member.kind<>'owner' then
    delete from reintje_private.members where person=who;
    return '{}'::jsonb;
  elsif op is null or op not in ('read','write') then
    raise exception 'forbidden';
  end if;
  if op='write' then
    select diary,revision into data,rev from reintje_private.families where id=fid for update;
    if rev is distinct from (payload->>'revision')::bigint then raise exception 'conflict'; end if;
  else
    select diary,revision into data,rev from reintje_private.families where id=fid;
    if rev=(payload->>'revision')::bigint then return jsonb_build_object('unchanged',true); end if;
  end if;
  if member.kind='guest' then
    select coalesce(jsonb_agg(item order by ord),'[]'::jsonb) into recent
      from jsonb_array_elements(data->'entries') with ordinality as x(item,ord)
      where (item->>'at')::timestamptz>=member.started-interval '24 hours';
    if op='write' then
      n := jsonb_array_length(recent);
      if jsonb_array_length(candidate->'entries') not in (n,n+1)
         or candidate->'goal' is distinct from data->'goal'
         or (candidate->'entries') - n is distinct from recent then raise exception 'forbidden'; end if;
      extra := candidate->'entries'->n;
      if extra is not null then
        if not (extra ?& array['at','kind','ml']) or extra->>'kind' not in ('wet','dirty','both','sleep','milk','discarded')
           or jsonb_typeof(extra->'ml') is distinct from 'number'
           or (extra->>'at')::timestamptz is null
           or (extra->>'at')::timestamptz<member.started-interval '24 hours'
           or (extra->>'kind'='sleep' and extra->>'end' is null) then raise exception 'bad_log'; end if;
        recent := recent || jsonb_build_array(extra);
        data := jsonb_set(data,'{entries}',(data->'entries') || jsonb_build_array(extra));
      end if;
      if candidate->>'pickedMl' is not null and
         (jsonb_typeof(candidate->'pickedMl') <> 'number'
          or candidate->>'pickedMl' !~ '^[1-9][0-9]{0,3}$') then
        raise exception 'bad_log';
      end if;
      data := data || jsonb_build_object(
        'made',candidate->'made','sip',candidate->'sip','asleep',candidate->'asleep',
        'pickedMl',case when candidate->>'made' is not null then candidate->'pickedMl' end);

    end if;
  elsif op='write' then
    data := candidate;
  end if;
  if op='write' then
    update reintje_private.families set diary=data,revision=revision+1 where id=fid returning revision into rev;
  end if;
  if member.kind='guest' then
    data := data || jsonb_build_object('entries',recent,'stock','[]'::jsonb,'note','');
  end if;
  return jsonb_build_object('log',data,'role',member.kind,'revision',rev,
     'expiry',floor(extract(epoch from member.expires))::bigint);
end $$;
revoke all on function reintje_private.reintje_sync(text,jsonb) from public,anon;
grant usage on schema reintje_private to authenticated;
grant execute on function reintje_private.reintje_sync(text,jsonb) to authenticated;
create or replace function public.reintje_sync(op text, payload jsonb default '{}'::jsonb)
returns jsonb language sql security invoker set search_path = ''
as $$select reintje_private.reintje_sync(op,payload)$$;
revoke all on function public.reintje_sync(text,jsonb) from public,anon;
grant execute on function public.reintje_sync(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
