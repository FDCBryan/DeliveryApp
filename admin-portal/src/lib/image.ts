// Logos are stored as bytes in Firestore (storeLogos/{id}), the free-plan alternative to
// Cloud Storage. They're cropped to a square, resized and compressed in the browser first,
// so they stay well under the 200 KB limit that firestore.rules enforces.

export const LOGO_SIZE = 256;
export const MAX_LOGO_BYTES = 200 * 1024;
const ACCEPTED_TYPES = ['image/jpeg', 'image/png'];

export class LogoError extends Error {}

/** The centered square to crop from a w×h image ("cover"). */
export function centerSquare(width: number, height: number): { sx: number; sy: number; side: number } {
  const side = Math.min(width, height);
  return { sx: Math.round((width - side) / 2), sy: Math.round((height - side) / 2), side };
}

export async function prepareLogo(file: File): Promise<{ bytes: Uint8Array; contentType: 'image/jpeg' }> {
  if (!ACCEPTED_TYPES.includes(file.type)) {
    throw new LogoError('The logo must be a JPEG or PNG image.');
  }
  const bitmap = await createImageBitmap(file).catch(() => {
    throw new LogoError("That file couldn't be read as an image.");
  });
  const canvas = document.createElement('canvas');
  canvas.width = LOGO_SIZE;
  canvas.height = LOGO_SIZE;
  const context = canvas.getContext('2d');
  if (!context) throw new LogoError("This browser can't resize images.");
  const { sx, sy, side } = centerSquare(bitmap.width, bitmap.height);
  // White background so transparent PNGs don't turn black as JPEG.
  context.fillStyle = '#ffffff';
  context.fillRect(0, 0, LOGO_SIZE, LOGO_SIZE);
  context.drawImage(bitmap, sx, sy, side, side, 0, 0, LOGO_SIZE, LOGO_SIZE);
  bitmap.close();

  for (const quality of [0.9, 0.8, 0.7, 0.6, 0.5]) {
    const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/jpeg', quality));
    if (blob && blob.size <= MAX_LOGO_BYTES) {
      return { bytes: new Uint8Array(await blob.arrayBuffer()), contentType: 'image/jpeg' };
    }
  }
  throw new LogoError('This logo is too detailed to fit in 200 KB. Try a simpler image.');
}

export function logoDataURL(bytes: Uint8Array, contentType: string): string {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return `data:${contentType};base64,${btoa(binary)}`;
}
