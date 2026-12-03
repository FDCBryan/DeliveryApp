import { useEffect, useState, type FormEvent } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import HoursEditor from '../components/HoursEditor';
import LocationPicker from '../components/LocationPicker';
import MenuEditor from '../components/MenuEditor';
import OwnersEditor from '../components/OwnersEditor';
import StoreLogo from '../components/StoreLogo';
import { useAuth } from '../lib/auth';
import { deleteLogo, deleteStore, getStore, saveLogo, saveStore } from '../lib/data';
import { formToHours, hoursToForm, type HoursForm } from '../lib/hours';
import { LogoError, logoDataURL, prepareLogo } from '../lib/image';
import { empty, validateStoreForm, type Form } from '../lib/storeForm';
import { newStoreID, type Store } from '../lib/types';

export default function StoreEditPage() {
  const { storeID } = useParams();
  const navigate = useNavigate();
  const isNew = !storeID;
  // Store owners edit their store's details, hours, logo and menu; admins also feature,
  // delete and link owners.
  const { role } = useAuth();
  const isAdmin = role === 'admin';
  const [store, setStore] = useState<Store | null>(null);
  const [form, setForm] = useState<Form>(empty);
  const [hours, setHours] = useState<HoursForm | null>(null);
  const [newLogo, setNewLogo] = useState<{ bytes: Uint8Array; contentType: string } | null>(null);
  const [removeLogo, setRemoveLogo] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [loaded, setLoaded] = useState(isNew);

  useEffect(() => {
    if (!storeID) return;
    getStore(storeID)
      .then((found) => {
        if (!found) {
          setError('Store not found.');
        } else {
          setStore(found);
          setForm({
            name: found.name,
            tagline: found.tagline ?? '',
            cuisine: found.cuisine ?? '',
            address: found.address?.line ?? '',
            location:
              found.address?.latitude != null && found.address?.longitude != null
                ? { latitude: found.address.latitude, longitude: found.address.longitude }
                : undefined,
            deliveryMinutes: String(found.deliveryMinutes),
            isOpen: found.isOpen,
            isFeatured: found.isFeatured ?? false,
          });
          setHours(found.hours ? hoursToForm(found.hours) : null);
        }
        setLoaded(true);
      })
      .catch((e) => setError(e.message));
  }, [storeID]);

  const set = <K extends keyof Form>(key: K, value: Form[K]) => setForm((current) => ({ ...current, [key]: value }));

  const pickLogo = async (file: File | undefined) => {
    if (!file) return;
    setError(null);
    try {
      setNewLogo(await prepareLogo(file));
      setRemoveLogo(false);
    } catch (e) {
      setError(e instanceof LogoError ? e.message : "That image couldn't be used.");
    }
  };

  const save = async (event: FormEvent) => {
    event.preventDefault();
    const problem = validateStoreForm(form);
    if (problem) return setError(problem);
    const checkedHours = hours ? formToHours(hours) : null;
    if (checkedHours && 'error' in checkedHours) return setError(checkedHours.error);
    setBusy(true);
    setError(null);
    setMessage(null);
    try {
      const id = store?.id ?? newStoreID(form.name);
      let logoVersion = removeLogo ? undefined : store?.logoVersion;
      // Logo first, so the app never sees a logoVersion without a logo behind it.
      if (newLogo) logoVersion = await saveLogo(id, newLogo.bytes, newLogo.contentType);
      const saved: Store = {
        id,
        name: form.name.trim(),
        tagline: form.tagline.trim(),
        cuisine: form.cuisine.trim(),
        address: {
          ...(store?.address ?? {}),
          line: form.address.trim(),
          ...(form.location ?? {}),
        },
        deliveryMinutes: Number(form.deliveryMinutes),
        isOpen: form.isOpen,
        isFeatured: form.isFeatured,
        logoVersion,
        imageURL: store?.imageURL,
        logoURL: store?.logoURL,
        // Kept as they are: saving writes the whole document, and only admins may change owners.
        ownerIDs: store?.ownerIDs,
        hours: checkedHours ? checkedHours.hours : undefined,
      };
      await saveStore(saved);
      if (removeLogo && store?.logoVersion) await deleteLogo(id);
      setStore(saved);
      setNewLogo(null);
      setRemoveLogo(false);
      setMessage('Saved. The app shows the change the next time the store list loads.');
      if (isNew) navigate(`/stores/${id}`, { replace: true });
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  };

  const remove = async () => {
    if (!store) return;
    if (!window.confirm(`Delete ${store.name}, its menu and logo? This can't be undone.`)) return;
    setBusy(true);
    try {
      await deleteStore(store.id);
      navigate('/stores');
    } catch (e) {
      setError((e as Error).message);
      setBusy(false);
    }
  };

  if (!loaded) return <p className="muted">{error ?? 'Loading…'}</p>;

  const preview = newLogo ? logoDataURL(newLogo.bytes, newLogo.contentType) : removeLogo ? null : undefined;

  return (
    <>
      {isAdmin ? <p><Link to="/stores">← Stores</Link></p> : null}
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 20 }}>
        <h1 style={{ margin: 0 }}>{isNew ? 'Add store' : form.name || 'Store'}</h1>
        {store && <Link className="button" to={`/stores/${store.id}/orders`}>Orders</Link>}
      </div>
      <form className="card" onSubmit={save}>
        <div className="row" style={{ marginBottom: 18, gap: 18 }}>
          <StoreLogo store={{ id: store?.id ?? 'new', name: form.name, logoVersion: store?.logoVersion }} large preview={preview} />
          <div>
            <label className="button secondary" style={{ background: 'var(--line)', color: 'var(--ink)' }}>
              {store?.logoVersion || newLogo ? 'Change logo' : 'Upload logo'}
              <input type="file" accept="image/jpeg,image/png" hidden onChange={(e) => pickLogo(e.target.files?.[0])} />
            </label>
            {(store?.logoVersion || newLogo) && !removeLogo && (
              <button type="button" className="danger small" style={{ marginLeft: 8 }} onClick={() => { setNewLogo(null); setRemoveLogo(true); }}>
                Remove logo
              </button>
            )}
            <p className="muted" style={{ margin: '8px 0 0' }}>
              JPEG or PNG. Cropped to a square and shrunk to 256×256 automatically. Without a logo the app shows the initials.
            </p>
          </div>
        </div>
        <div className="form">
          <label className="field">Store name<input type="text" value={form.name} onChange={(e) => set('name', e.target.value)} /></label>
          <label className="field">Cuisine<input type="text" placeholder="Burgers" value={form.cuisine} onChange={(e) => set('cuisine', e.target.value)} /></label>
          <label className="field full">Tagline<input type="text" placeholder="Smash burgers, fries and shakes" value={form.tagline} onChange={(e) => set('tagline', e.target.value)} /></label>
          <label className="field full">Address<input type="text" value={form.address} onChange={(e) => set('address', e.target.value)} /></label>
          <label className="field">Delivery time (minutes)<input type="number" min={5} max={180} value={form.deliveryMinutes} onChange={(e) => set('deliveryMinutes', e.target.value)} /></label>
          <div className="field full">
            Location
            <LocationPicker value={form.location} onChange={(c) => set('location', c)} />
            <span className="muted">
              {form.location
                ? `Pinned at ${form.location.latitude.toFixed(5)}, ${form.location.longitude.toFixed(5)} — drag the pin or click elsewhere to move it.`
                : 'Click the store’s spot on the map. Delivery fees are worked out from here.'}
            </span>
          </div>
          <label className="check"><input type="checkbox" checked={form.isOpen} onChange={(e) => set('isOpen', e.target.checked)} />Open (visible in the app)</label>
          {isAdmin && (
            <label className="check"><input type="checkbox" checked={form.isFeatured} onChange={(e) => set('isFeatured', e.target.checked)} />Featured ("Popular near you")</label>
          )}
          <HoursEditor value={hours} onChange={setHours} />
        </div>
        {error && <p className="error">{error}</p>}
        {message && <p className="notice">{message}</p>}
        <div className="row end" style={{ marginTop: 16 }}>
          {!isNew && isAdmin && <button type="button" className="danger" disabled={busy} onClick={remove}>Delete store</button>}
          <button disabled={busy}>{busy ? 'Saving…' : isNew ? 'Create store' : 'Save changes'}</button>
        </div>
      </form>
      {store && isAdmin && (
        <OwnersEditor storeID={store.id} ownerIDs={store.ownerIDs ?? []} onChange={(ownerIDs) => setStore({ ...store, ownerIDs })} />
      )}
      {store ? <MenuEditor storeID={store.id} /> : <p className="muted">Create the store first, then add its menu.</p>}
    </>
  );
}
