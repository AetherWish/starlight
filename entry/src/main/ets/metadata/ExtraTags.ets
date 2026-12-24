import { fileIo } from '@kit.CoreFileKit'
import { util, taskpool } from '@kit.ArkTS'
import { flacFields, tagValues } from './Tags'

@Concurrent
function readFlac(uri: string): string[] {
  try {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
    try {
      const buffer = new ArrayBuffer(Math.min(fileIo.statSync(file.fd).size, 524288))
      const length = fileIo.readSync(file.fd, buffer)
      const tags: Record<string, string> = {}
      for (const field of flacFields(new Uint8Array(buffer, 0, length))) {
        const text = util.TextDecoder.create('utf-8').decodeToString(field)
        const split = text.indexOf('=')
        if (split > 0 && split < 64) { tags[text.slice(0, split)] = text.slice(split + 1) }
      }
      return tagValues(tags)
    } finally { fileIo.closeSync(file) }
  } catch { return ['', '', '', '', ''] }
}

export async function extraTags(uri: string, custom?: Record<string, string>): Promise<string[]> {
  const result = custom ? tagValues(custom) : ['', '', '', '', '']
  if (uri.toLowerCase().endsWith('.flac')) {
    try {
      const native = await taskpool.execute(readFlac, uri) as string[]
      // Vorbis comments are authoritative for a FLAC. Some system extractors
      // expose only a truncated or empty custom tag; let the complete native
      // payload win for ReplayGain, embedded lyrics and album order numbers.
      for (let i = 0; i < 5; i++) { result[i] = native[i] || result[i] }
    } catch { return result }
  }
  return result
}
