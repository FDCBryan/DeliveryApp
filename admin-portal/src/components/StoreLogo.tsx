import { useEffect, useState } from 'react';
import { getLogo } from '../lib/data';
import { logoDataURL } from '../lib/image';
import { monogram, type Store } from '../lib/types';

/** The store's saved logo, or its initials (same fallback as the iOS app). */
export default function StoreLogo({ store, large, preview }: { store: Pick<Store, 'id' | 'name' | 'logoVersion'>; large?: boolean; preview?: string | null }) {
  const [url, setURL] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    setURL(null);
    if (store.logoVersion) {
      getLogo(store.id)
        .then((logo) => {
          if (!cancelled && logo) setURL(logoDataURL(logo.bytes, logo.contentType));
        })
        .catch(() => undefined);
    }
    return () => {
      cancelled = true;
    };
  }, [store.id, store.logoVersion]);

  const shown = preview === undefined ? url : preview;
  return (
    <span className={`logo${large ? ' large' : ''}`} aria-label={`${store.name} logo`}>
      {shown ? <img src={shown} alt="" /> : monogram(store.name || '?')}
    </span>
  );
}
