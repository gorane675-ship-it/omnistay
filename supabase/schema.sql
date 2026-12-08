-- =====================================================================
-- OmniStay — serveur commun (Supabase)
-- À coller dans Supabase › SQL Editor › New query › Run (une seule fois).
-- Les clients (clé « anon ») ne lisent que les vitrines publiques et
-- n'agissent sur une réservation que s'ils en connaissent le code.
-- Chaque hôtel agit avec son « secret serveur » (haché, jamais stocké en clair).
-- =====================================================================
create extension if not exists pgcrypto;

create table if not exists vitrines (
  uid text primary key,
  secret_hash text not null,
  nom text not null,
  type text default 'hotel',
  quartier text, adresse text, telephone text,
  lat double precision, lng double precision,
  prix_min integer, dispo integer default 0, nuit boolean default false, nuit_pct integer default 70, nuit_des text default '20:00',
  equipements text[] default '{}', types jsonb default '[]', paiements jsonb default '{}',
  paiement_en_ligne boolean default false, actif boolean default true,
  maj timestamptz default now()
);

create table if not exists reservations (
  code text primary key,
  uid text not null references vitrines(uid) on delete cascade,
  donnees jsonb not null,
  statut text not null default 'confirmee',
  paiement text not null default 'non_paye',
  montant integer not null default 0,
  paye integer not null default 0,
  chambre text, cle text, arrivee_signalee timestamptz,
  transaction text,
  cree timestamptz default now(),
  maj timestamptz default now()
);
create index if not exists reservations_uid_maj on reservations(uid, maj);

create table if not exists commandes_portes (
  id bigserial primary key,
  uid text not null references vitrines(uid) on delete cascade,
  code text not null, cle text not null, porte bigint not null,
  cree timestamptz default now(), faite timestamptz, resultat text
);

alter table vitrines enable row level security;
alter table reservations enable row level security;
alter table commandes_portes enable row level security;
drop policy if exists "vitrines publiques" on vitrines;
create policy "vitrines publiques" on vitrines for select using (actif);
revoke all on vitrines, reservations, commandes_portes from anon, authenticated;
grant select (uid, nom, type, quartier, adresse, telephone, lat, lng, prix_min, dispo, nuit, nuit_pct, nuit_des, equipements, types, paiements, paiement_en_ligne, maj)
  on vitrines to anon, authenticated;

-- ---------- Hôtel : vérification du secret ----------
create or replace function _hotel_ok(p_uid text, p_secret text) returns boolean
language sql security definer set search_path = public, extensions as $$
  select exists (select 1 from vitrines where uid = p_uid and secret_hash = crypt(p_secret, secret_hash));
$$;

-- Publier / mettre à jour la vitrine (le premier envoi enregistre le secret)
create or replace function publier_vitrine(p_uid text, p_secret text, p jsonb) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if length(coalesce(p_secret, '')) < 16 then raise exception 'secret trop court'; end if;
  if exists (select 1 from vitrines where uid = p_uid) and not _hotel_ok(p_uid, p_secret) then raise exception 'secret invalide'; end if;
  insert into vitrines (uid, secret_hash, nom) values (p_uid, crypt(p_secret, gen_salt('bf')), coalesce(p->>'nom', 'Hôtel'))
    on conflict (uid) do nothing;
  update vitrines set nom = coalesce(p->>'nom', nom), type = p->>'type', quartier = p->>'quartier', adresse = p->>'adresse', telephone = p->>'telephone',
    lat = (p->>'lat')::double precision, lng = (p->>'lng')::double precision, prix_min = (p->>'prix_min')::int, dispo = (p->>'dispo')::int,
    nuit = coalesce((p->>'nuit')::boolean, false), nuit_pct = coalesce((p->>'nuit_pct')::int, 70), nuit_des = coalesce(p->>'nuit_des', '20:00'),
    equipements = coalesce(array(select jsonb_array_elements_text(p->'equipements')), '{}'), types = coalesce(p->'types', '[]'), paiements = coalesce(p->'paiements', '{}'),
    paiement_en_ligne = coalesce((p->>'paiement_en_ligne')::boolean, false), actif = coalesce((p->>'actif')::boolean, true), maj = now()
  where uid = p_uid;
end $$;

-- Réservations de l'hôtel modifiées depuis une date
create or replace function reservations_hotel(p_uid text, p_secret text, p_depuis timestamptz) returns setof reservations
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not _hotel_ok(p_uid, p_secret) then raise exception 'secret invalide'; end if;
  return query select * from reservations where uid = p_uid and maj > coalesce(p_depuis, '-infinity') order by maj limit 500;
end $$;

-- L'hôtel met à jour une réservation (paiement confirmé, client installé, clé digitale…)
create or replace function maj_reservation(p_uid text, p_secret text, p_code text, p_statut text, p_paiement text, p_paye int, p_chambre text, p_cle text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not _hotel_ok(p_uid, p_secret) then raise exception 'secret invalide'; end if;
  update reservations set statut = p_statut,
    paiement = case when paiement = 'paye' and p_paiement <> 'paye' and transaction is not null then paiement else p_paiement end,
    paye = greatest(paye, coalesce(p_paye, 0)), chambre = p_chambre, cle = p_cle, maj = now()
  where code = p_code and uid = p_uid;
end $$;

-- Commandes d'ouverture de porte en attente
create or replace function portes_a_ouvrir(p_uid text, p_secret text) returns setof commandes_portes
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not _hotel_ok(p_uid, p_secret) then raise exception 'secret invalide'; end if;
  return query update commandes_portes set faite = now() where uid = p_uid and faite is null and cree > now() - interval '2 minutes' returning *;
end $$;

-- ---------- Client (clé anon) : actions par code de réservation ----------
create or replace function creer_reservation(p_uid text, p_code text, p jsonb) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare v vitrines;
begin
  select * into v from vitrines where uid = p_uid and actif;
  if not found then raise exception 'établissement introuvable'; end if;
  if p_code !~ '^R-[A-Z0-9]{4}-[A-Z0-9]{4}$' then raise exception 'code invalide'; end if;
  if (select count(*) from reservations where uid = p_uid and cree > now() - interval '1 minute') > 20 then raise exception 'trop de demandes, réessayez'; end if;
  insert into reservations (code, uid, donnees, montant, paiement)
    values (p_code, p_uid, p - 'id_photo' || jsonb_build_object('id_photo', left(coalesce(p->>'id_photo', ''), 400000)), coalesce((p->>'total')::int, 0),
            case when p->>'pay_method' in ('', 'accueil', 'en_ligne') or p->>'pay_method' is null then 'non_paye' else 'a_verifier' end);
  return p_code;
end $$;

create or replace function statut_reservation(p_code text) returns jsonb
language sql security definer set search_path = public, extensions as $$
  select jsonb_build_object('code', code, 'statut', statut, 'paiement', paiement, 'paye', paye, 'montant', montant, 'chambre', chambre, 'cle', cle, 'maj', maj)
  from reservations where code = p_code;
$$;

create or replace function signaler_arrivee(p_code text) returns void
language sql security definer set search_path = public, extensions as $$
  update reservations set arrivee_signalee = now(), maj = now() where code = p_code and statut = 'confirmee';
$$;

create or replace function annuler_reservation(p_code text) returns void
language sql security definer set search_path = public, extensions as $$
  update reservations set statut = 'annulee', maj = now() where code = p_code and statut = 'confirmee' and paiement <> 'paye';
$$;

create or replace function demander_ouverture(p_code text, p_cle text, p_porte bigint) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare r reservations;
begin
  select * into r from reservations where code = p_code and cle = p_cle and statut = 'arrivee';
  if not found then raise exception 'clé invalide ou expirée'; end if;
  if (select count(*) from commandes_portes where code = p_code and cree > now() - interval '1 minute') > 6 then raise exception 'trop de tentatives'; end if;
  insert into commandes_portes (uid, code, cle, porte) values (r.uid, p_code, p_cle, p_porte);
end $$;

revoke execute on function _hotel_ok(text, text) from public, anon, authenticated;
grant execute on function publier_vitrine(text, text, jsonb), reservations_hotel(text, text, timestamptz), maj_reservation(text, text, text, text, text, int, text, text),
  portes_a_ouvrir(text, text), creer_reservation(text, text, jsonb), statut_reservation(text), signaler_arrivee(text), annuler_reservation(text),
  demander_ouverture(text, text, bigint) to anon, authenticated;
