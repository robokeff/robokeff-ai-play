-- פרטיות התלמידים ב-Aikeff (24.12.2026)
-- הנתונים לא זזים ולא נמחקים. מוסד מוגן (access_code) נפתח רק עם קוד מוסד אקראי, לא עם השם שלו.
-- הקוד האקראי נוצר בתוך מסד הנתונים ומוצג רק במסך הניהול של מכשיר מחובר. לא כותבים אותו כאן.

alter table public.aikeff_orgs
  add column if not exists access_code text unique,
  add column if not exists legacy_open boolean not null default false, -- true: גרסאות עד 0.1.88 עדיין נכנסות עם שם המוסד
  add column if not exists claim_fails integer not null default 0,
  add column if not exists claim_locked_until timestamptz;

insert into public.aikeff_orgs (org, admin_hash, updated_at) values ('robokeff', null, to_timestamp(0))
on conflict (org) do nothing;

update public.aikeff_orgs o
set legacy_open = true,
    access_code = (
      select 'rk-' || string_agg(substr('abcdefghjkmnpqrstuvwxyz23456789', 1 + (get_byte(b, i) % 31), 1) || case when i in (3, 7) then '-' else '' end, '' order by i)
      from (select extensions.gen_random_bytes(12) b) r, generate_series(0, 11) i)
where o.org = 'robokeff' and o.access_code is null;

-- קוד מוסד → המוסד. שגיאה אם זה שם של מוסד מוגן.
create or replace function public.aikeff_resolve(p_org text) returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare o text := lower(trim(p_org)); r public.aikeff_orgs;
begin
  select * into r from public.aikeff_orgs where access_code = o;
  if found then return r.org; end if;
  select * into r from public.aikeff_orgs where org = o;
  if found and r.access_code is not null and not r.legacy_open then raise exception 'access code required'; end if;
  if o is null or length(o) < 8 or length(o) > 40 then raise exception 'bad org'; end if;
  return o;
end $$;

create or replace function public.aikeff_pull(p_org text) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare o text := public.aikeff_resolve(p_org);
begin
  return jsonb_build_object(
    'players', coalesce((select jsonb_agg(jsonb_build_object(
        'id', id, 'name', name, 'color', color, 'pinHash', pin_hash, 'approved', approved,
        'entries', entries, 'deleted', deleted, 'updatedAt', (extract(epoch from updated_at) * 1000)::bigint))
      from public.aikeff_players where org = o), '[]'::jsonb),
    'admin', (select jsonb_build_object('hash', admin_hash, 'updatedAt', (extract(epoch from updated_at) * 1000)::bigint)
      from public.aikeff_orgs where org = o and admin_hash is not null));
end $$;

create or replace function public.aikeff_push(p_org text, p_players jsonb, p_admin jsonb default null) returns integer
language plpgsql security definer set search_path to 'public' as $$
declare
  o text := public.aikeff_resolve(p_org);
  r jsonb;
  n integer := 0;
begin
  if jsonb_typeof(p_players) <> 'array' or jsonb_array_length(p_players) > 500 then
    raise exception 'bad players';
  end if;
  for r in select * from jsonb_array_elements(p_players) loop
    insert into public.aikeff_players as t (org, id, name, color, pin_hash, approved, entries, deleted, updated_at)
    values (
      o, left(r->>'id', 40), left(coalesce(r->>'name', ''), 40), coalesce((r->>'color')::bigint, 0),
      left(r->>'pinHash', 80), coalesce((r->>'approved')::boolean, true), coalesce((r->>'entries')::integer, 0),
      coalesce((r->>'deleted')::boolean, false), to_timestamp(coalesce((r->>'updatedAt')::bigint, 0) / 1000.0))
    on conflict (org, id) do update set
      name = excluded.name, color = excluded.color, pin_hash = excluded.pin_hash,
      approved = excluded.approved, entries = greatest(t.entries, excluded.entries),
      deleted = excluded.deleted, updated_at = excluded.updated_at
    where excluded.updated_at > t.updated_at;
    n := n + 1;
  end loop;
  -- הקוד ההתחלתי הישן (ה-hash למטה) בוטל ולא מתקבל יותר
  if p_admin is not null and p_admin->>'hash' ~ '^[0-9a-f]{64}$' and p_admin->>'hash' <> '6d0f2795eb791eabb99d6c102063af70242b60ed662967fca929dbb293550896' then
    insert into public.aikeff_orgs as a (org, admin_hash, updated_at)
    values (o, p_admin->>'hash', to_timestamp(coalesce((p_admin->>'updatedAt')::bigint, 0) / 1000.0))
    on conflict (org) do update set admin_hash = excluded.admin_hash, updated_at = excluded.updated_at
    where excluded.updated_at > a.updated_at;
  end if;
  return n;
end $$;

-- מכשיר שלא מחובר למוסד: רושם תלמיד חדש שמחכה לאישור, ומקבל תשובה רק על תלמידים שהקוד שלהם נמצא אצלו.
create or replace function public.aikeff_guest(p_players jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  o constant text := 'robokeff';
  r jsonb; t public.aikeff_players; res jsonb := '[]'::jsonb; v_id text; v_pin text;
begin
  if jsonb_typeof(p_players) <> 'array' or jsonb_array_length(p_players) > 40 then raise exception 'bad players'; end if;
  for r in select * from jsonb_array_elements(p_players) loop
    v_id := r->>'id'; v_pin := r->>'pinHash';
    continue when v_id is null or v_id !~ '^[0-9]{10,20}$' or v_pin is null or v_pin !~ '^[0-9a-f]{64}$';
    select * into t from public.aikeff_players where org = o and id = v_id;
    if not found then
      continue when (select count(*) from public.aikeff_players where org = o and not approved and not deleted) >= 300;
      insert into public.aikeff_players (org, id, name, color, pin_hash, approved, entries, deleted, updated_at)
      values (o, v_id, left(coalesce(r->>'name', ''), 40), coalesce((r->>'color')::bigint, 0), v_pin, false, 0, false, now())
      on conflict do nothing;
      select * into t from public.aikeff_players where org = o and id = v_id;
    elsif t.pin_hash is distinct from v_pin then
      -- המנהל איפס או החליף את הקוד: לא מוסרים פרטים
      if t.pin_hash is null and not t.deleted and coalesce((r->>'newPin')::boolean, false) then
        update public.aikeff_players set pin_hash = v_pin, updated_at = now() where org = o and id = v_id returning * into t;
      else
        res := res || jsonb_build_object('id', v_id, 'state', case when t.deleted then 'deleted' when t.pin_hash is null then 'reset' else 'pin_changed' end);
        continue;
      end if;
    else
      update public.aikeff_players set entries = greatest(entries, least(coalesce((r->>'entries')::integer, 0), 1000000))
      where org = o and id = v_id;
    end if;
    res := res || jsonb_build_object('id', v_id, 'state', case when t.deleted then 'deleted' when t.approved then 'approved' else 'pending' end, 'name', t.name);
  end loop;
  return res;
end $$;

-- מכשיר שהיה מחובר לפני הגרסה הזו: עם קוד מנהל + תלמיד ששמור בו, מקבל את קוד המוסד.
-- אם במוסד עוד אין קוד מנהל, הקוד ההתחלתי הישן משמש פעם אחת בלבד: לקביעת קוד חדש.
create or replace function public.aikeff_claim(p_proof jsonb, p_admin_hash text, p_new_admin_hash text default null) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  old_default constant text := '6d0f2795eb791eabb99d6c102063af70242b60ed662967fca929dbb293550896';
  g public.aikeff_orgs;
begin
  if jsonb_typeof(p_proof) <> 'array' or jsonb_array_length(p_proof) > 500 then raise exception 'bad proof'; end if;
  if not exists (select 1 from jsonb_array_elements(p_proof) e
      join public.aikeff_players t on t.org = 'robokeff' and t.id = e->>'id' and t.pin_hash = e->>'pinHash') then
    return jsonb_build_object('state', 'unknown_device');
  end if;
  select * into g from public.aikeff_orgs where org = 'robokeff' for update;
  if g.claim_locked_until > now() then return jsonb_build_object('state', 'locked'); end if;
  if p_admin_hash is distinct from coalesce(g.admin_hash, old_default) then
    update public.aikeff_orgs set
      claim_fails = case when claim_fails >= 7 then 0 else claim_fails + 1 end,
      claim_locked_until = case when claim_fails >= 7 then now() + interval '30 minutes' end
    where org = g.org;
    return jsonb_build_object('state', 'wrong');
  end if;
  if g.admin_hash is null then
    if p_new_admin_hash is null or p_new_admin_hash !~ '^[0-9a-f]{64}$' or p_new_admin_hash = old_default then
      return jsonb_build_object('state', 'choose_new');
    end if;
    update public.aikeff_orgs set admin_hash = p_new_admin_hash, updated_at = now() where org = g.org;
  end if;
  update public.aikeff_orgs set claim_fails = 0, claim_locked_until = null where org = g.org;
  return jsonb_build_object('state', 'ok', 'code', g.access_code);
end $$;

revoke all on function public.aikeff_resolve(text) from public, anon, authenticated;
grant execute on function public.aikeff_guest(jsonb), public.aikeff_claim(jsonb, text, text) to anon, authenticated;

-- צעד אחרון, רק אחרי שהגרסה החדשה פורסמה: סוגר את הגישה של גרסאות ישנות.
-- update public.aikeff_orgs set legacy_open = false where org = 'robokeff';
