export function moveSelected(order: number[], selected: number[], up: boolean): number[] {
  const ids = order.slice()
  const chosen = new Set<number>(selected)
  const step = up ? -1 : 1
  for (let i = up ? 1 : ids.length - 2; i >= 0 && i < ids.length; i -= step) {
    if (chosen.has(ids[i]) && !chosen.has(ids[i + step])) {
      const other = ids[i + step]
      ids[i + step] = ids[i]
      ids[i] = other
    }
  }
  return ids
}

function field(value: string): string {
  return value.replace(/[\r\n]+/g, ' ').trim()
}

export function exportEntry(title: string, artist: string, durationMs: number, uri: string, plain: boolean): string {
  const name = field(title)
  const by = field(artist)
  if (plain) { return name + (by ? ' — ' + by : '') }
  return '#EXTINF:' + Math.max(0, Math.round(durationMs / 1000)) + ',' + by + ' - ' + name + '\n' +
    uri.replace(/[\r\n]+/g, '%0A')
}

export class PlaylistImport {
  name: string = ''
  locations: string[] = []
  labels: string[] = []
}

export class PlaylistResult {
  added: number = 0
  missing: string[] = []
}

export function creditKey(label: string): string {
  return field(label).replace(/\s+/g, ' ').toLowerCase()
}

export function trackCredit(title: string, artist: string): string {
  return creditKey(field(artist) + ' - ' + field(title))
}

export function parsePlaylist(content: string, fallback: string): PlaylistImport {
  const result = new PlaylistImport()
  const lines = content.replace(/^\uFEFF/, '').split(/\r?\n/)
  if (lines[0]?.trim() !== '#EXTM3U') { throw new Error('Invalid playlist') }
  result.name = field(fallback).slice(0, 80) || 'Starlight'
  let label = ''
  for (const line of lines) {
    if (line.startsWith('#PLAYLIST:')) {
      result.name = field(line.slice(10)).slice(0, 80) || result.name
    } else if (line.startsWith('#EXTINF:')) {
      const comma = line.indexOf(',')
      label = comma >= 0 ? line.slice(comma + 1).trim() : ''
    } else if (line && !line.startsWith('#') && line.trim()) {
      result.locations.push(line)
      result.labels.push(label)
      label = ''
    }
  }
  return result
}

export function playlistText(name: string, lines: string[], plain: boolean): string {
  return (plain ? '' : '#EXTM3U\n#PLAYLIST:' + field(name) + '\n') + lines.join('\n') + '\n'
}

export function cropBounds(width: number, height: number, zoom: number, x: number, y: number): number[] {
  const side = Math.max(1, Math.floor(Math.min(width, height) / Math.max(1, zoom)))
  return [Math.round((width - side) * x / 100), Math.round((height - side) * y / 100), side]
}

// The drop index refers to the dragged row, including when it belongs to a selection.
export function dragOrder(order: number[], selected: number[], from: number, to: number): number[] {
  if (from === to || from < 0 || to < 0 || from >= order.length || to >= order.length) { return order.slice() }
  const pick = new Set<number>(selected.includes(order[from]) ? selected : [order[from]])
  const block = order.filter(id => pick.has(id))
  const rest = order.filter(id => !pick.has(id))
  const index = Math.max(0, Math.min(rest.length, to - block.indexOf(order[from])))
  return rest.slice(0, index).concat(block, rest.slice(index))
}
