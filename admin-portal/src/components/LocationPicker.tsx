import { useEffect, useRef } from 'react';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import type { Coordinate } from '../lib/delivery';

/** Where the map opens when a store has no pin yet: Cebu IT Park. */
const DEFAULT_CENTER: L.LatLngExpression = [10.3308, 123.9068];

// Leaflet's default marker images are resolved relative to its CSS, which bundlers break.
// A plain CSS dot avoids shipping image files.
const pinIcon = L.divIcon({ className: 'store-pin', iconSize: [22, 22], iconAnchor: [11, 11] });

/**
 * OpenStreetMap map for pinning a store. Click (or drag the pin) to set the spot.
 * Tiles come from tile.openstreetmap.org, which is free for light use with attribution.
 */
export default function LocationPicker({ value, onChange }: { value?: Coordinate; onChange: (c: Coordinate) => void }) {
  const element = useRef<HTMLDivElement>(null);
  const map = useRef<L.Map | null>(null);
  const marker = useRef<L.Marker | null>(null);
  const onChangeRef = useRef(onChange);
  onChangeRef.current = onChange;

  useEffect(() => {
    if (!element.current || map.current) return;
    const start: L.LatLngExpression = value ? [value.latitude, value.longitude] : DEFAULT_CENTER;
    const m = L.map(element.current).setView(start, value ? 16 : 14);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19,
      attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
    }).addTo(m);

    const place = (latlng: L.LatLng) => {
      const coordinate = { latitude: round(latlng.lat), longitude: round(latlng.lng) };
      if (marker.current) {
        marker.current.setLatLng(latlng);
      } else {
        marker.current = L.marker(latlng, { icon: pinIcon, draggable: true }).addTo(m);
        marker.current.on('dragend', () => place(marker.current!.getLatLng()));
      }
      onChangeRef.current(coordinate);
    };
    if (value) {
      marker.current = L.marker(start, { icon: pinIcon, draggable: true }).addTo(m);
      marker.current.on('dragend', () => place(marker.current!.getLatLng()));
    }
    m.on('click', (event: L.LeafletMouseEvent) => place(event.latlng));
    map.current = m;
    return () => {
      m.remove();
      map.current = null;
      marker.current = null;
    };
    // The map is created once; later pin moves come from the map itself.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return <div ref={element} className="location-map" role="application" aria-label="Map: click to set the store's location" />;
}

/** 6 decimals ≈ 10 cm — plenty, and keeps stored numbers tidy. */
const round = (n: number) => Math.round(n * 1e6) / 1e6;
