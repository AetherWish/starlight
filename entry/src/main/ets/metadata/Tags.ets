// Keep tag values read-only. A missing or malformed gain must never change the player's volume.
export function gainLabel(value: string): string {
  const found = value.trim().match(/^([+-]?(?:\d+(?:\.\d+)?|\.\d+))\s*(?:dB)?$/i)
  if (!found) { return '' }
  const db = Number(found[1])
  return Number.isFinite(db) && Math.abs(db) <= 100 ? (db > 0 ? '+' : '') + db.toFixed(2) + ' dB' : ''
}

// Album order numbers are stored as positive positions. "3/12" means track 3 of 12;
// zero, negative, malformed or oversized values are ignored.
export function parseOrder(value: string): number {
  const found = value.trim().match(/^(\d+)/)
  if (!found) { return 0 }
  const number = Number(found[1])
  return Number.isFinite(number) && number > 0 && number <= 999999 ? Math.floor(number) : 0
}

const TRACK_ORDER_KEYS: string[] = ['tracknumber', 'trackno', 'track', 'trck', 'trk', 'wmtracknumber']
const DISC_ORDER_KEYS: string[] = ['discnumber', 'discno', 'disc', 'diskn', 'disk', 'tpos']

// Returns [track gain, album gain, embedded lyric, disc number, track number].
export function tagValues(tags: Record<string, string>): string[] {
  const values = ['', '', '', '', '']
  let lyricRank = 0
  for (const key of Object.keys(tags)) {
    const name = key.toLowerCase().replace(/^(txxx:|----:com.apple.itunes:)/, '').replace(/[ _-]/g, '')
    const text = tags[key]
    if (!text) { continue }
    const orderKey = name.replace(/[^a-z0-9]/g, '')
    if (DISC_ORDER_KEYS.indexOf(orderKey) >= 0 && !values[3]) {
      const disc = parseOrder(text)
      if (disc > 0) { values[3] = disc.toString() }
    }
    if (TRACK_ORDER_KEYS.indexOf(orderKey) >= 0 && !values[4]) {
      const track = parseOrder(text)
      if (track > 0) { values[4] = track.toString() }
    }
    if (name === 'replaygaintrackgain') {
      const gain = gainLabel(text)
      if (gain) { values[0] = gain }
    }
    if (name === 'replaygainalbumgain') {
      const gain = gainLabel(text)
      if (gain) { values[1] = gain }
    }
    if (/^(lyrics|©lyr|uslt|unsyncedlyrics|syncedlyrics|sylt)$/.test(name) && text.length <= 131072) {
      // Prefer timed lyric payloads even when an unsynchronised companion appears later.
      const rank = (name === 'syncedlyrics' || name === 'sylt') ? 2 : 1
      if (rank > lyricRank) {
        values[2] = text
        lyricRank = rank
      }
    }
  }
  return values
}

function asciiLabel(bytes: Uint8Array, at: number, length: number): string {
  let text = ''
  for (let i = 0; i < length && at + i < bytes.length; i++) {
    text += String.fromCharCode(bytes[at + i])
  }
  return text
}

function synchsafe(bytes: Uint8Array, at: number): number {
  return ((bytes[at] & 127) << 21) | ((bytes[at + 1] & 127) << 14) | ((bytes[at + 2] & 127) << 7) |
    (bytes[at + 3] & 127)
}

function bigEndian32(bytes: Uint8Array, at: number): number {
  return ((bytes[at] << 24) >>> 0) + (bytes[at + 1] << 16) + (bytes[at + 2] << 8) + bytes[at + 3]
}

function bigEndian24(bytes: Uint8Array, at: number): number {
  return (bytes[at] << 16) + (bytes[at + 1] << 8) + bytes[at + 2]
}

// ID3 text frames start with a one-byte encoding marker. Order numbers are ASCII
// digits even in UTF-16 payloads, so collecting digits and "/" ignores zero bytes.
function orderText(bytes: Uint8Array, start: number, length: number): number {
  let text = ''
  for (let i = 0; i < length && start + i < bytes.length; i++) {
    const code = bytes[start + i]
    if ((code >= 48 && code <= 57) || code === 47) {
      text += String.fromCharCode(code)
    }
  }
  return parseOrder(text)
}

// Reads TRCK/TPOS (TRK/TPA in ID3v2.2) from an ID3v2 tag at the start of the bytes.
// Returns [track, disc], both 0 when absent or malformed.
export function id3Order(bytes: Uint8Array): number[] {
  const result: number[] = [0, 0]
  if (bytes.length < 10 || bytes[0] !== 73 || bytes[1] !== 68 || bytes[2] !== 51) { return result }
  const version = bytes[3]
  if (version < 2 || version > 4) { return result }
  const flags = bytes[5]
  const end = Math.min(bytes.length, 10 + synchsafe(bytes, 6))
  let at = 10
  if ((flags & 64) !== 0 && version >= 3) {
    if (at + 4 > end) { return result }
    at += version === 4 ? synchsafe(bytes, at) : 4 + bigEndian32(bytes, at)
  }
  let guard = 0
  while (at < end && guard < 1024) {
    guard++
    let id = ''
    let size = 0
    let header = 0
    if (version === 2) {
      if (at + 6 > end) { break }
      id = asciiLabel(bytes, at, 3)
      size = bigEndian24(bytes, at + 3)
      header = 6
    } else {
      if (at + 10 > end) { break }
      id = asciiLabel(bytes, at, 4)
      size = version === 4 ? synchsafe(bytes, at + 4) : bigEndian32(bytes, at + 4)
      header = 10
    }
    if (size <= 0 || at + header + size > end || !/^[A-Z0-9]+$/.test(id)) { break }
    if (id === 'TRCK' || id === 'TRK') {
      result[0] = orderText(bytes, at + header, size)
    } else if (id === 'TPOS' || id === 'TPA') {
      result[1] = orderText(bytes, at + header, size)
    }
    at += header + size
  }
  return result
}

// Native FLAC metadata headers are big-endian. Vorbis comment lengths are little-endian.
export function flacFields(bytes: Uint8Array): Uint8Array[] {
  const result: Uint8Array[] = []
  if (bytes[0] !== 102 || bytes[1] !== 76 || bytes[2] !== 97 || bytes[3] !== 67) { return result }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  let at = 4
  while (at + 4 <= bytes.length) {
    const type = bytes[at]
    const length = bytes[at + 1] * 65536 + bytes[at + 2] * 256 + bytes[at + 3]
    at += 4
    const end = at + length
    if (end > bytes.length) { break }
    if ((type & 127) === 4 && length >= 8) {
      at += 4 + view.getUint32(at, true)
      if (at + 4 > end) { break }
      const count = Math.min(1024, view.getUint32(at, true))
      at += 4
      for (let i = 0; i < count && at + 4 <= end; i++) {
        const n = view.getUint32(at, true)
        at += 4
        if (at + n > end) { break }
        if (n <= 131100) { result.push(bytes.subarray(at, at + n)) }
        at += n
      }
      break
    }
    if (type & 128) { break }
    at = end
  }
  return result
}
