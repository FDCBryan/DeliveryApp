import { DAY_NAMES, DEFAULT_HOURS, MAX_RANGES, type HoursForm } from '../lib/hours';

type Props = {
  /** null: no hours, so the store takes orders whenever it's switched open. */
  value: HoursForm | null;
  onChange: (value: HoursForm | null) => void;
};

/** Weekly opening hours: per day, closed or one or two time ranges (Manila time). */
export default function HoursEditor({ value, onChange }: Props) {
  const setDay = (index: number, day: HoursForm[number]) => {
    if (!value) return;
    onChange(value.map((d, i) => (i === index ? day : d)));
  };

  return (
    <div className="field full">
      Opening hours
      <label className="check">
        <input type="checkbox" checked={value !== null} onChange={(e) => onChange(e.target.checked ? DEFAULT_HOURS : null)} />
        Only take orders during set hours
      </label>
      {value === null ? (
        <span className="muted">Without hours, the store takes orders whenever it's switched open.</span>
      ) : (
        <>
          <table className="hours">
            <tbody>
              {value.map((day, index) => (
                <tr key={DAY_NAMES[index]}>
                  <td style={{ width: 110 }}><b>{DAY_NAMES[index]}</b></td>
                  <td style={{ width: 100 }}>
                    <label className="check">
                      <input type="checkbox" checked={day.closed} onChange={(e) => setDay(index, { ...day, closed: e.target.checked })} />
                      Closed
                    </label>
                  </td>
                  <td>
                    {!day.closed && (
                      <div className="row">
                        {day.ranges.map((range, r) => (
                          <span key={r} className="row" style={{ gap: 6 }}>
                            <input
                              type="time"
                              value={range.open}
                              aria-label={`${DAY_NAMES[index]} opens`}
                              onChange={(e) => setDay(index, { ...day, ranges: day.ranges.map((x, j) => (j === r ? { ...x, open: e.target.value } : x)) })}
                            />
                            –
                            <input
                              type="time"
                              value={range.close}
                              aria-label={`${DAY_NAMES[index]} closes`}
                              onChange={(e) => setDay(index, { ...day, ranges: day.ranges.map((x, j) => (j === r ? { ...x, close: e.target.value } : x)) })}
                            />
                            {day.ranges.length > 1 && (
                              <button type="button" className="secondary small" onClick={() => setDay(index, { ...day, ranges: day.ranges.filter((_, j) => j !== r) })}>
                                Remove
                              </button>
                            )}
                          </span>
                        ))}
                        {day.ranges.length < MAX_RANGES && (
                          <button type="button" className="secondary small" onClick={() => setDay(index, { ...day, ranges: [...day.ranges, { open: '17:00', close: '21:00' }] })}>
                            Add a break
                          </button>
                        )}
                      </div>
                    )}
                  </td>
                  <td>
                    {index > 0 && (
                      <button type="button" className="secondary small" onClick={() => setDay(index, structuredClone(value[index - 1]))}>
                        Same as {DAY_NAMES[index - 1].slice(0, 3)}
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <span className="muted">Manila time. Closing at 00:00 means midnight. The open switch above still closes the store at any time.</span>
        </>
      )}
    </div>
  );
}
