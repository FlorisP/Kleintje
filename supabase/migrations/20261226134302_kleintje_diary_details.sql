create or replace function kleintje_private.kleintje_sync(op text, payload jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  who uuid := auth.uid();
  member kleintje_private.members%rowtype;
  invite kleintje_private.invites%rowtype;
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
    delete from kleintje_private.members where person=who and expires<=now();
    if exists(select from kleintje_private.members where person=who) then
      return jsonb_build_object('key','cloud');
    end if;
    if op='create' then
      insert into kleintje_private.families(diary) values(candidate) returning id into fid;
      insert into kleintje_private.members(person,family,kind) values(who,fid,'owner');
    else
      delete from kleintje_private.invites
       where code=(payload->>'code')::uuid and expires>now() returning * into invite;
      if not found then raise exception 'bad_invite'; end if;
      insert into kleintje_private.members(person,family,kind,expires)
        values(who,invite.family,invite.kind,
          case when invite.kind='guest' then now()+interval '12 hours' end);
    end if;
    return jsonb_build_object('key','cloud');
  end if;

  select * into member from kleintje_private.members where person=who
    and (expires is null or expires>now());
  if not found then raise exception 'no_access'; end if;
  fid := member.family;
  if op='invite' and member.kind='owner' then
    delete from kleintje_private.invites where family=fid and (expires<=now() or kind=payload->>'role');
    insert into kleintje_private.invites(family,kind) values(fid,payload->>'role')
      returning * into invite;
    return jsonb_build_object('code',invite.code);
  elsif op='revoke' and member.kind='owner' then
    delete from kleintje_private.invites where family=fid;
    delete from kleintje_private.members where family=fid and person<>who;
    return '{}'::jsonb;
  elsif op='delete' and member.kind='owner' then
    delete from kleintje_private.families where id=fid;
    return '{}'::jsonb;
  elsif op='leave' and member.kind<>'owner' then
    delete from kleintje_private.members where person=who;
    return '{}'::jsonb;
  elsif op is null or op not in ('read','write') then
    raise exception 'forbidden';
  end if;
  if op='write' then
    select diary,revision into data,rev from kleintje_private.families where id=fid for update;
    if rev is distinct from (payload->>'revision')::bigint then raise exception 'conflict'; end if;
  else
    select diary,revision into data,rev from kleintje_private.families where id=fid;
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
        if not (extra ?& array['at','kind','ml']) or extra->>'kind' not in ('wet','dirty','both','sleep','milk','discarded','dry','food','medicine')
           or (extra ? 'info' and jsonb_typeof(extra->'info') <> 'object')
           or (extra->>'kind'<>'milk' and extra->>'ml'<>'0')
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
        'sleepType',case when candidate->>'asleep' is not null then candidate->>'sleepType' end,
        'sleepNote',case when candidate->>'asleep' is not null then candidate->>'sleepNote' end,
        'bottleNote',case when candidate->>'made' is not null then candidate->>'bottleNote' end,
        'pickedMl',case when candidate->>'made' is not null then candidate->'pickedMl' end);

    end if;
  elsif op='write' then
    data := candidate;
  end if;
  if op='write' then
    update kleintje_private.families set diary=data,revision=revision+1 where id=fid returning revision into rev;
  end if;
  if member.kind='guest' then
    data := data || jsonb_build_object('entries',recent,'stock','[]'::jsonb,'note','');
  end if;
  return jsonb_build_object('log',data,'role',member.kind,'revision',rev,
     'expiry',floor(extract(epoch from member.expires))::bigint);
end $$;
