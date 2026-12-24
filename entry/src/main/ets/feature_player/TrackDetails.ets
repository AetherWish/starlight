import { extraTags } from '../metadata/ExtraTags'
import { createExtractor } from '../metadata/Extractor'
import { fileIo } from '@kit.CoreFileKit'
import { media } from '@kit.MediaKit'
import { deviceInfo } from '@kit.BasicServicesKit'
import { CodecInfo } from '../audio_engine/Engine'
import { filename } from '../music_library/Models'

export class TrackDetails {
  title: string = ''
  artist: string = ''
  album: string = ''
  albumArtist: string = ''
  fileName: string = ''
  format: string = ''
  encoder: string = ''
  decoder: string = ''
  sampleRate: number = 0
  bitrate: number = 0
  channels: number = 0
  sampleDepth: number = 0
  durationMs: number = 0
  fileSize: number = 0
  trackGain: string = ''
  albumGain: string = ''
  decoded: boolean = false
}

function mimeOf(path: string): string {
  const lower = path.toLowerCase()
  if (lower.endsWith('.mp3')) {
    return 'MP3 · audio/mpeg'
  }
  if (lower.endsWith('.flac')) {
    return 'FLAC · audio/flac'
  }
  if (lower.endsWith('.m4a')) {
    return 'M4A · audio/mp4'
  }
  if (lower.endsWith('.wav')) {
    return 'WAV · audio/wav'
  }
  if (lower.endsWith('.opus')) { return 'Opus · audio/ogg' }
  if (lower.endsWith('.amr')) { return 'AMR · audio/amr' }
  if (lower.endsWith('.m4b')) { return 'M4B · audio/mp4' }
  if (lower.endsWith('.ogg')) {
    return 'OGG · audio/ogg'
  }
  if (lower.endsWith('.aac')) {
    return 'AAC · audio/aac'
  }
  return ''
}

function encoderFrom(meta: media.AVMetadata, path: string): string {
  if (deviceInfo.apiAvailable('26.0.0')) {
    if (meta.encoder) {
      return meta.encoder
    }
  }
  // API 22–25: fall back to container-provided encoding fields when present.
  const custom = meta.customInfo
  if (!custom) {
    return ''
  }
  const keys = Object.keys(custom)
  for (const key of keys) {
    const lower = key.toLowerCase()
    if (lower === 'encoder' || lower === 'encoded_by' || lower === 'encodedby' ||
      lower === '©too' || lower === 'tenc' || lower === 'tsse' || lower === 'encoding_tool') {
      if (custom[key]) {
        return custom[key]
      }
    }
  }
  return ''
}

// Reads only the user-authorised file currently selected for playback. Nothing is logged.
export async function inspectTrack(uri: string, fallbackTitle: string, fallbackArtist: string,
  durationMs: number, codec?: CodecInfo): Promise<TrackDetails> {
  const info = new TrackDetails()
  info.title = fallbackTitle || filename(uri)
  info.artist = fallbackArtist
  info.fileName = filename(uri)
  info.durationMs = durationMs
  if (codec) {
    info.decoder = codec.codec
    info.bitrate = codec.bitrate
    info.sampleRate = codec.sampleRate
    info.channels = codec.channels
    info.sampleDepth = codec.sampleDepth
  }
  let file: fileIo.File | undefined = undefined
  let extractor: media.AVMetadataExtractor | undefined = undefined
  try {
    file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
    const stat = await fileIo.stat(uri)
    info.fileSize = stat.size
    extractor = await createExtractor()
    extractor.fdSrc = { fd: file.fd, offset: 0, length: stat.size }
    const meta = await extractor.fetchMetadata()
    info.title = meta.title || info.title
    info.artist = meta.artist || info.artist
    info.album = meta.album || ''
    info.albumArtist = meta.albumArtist || ''
    info.format = meta.mimeType || mimeOf(uri)
    info.encoder = encoderFrom(meta, uri)
    const values = await extraTags(uri, meta.customInfo)
    info.trackGain = values[0]
    info.albumGain = values[1]
    const parsedDuration = Number(meta.duration || 0)
    if (parsedDuration > 0) {
      info.durationMs = parsedDuration
    }
    if (!info.sampleRate) {
      info.sampleRate = Number(meta.sampleRate || 0)
    }
    if (!info.bitrate && info.durationMs > 0) {
      info.bitrate = Math.round(stat.size * 8000 / info.durationMs)
    }
    info.decoded = true
  } catch {
    if (!info.format) {
      info.format = mimeOf(uri)
    }
  } finally {
    if (extractor) {
      try {
        await extractor.release()
      } catch {
        // The extractor is released on a best-effort basis.
      }
    }
    if (file) {
      try {
        await fileIo.close(file)
      } catch {
        // Closing an already released descriptor is harmless.
      }
    }
  }
  return info
}

export function bitrateText(bps: number): string {
  if (bps <= 0) {
    return '—'
  }
  return (bps / 1000).toFixed(0) + ' kbps'
}

export function sizeText(bytes: number): string {
  if (bytes <= 0) {
    return '—'
  }
  if (bytes >= 1048576) {
    return (bytes / 1048576).toFixed(1) + ' MB'
  }
  return Math.max(1, Math.round(bytes / 1024)) + ' KB'
}

export function rateText(hz: number): string {
  if (hz <= 0) {
    return '—'
  }
  return (hz / 1000).toString() + ' kHz'
}

export function channelText(channels: number): string {
  if (channels === 1) {
    return 'Mono'
  }
  if (channels === 2) {
    return 'Stereo'
  }
  return channels > 2 ? channels + ' ch' : '—'
}

export function depthText(bits: number): string {
  return bits > 0 ? bits + ' bit' : '—'
}
