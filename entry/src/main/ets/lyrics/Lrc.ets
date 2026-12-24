export class LyricLine {
  time: number = 0
  text: string = ''
  translation: string = ''
  romanization: string = ''
  words: LyricLine[] = []
}

export interface ILyricsParser {
  parse(text: string): LyricLine[]
}

// Identify the wire format from the same markers the parser dispatches on.
// Manually selected files may have a misleading extension, so content wins.
export function detectLyricFormat(text: string): string {
  const clean = text.replace(/^\uFEFF/, '')
  if (/<(?:[\w-]+:)?tt\b/i.test(clean) || /<p\b[^>]*\bbegin\s*=/i.test(clean)) {
    return 'ttml'
  }
  if (/\[\d{1,5}:\d{2}(?:[.:]\d{1,3})?\]/.test(clean) ||
    /<\d{1,5}:\d{2}(?:[.:]\d{1,3})?>/.test(clean)) {
    return 'lrc'
  }
  return 'none'
}

function beginTime(attrs: string): number {
  const match = attrs.match(/\bbegin\s*=\s*["']([\d:.]+)(ms|s)?["']/)
  if (!match) { return -1 }
  let seconds = 0
  for (const field of match[1].split(':')) {
    if (!field || !Number.isFinite(Number(field))) { return -1 }
    seconds = seconds * 60 + Number(field)
  }
  return Math.round(seconds * (match[2] === 'ms' ? 1 : 1000))
}

function plain(xml: string): string {
  return xml.replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]*>/g, '')
    .replace(/&#(x[0-9a-fA-F]+|\d+);/g, (_tag: string, code: string): string => {
      const n = code.startsWith('x') ? parseInt(code.slice(1), 16) : Number(code)
      return n > 0 && n <= 0x10ffff && !(n >= 0xd800 && n <= 0xdfff) ? String.fromCodePoint(n) : ''
    }).replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&')
}

function timedText(xml: string): LyricLine[] {
  const lines: LyricLine[] = []
  xml = xml.replace(/<(\/?)[\w-]+:(tt|body|div|p|span|br)\b/g, '<$1$2').replace(/<!--[\s\S]*?-->/g, '')
  const paragraphs = /<p\b([^>]*)>([\s\S]*?)<\/p>/g
  let p = paragraphs.exec(xml)
  while (p && lines.length < 10000) {
    const line = new LyricLine()
    line.time = beginTime(p[1])
    const body = p[2].replace(/<span\b[^>]*\brole=["'](?:x-)?(translation|romanization)["'][^>]*>([\s\S]*?)<\/span>/gi,
      (_tag: string, role: string, text: string): string => {
        if (role.toLowerCase() === 'translation') { line.translation = plain(text).trim() }
        else { line.romanization = plain(text).trim() }
        return ''
      })
    line.text = plain(body).trim()
    const spans = /<span\b([^>]*)>/g
    let part = spans.exec(body)
    let cursor = 0
    while (part) {
      const time = beginTime(part[1])
      if (time >= 0) {
        const prefix = plain(body.slice(cursor, part.index))
        if (line.words.length) { line.words[line.words.length - 1].text += prefix }
        const word = new LyricLine()
        word.time = time
        if (!line.words.length) { word.text = prefix.trimStart() }
        line.words.push(word)
        cursor = spans.lastIndex
      }
      part = spans.exec(body)
    }
    if (line.words.length) {
      if (line.time < 0) { line.time = line.words[0].time }
      line.words[line.words.length - 1].text += plain(body.slice(cursor)).trimEnd()
      line.words = line.words.filter(word => word.text.length > 0)
    }
    if (line.time >= 0 && line.text) { lines.push(line) }
    p = paragraphs.exec(xml)
  }
  return lines.sort((a, b) => a.time - b.time)
}

const LEADING_TIME = /^(?:\s*\[\d{1,5}:\d{2}(?:[.:]\d{1,3})?\])+/
const TIME_TAG = /\[\d{1,5}:\d{2}(?:[.:]\d{1,3})?\]/g
const INLINE_TIME = /\[(\d{1,5}:\d{2}(?:[.:]\d{1,3})?)\]/g

function timeValue(tag: string): number {
  const values = tag.slice(1, -1).split(/[.:]/)
  if (values.length < 2 || !values[0] || !values[1] || Number(values[1]) >= 60) {
    return -1
  }
  const minutes = Number(values[0])
  const seconds = Number(values[1])
  const fraction = values.length > 2 ? Number((values[2] + '000').slice(0, 3)) : 0
  if (![minutes, seconds, fraction].every(value => Number.isFinite(value))) {
    return -1
  }
  return (minutes * 60 + seconds) * 1000 + fraction
}

// QQ Music / Kugou-style word timing packs every character or word into one
// LRC row: [mm:ss.xxx]你[mm:ss.xxx]好. The first tag starts the row and each
// following inline tag starts the next timed word. Keep it as one line with
// words[] so the active line can be rendered as karaoke, instead of treating
// every character timestamp as the start of a duplicate full-sentence line.
function enhancedLine(rest: string, start: number, correction: number): LyricLine | undefined {
  const normalized = rest.replace(/<(\d{1,5}:\d{2}(?:[.:]\d{1,3})?)>/g, '[$1]')
  INLINE_TIME.lastIndex = 0
  const first = INLINE_TIME.exec(normalized)
  if (!first) { return undefined }
  INLINE_TIME.lastIndex = 0
  const words: LyricLine[] = []
  let current = start
  let cursor = 0
  let match = INLINE_TIME.exec(normalized)
  while (match && words.length <= 10000) {
    if (match.index > cursor) {
      const piece = normalized.slice(cursor, match.index)
      if (piece.length > 0) {
        const word = new LyricLine()
        word.time = current - correction
        word.text = piece
        words.push(word)
      }
    }
    const next = timeValue('[' + match[1] + ']')
    if (next >= 0) { current = next }
    cursor = INLINE_TIME.lastIndex
    match = INLINE_TIME.exec(normalized)
  }
  if (cursor < normalized.length) {
    const word = new LyricLine()
    word.time = current - correction
    word.text = normalized.slice(cursor)
    words.push(word)
  }
  while (words.length > 0) {
    words[0].text = words[0].text.trimStart()
    if (words[0].text.length > 0) { break }
    words.shift()
  }
  while (words.length > 0) {
    words[words.length - 1].text = words[words.length - 1].text.trimEnd()
    if (words[words.length - 1].text.length > 0) { break }
    words.pop()
  }
  if (words.length === 0) { return undefined }
  const line = new LyricLine()
  line.time = start - correction
  line.words = words
  line.text = words.map(word => word.text).join('')
  return line.text.length > 0 ? line : undefined
}

export class Lrc implements ILyricsParser {
  parse(text: string): LyricLine[] {
    text = text.replace(/^\uFEFF/, '')
    if (/<(?:[\w-]+:)?tt\b/i.test(text) || /<p\b[^>]*\bbegin\s*=/i.test(text)) { return timedText(text) }
    const result: LyricLine[] = []
    const offset = text.match(/\[offset:\s*([+-]?\d+)\s*\]/i)
    const correction = offset ? Number(offset[1]) : 0
    for (const line of text.split(/\r\n?|\n/)) {
      const trimmed = line.trim()
      const leading = trimmed.match(LEADING_TIME)
      if (!leading) { continue }
      const tags = leading[0].match(TIME_TAG)
      if (!tags || tags.length === 0) { continue }
      const rest = trimmed.slice(leading[0].length)
      if (!rest.trim()) { continue }
      if (rest.search(/[\[<]\d{1,5}:\d{2}(?:[.:]\d{1,3})?[\]>]/) >= 0) {
        // The first leading timestamp starts the row even when it is followed
        // directly by inline word timestamps or a first timed word.
        const start = timeValue(tags[0])
        if (start >= 0) {
          const timed = enhancedLine(rest, start, correction)
          if (timed) { result.push(timed) }
        }
        continue
      }
      const content = rest.trim()
      for (const tag of tags) {
        const time = timeValue(tag)
        if (time < 0) { continue }
        const item = new LyricLine()
        item.time = time - correction
        item.text = content
        result.push(item)
      }
      if (result.length > 10000) { throw new Error('Too many lines') }
    }
    result.sort((a, b) => a.time - b.time)
    const merged: LyricLine[] = []
    for (const item of result) {
      const last = merged[merged.length - 1]
      if (last && last.time === item.time) {
        last.translation += (last.translation ? '\n' : '') + item.text
      } else {
        merged.push(item)
      }
    }
    return merged
  }
}

export function activeLine(lines: LyricLine[], ms: number): number {
  let low = 0
  let high = lines.length
  while (low < high) {
    const mid = Math.floor((low + high) / 2)
    if (lines[mid].time <= ms) {
      low = mid + 1
    } else {
      high = mid
    }
  }
  return low - 1
}

function stamp(ms: number): string {
  const value = Math.max(0, Math.floor(ms))
  const minutes = Math.floor(value / 60000)
  const seconds = Math.floor((value % 60000) / 1000)
  const centis = Math.floor((value % 1000) / 10)
  return '[' + minutes.toString().padStart(2, '0') + ':' + seconds.toString().padStart(2, '0') + '.' +
    centis.toString().padStart(2, '0') + ']'
}

export function lineTimestamp(ms: number): string {
  return stamp(ms).slice(1, -1)
}

// Standard LRC text for the system media panel. A positive user offset moves the
// highlight earlier in the UI, so the exported timestamps subtract that offset.
export function lrcText(lines: LyricLine[], offset: number): string {
  const parts: string[] = []
  let size = 0
  for (const line of lines) {
    const tag = stamp(line.time - offset)
    const rows = line.translation ? [tag + line.text, tag + line.translation] : [tag + line.text]
    for (const row of rows) {
      if (size + row.length + 1 > 32000) {
        return parts.join('\n')
      }
      parts.push(row)
      size += row.length + 1
    }
  }
  return parts.join('\n')
}

export function lyricTextAt(lines: LyricLine[], position: number, offset: number): string {
  const index = activeLine(lines, position + offset)
  return index >= 0 && index < lines.length ? lines[index].text : ''
}
