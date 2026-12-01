import { useEffect, useState, type FormEvent } from 'react';
import { getDeliverySettings, saveDeliverySettings } from '../lib/data';
import { feeForKm, validateSettings, type DeliverySettings } from '../lib/delivery';
import { formatMoney, moneyInput, parseMoney } from '../lib/money';

type Form = { baseFee: string; includedKm: string; perKmFee: string; maxKm: string };

const toForm = (s: DeliverySettings): Form => ({
  baseFee: moneyInput(s.baseFee),
  includedKm: String(s.includedKm),
  perKmFee: moneyInput(s.perKmFee),
  maxKm: String(s.maxKm),
});

/** The form as settings, or null while a field isn't a number yet. */
function parse(form: Form): DeliverySettings | null {
  const baseFee = parseMoney(form.baseFee);
  const perKmFee = parseMoney(form.perKmFee);
  const includedKm = Number(form.includedKm);
  const maxKm = Number(form.maxKm);
  if (baseFee === null || perKmFee === null || form.includedKm.trim() === '' || form.maxKm.trim() === '') return null;
  if (!Number.isFinite(includedKm) || !Number.isFinite(maxKm)) return null;
  return { baseFee, perKmFee, includedKm, maxKm };
}

export default function DeliverySettingsPage() {
  const [form, setForm] = useState<Form | null>(null);
  const [saved, setSaved] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    getDeliverySettings()
      .then(({ settings, saved }) => {
        setForm(toForm(settings));
        setSaved(saved);
      })
      .catch((e) => setError(e.message));
  }, []);

  if (!form) return <p className="muted">{error ?? 'Loading…'}</p>;

  const set = (key: keyof Form, value: string) => {
    setForm({ ...form, [key]: value });
    setMessage(null);
  };
  const settings = parse(form);
  const problem = settings ? validateSettings(settings) : 'Fill in every field with a number.';

  const save = async (event: FormEvent) => {
    event.preventDefault();
    if (!settings || problem) return setError(problem);
    setBusy(true);
    setError(null);
    try {
      await saveDeliverySettings(settings);
      setSaved(true);
      setMessage('Saved. New checkouts use these rates right away; orders already placed keep their fee.');
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  };

  const examples = settings && !problem
    ? [1, settings.includedKm, settings.includedKm + 2, settings.maxKm].filter((km, i, all) => km > 0 && all.indexOf(km) === i)
    : [];

  return (
    <>
      <h1>Delivery fees</h1>
      <p className="muted">
        The fee is worked out from the straight-line distance between the store and the customer's pin. One set of
        rates applies to every store.
      </p>
      {!saved && (
        <p className="notice">These are the standard rates the app uses until you save your own.</p>
      )}
      <form className="card" onSubmit={save}>
        <div className="form">
          <label className="field">Base fee<input type="text" inputMode="decimal" value={form.baseFee} onChange={(e) => set('baseFee', e.target.value)} /></label>
          <label className="field">Covers the first (km)<input type="number" min={0} step={0.5} value={form.includedKm} onChange={(e) => set('includedKm', e.target.value)} /></label>
          <label className="field">Then per km<input type="text" inputMode="decimal" value={form.perKmFee} onChange={(e) => set('perKmFee', e.target.value)} /></label>
          <label className="field">Delivers up to (km)<input type="number" min={1} step={0.5} value={form.maxKm} onChange={(e) => set('maxKm', e.target.value)} /></label>
        </div>
        {examples.length > 0 && settings && (
          <table style={{ marginTop: 16 }}>
            <thead><tr><th>Distance</th><th className="num">Customer pays</th></tr></thead>
            <tbody>
              {examples.map((km) => (
                <tr key={km}><td>{km} km</td><td className="num">{formatMoney(feeForKm(km, settings))}</td></tr>
              ))}
              <tr><td>Over {settings.maxKm} km</td><td className="num muted">Not delivered</td></tr>
            </tbody>
          </table>
        )}
        {(error || (problem && settings)) && <p className="error">{error ?? problem}</p>}
        {message && <p className="notice">{message}</p>}
        <div className="row end" style={{ marginTop: 16 }}>
          <button disabled={busy || !!problem}>{busy ? 'Saving…' : 'Save rates'}</button>
        </div>
      </form>
      <p className="muted">
        Fees are rounded up to a whole currency unit (72.40 becomes 73). Straight-line distance is usually 20–40% shorter
        than the road route, so set the per-km price with that in mind.
      </p>
    </>
  );
}
