// OmniStay — paiement en ligne CinetPay (Wave, Orange Money, MTN, Moov, carte) — fonction Supabase Edge.
// Déploiement : supabase functions deploy cinetpay --no-verify-jwt
// Secrets      : supabase secrets set CINETPAY_APIKEY=... CINETPAY_SITE_ID=...
// La clé CinetPay reste sur le serveur : l'application ne la voit jamais.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const API = 'https://api-checkout.cinetpay.com/v2/payment';
const APIKEY = Deno.env.get('CINETPAY_APIKEY') ?? '';
const SITE_ID = Deno.env.get('CINETPAY_SITE_ID') ?? '';
const SELF = `${Deno.env.get('SUPABASE_URL')}/functions/v1/cinetpay`;
const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

// Vérifie la transaction chez CinetPay et marque la réservation payée si elle est acceptée
async function verify(transaction: string) {
  const r = await fetch(`${API}/check`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ apikey: APIKEY, site_id: SITE_ID, transaction_id: transaction }) });
  const j = await r.json();
  const code = transaction.split('_')[0];
  if (j?.data?.status === 'ACCEPTED') {
    const amount = Number(j.data.amount) || 0;
    await db.from('reservations').update({ paiement: 'paye', paye: amount, transaction, maj: new Date().toISOString() }).eq('code', code);
    return { code, paye: true, montant: amount, moyen: j.data.payment_method };
  }
  return { code, paye: false, statut: j?.data?.status ?? j?.message ?? 'inconnu' };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    // Notification envoyée par CinetPay (formulaire) : on revérifie toujours chez CinetPay
    const ct = req.headers.get('content-type') ?? '';
    if (!ct.includes('application/json')) {
      const f = await req.formData();
      const tid = String(f.get('cpm_trans_id') ?? '');
      if (tid) await verify(tid);
      return new Response('ok', { headers: cors });
    }
    const body = await req.json();
    if (body.action === 'init') {
      const { data: r, error } = await db.from('reservations').select('code, uid, montant, paye, paiement, donnees, statut').eq('code', body.code).single();
      if (error || !r) return json({ erreur: 'Réservation introuvable' }, 404);
      if (r.paiement === 'paye') return json({ deja_paye: true });
      if (r.statut !== 'confirmee') return json({ erreur: 'Réservation non payable' }, 400);
      const { data: v } = await db.from('vitrines').select('nom, paiement_en_ligne').eq('uid', r.uid).single();
      if (!v?.paiement_en_ligne) return json({ erreur: 'Paiement en ligne non activé pour cet établissement' }, 400);
      const amount = Math.ceil((r.montant - (r.paye || 0)) / 5) * 5; // CinetPay : multiple de 5
      const transaction = `${r.code}_${Date.now()}`;
      const d = r.donnees ?? {};
      const p = await fetch(API, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({
        apikey: APIKEY, site_id: SITE_ID, transaction_id: transaction, amount, currency: 'XOF', channels: 'ALL', lang: 'fr',
        description: `Reservation ${r.code} ${String(v.nom).replace(/[^\w\s-]/g, '')}`.slice(0, 120),
        notify_url: SELF, return_url: body.retour || SELF,
        customer_name: String(d.guest_name ?? 'Client').slice(0, 60), customer_surname: '-', customer_phone_number: String(d.guest_phone ?? '').replace(/\D/g, ''),
      }) });
      const pj = await p.json();
      if (!pj?.data?.payment_url) return json({ erreur: pj?.description || pj?.message || 'CinetPay a refusé la demande' }, 502);
      await db.from('reservations').update({ transaction, maj: new Date().toISOString() }).eq('code', r.code);
      return json({ url: pj.data.payment_url, transaction, montant: amount });
    }
    if (body.action === 'verifier') {
      const { data: r } = await db.from('reservations').select('transaction, paiement').eq('code', body.code).single();
      if (!r?.transaction) return json({ paye: r?.paiement === 'paye' });
      return json(await verify(r.transaction));
    }
    return json({ erreur: 'Action inconnue' }, 400);
  } catch (e) {
    return json({ erreur: String((e as Error).message || e) }, 500);
  }
});
