import { useEffect, useState } from 'react';
import { deleteMenuItem, listMenu, newMenuItemID, saveMenuItem, saveMenuOrder } from '../lib/data';
import { formatMoney, moneyInput, parseMoney } from '../lib/money';
import { formToGroups, groupRule, groupsToForm, type GroupForm } from '../lib/options';
import type { MenuItem } from '../lib/types';
import OptionGroupsEditor from './OptionGroupsEditor';

/** The store's menu, grouped by category like the app's menu page. */
export default function MenuEditor({ storeID }: { storeID: string }) {
  const [items, setItems] = useState<MenuItem[] | null>(null);
  const [editing, setEditing] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = () => listMenu(storeID).then(setItems).catch((e) => setError(e.message));
  useEffect(() => {
    load();
  }, [storeID]); // eslint-disable-line react-hooks/exhaustive-deps

  const add = () => {
    const last = items?.[items.length - 1];
    const item: MenuItem = {
      id: newMenuItemID(storeID),
      storeID,
      name: '',
      price: 0,
      isAvailable: true,
      category: last?.category ?? 'Menu',
      details: '',
      isPopular: false,
      sortOrder: items?.length ?? 0,
    };
    setItems([...(items ?? []), item]);
    setEditing(item.id);
  };

  const move = async (index: number, delta: -1 | 1) => {
    if (!items) return;
    const target = index + delta;
    if (target < 0 || target >= items.length) return;
    const reordered = [...items];
    [reordered[index], reordered[target]] = [reordered[target], reordered[index]];
    setItems(reordered.map((item, i) => ({ ...item, sortOrder: i })));
    try {
      await saveMenuOrder(reordered.filter((item) => item.name));
    } catch (e) {
      setError((e as Error).message);
      load();
    }
  };

  const categories = items ? [...new Set(items.map((item) => item.category))] : [];

  return (
    <div className="card">
      <div className="row" style={{ justifyContent: 'space-between' }}>
        <h2 style={{ margin: 0 }}>Menu {items ? `(${items.length})` : ''}</h2>
        <button onClick={add}>Add item</button>
      </div>
      <p className="muted">Items appear in the app in this order, grouped by category. "Popular" items also show in the store's Popular section.</p>
      {error && <p className="error">{error}</p>}
      {!items ? (
        <p className="muted">Loading…</p>
      ) : items.length === 0 ? (
        <p className="muted">No items yet.</p>
      ) : (
        categories.map((category) => (
          <div key={category}>
            <div className="category">{category}</div>
            {items.map((item, index) =>
              item.category !== category ? null : editing === item.id ? (
                <ItemForm
                  key={item.id}
                  item={item}
                  categories={categories}
                  onCancel={() => {
                    setEditing(null);
                    if (!item.name) setItems(items.filter((i) => i.id !== item.id));
                  }}
                  onSaved={(saved) => {
                    setItems(items.map((i) => (i.id === saved.id ? saved : i)));
                    setEditing(null);
                  }}
                  onDeleted={() => {
                    setItems(items.filter((i) => i.id !== item.id));
                    setEditing(null);
                  }}
                />
              ) : (
                <div key={item.id} className={`menu-item${item.isAvailable ? '' : ' unavailable'}`}>
                  <div className="row" style={{ justifyContent: 'space-between' }}>
                    <div>
                      <b>{item.name}</b> {item.isPopular && <span className="badge placed">Popular</span>}{' '}
                      {!item.isAvailable && <span className="badge cancelled">Sold out</span>}
                      <div className="muted">{item.details}</div>
                      {(item.optionGroups ?? []).map((group) => (
                        <div key={group.id} className="muted small">
                          <b>{group.name}</b> ({groupRule(group)}): {group.options.map((o) => (o.price ? `${o.name} +${formatMoney(o.price)}` : o.name)).join(', ')}
                        </div>
                      ))}
                    </div>
                    <div className="row">
                      <b>{formatMoney(item.price)}</b>
                      <button className="secondary small" onClick={() => move(index, -1)} disabled={index === 0} aria-label="Move up">↑</button>
                      <button className="secondary small" onClick={() => move(index, 1)} disabled={index === items.length - 1} aria-label="Move down">↓</button>
                      <button className="secondary small" onClick={() => setEditing(item.id)}>Edit</button>
                    </div>
                  </div>
                </div>
              ),
            )}
          </div>
        ))
      )}
    </div>
  );
}

function ItemForm({
  item,
  categories,
  onCancel,
  onSaved,
  onDeleted,
}: {
  item: MenuItem;
  categories: string[];
  onCancel: () => void;
  onSaved: (item: MenuItem) => void;
  onDeleted: () => void;
}) {
  const isNew = !item.name;
  const [name, setName] = useState(item.name);
  const [category, setCategory] = useState(item.category);
  const [details, setDetails] = useState(item.details);
  const [price, setPrice] = useState(moneyInput(item.price));
  const [isAvailable, setAvailable] = useState(item.isAvailable);
  const [isPopular, setPopular] = useState(item.isPopular);
  const [groups, setGroups] = useState<GroupForm[]>(() => groupsToForm(item.optionGroups, moneyInput));
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const save = async () => {
    const cents = parseMoney(price);
    if (!name.trim()) return setError('Enter the item name.');
    if (!category.trim()) return setError('Enter a category, e.g. Burgers or Drinks.');
    if (cents === null) return setError('Price must be an amount like 8.99.');
    const options = formToGroups(groups);
    if ('error' in options) return setError(options.error);
    const saved: MenuItem = {
      ...item, name: name.trim(), category: category.trim(), details: details.trim(), price: cents, isAvailable, isPopular,
      optionGroups: options.groups,
    };
    setBusy(true);
    try {
      await saveMenuItem(saved);
      onSaved(saved);
    } catch (e) {
      setError((e as Error).message);
      setBusy(false);
    }
  };

  const remove = async () => {
    if (isNew) return onCancel();
    if (!window.confirm(`Delete ${item.name}?`)) return;
    setBusy(true);
    try {
      await deleteMenuItem(item);
      onDeleted();
    } catch (e) {
      setError((e as Error).message);
      setBusy(false);
    }
  };

  return (
    <div className="menu-item">
      <div className="form">
        <label className="field">Name<input type="text" autoFocus value={name} onChange={(e) => setName(e.target.value)} /></label>
        <label className="field">
          Category
          <input type="text" list={`categories-${item.storeID}`} value={category} onChange={(e) => setCategory(e.target.value)} />
          <datalist id={`categories-${item.storeID}`}>{categories.map((c) => <option key={c} value={c} />)}</datalist>
        </label>
        <label className="field">Price<input type="text" inputMode="decimal" value={price} onChange={(e) => setPrice(e.target.value)} /></label>
        <label className="field full">Description<textarea value={details} onChange={(e) => setDetails(e.target.value)} /></label>
        <label className="check"><input type="checkbox" checked={isAvailable} onChange={(e) => setAvailable(e.target.checked)} />Available</label>
        <label className="check"><input type="checkbox" checked={isPopular} onChange={(e) => setPopular(e.target.checked)} />Popular</label>
        <OptionGroupsEditor groups={groups} onChange={setGroups} />
      </div>
      {error && <p className="error">{error}</p>}
      <div className="row end" style={{ marginTop: 12 }}>
        <button type="button" className="danger small" disabled={busy} onClick={remove}>{isNew ? 'Discard' : 'Delete'}</button>
        <button type="button" className="secondary small" disabled={busy} onClick={onCancel}>Cancel</button>
        <button type="button" className="small" disabled={busy} onClick={save}>{busy ? 'Saving…' : 'Save item'}</button>
      </div>
    </div>
  );
}
