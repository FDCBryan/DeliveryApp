import { MAX_GROUPS, MAX_OPTIONS, newOptionID, type GroupForm } from '../lib/options';

/** Option groups on a menu item: e.g. Size (required, choose 1) or Add-ons (optional, up to 3). */
export default function OptionGroupsEditor({ groups, onChange }: { groups: GroupForm[]; onChange: (groups: GroupForm[]) => void }) {
  const update = (index: number, change: Partial<GroupForm>) =>
    onChange(groups.map((group, i) => (i === index ? { ...group, ...change } : group)));

  const addGroup = () =>
    onChange([...groups, { id: newOptionID(), name: '', required: false, maxChoices: '1', options: [{ id: newOptionID(), name: '', price: '' }] }]);

  return (
    <div className="option-groups full">
      <div className="row" style={{ justifyContent: 'space-between' }}>
        <b>Options</b>
        <button type="button" className="secondary small" onClick={addGroup} disabled={groups.length >= MAX_GROUPS}>Add option group</button>
      </div>
      {groups.length === 0 && <p className="muted">No options. Add a group for choices like size, spice level or add-ons.</p>}
      {groups.map((group, index) => (
        <fieldset key={group.id} className="option-group">
          <div className="row">
            <input
              type="text"
              aria-label="Group name"
              placeholder="Group name, e.g. Size"
              value={group.name}
              onChange={(e) => update(index, { name: e.target.value })}
            />
            <label className="check">
              <input type="checkbox" checked={group.required} onChange={(e) => update(index, { required: e.target.checked })} />
              Required
            </label>
            <label className="check">
              Choose up to
              <input
                type="number"
                min={1}
                max={group.options.length || 1}
                className="narrow"
                aria-label="Most a customer can choose"
                value={group.maxChoices}
                onChange={(e) => update(index, { maxChoices: e.target.value })}
              />
            </label>
            <button type="button" className="danger small" onClick={() => onChange(groups.filter((_, i) => i !== index))}>Remove group</button>
          </div>
          {group.options.map((option, optionIndex) => (
            <div key={option.id} className="row option-row">
              <input
                type="text"
                aria-label="Option name"
                placeholder="Option, e.g. Large"
                value={option.name}
                onChange={(e) =>
                  update(index, { options: group.options.map((o, i) => (i === optionIndex ? { ...o, name: e.target.value } : o)) })
                }
              />
              <input
                type="text"
                inputMode="decimal"
                className="narrow"
                aria-label="Extra price"
                placeholder="+0.00"
                value={option.price}
                onChange={(e) =>
                  update(index, { options: group.options.map((o, i) => (i === optionIndex ? { ...o, price: e.target.value } : o)) })
                }
              />
              <button
                type="button"
                className="secondary small"
                aria-label="Remove option"
                disabled={group.options.length === 1}
                onClick={() => update(index, { options: group.options.filter((_, i) => i !== optionIndex) })}
              >
                ✕
              </button>
            </div>
          ))}
          <button
            type="button"
            className="secondary small"
            disabled={group.options.length >= MAX_OPTIONS}
            onClick={() => update(index, { options: [...group.options, { id: newOptionID(), name: '', price: '' }] })}
          >
            Add option
          </button>
        </fieldset>
      ))}
    </div>
  );
}
