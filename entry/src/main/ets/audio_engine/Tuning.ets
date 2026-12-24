// Loudness gain and equalizer presets. Pure helpers so host tests cover policy
// without constructing an audio renderer.
export const EQ_BANDS_HZ: number[] = [60, 230, 910, 3600, 14000]
export const EQ_PRESET_BANDS: number[][] = [
  [0, 0, 0, 0, 0],
  [6, 4, 0, -1, -2],
  [-2, 0, 4, 3, 1],
  [-2, -1, 0, 3, 6]
]
export const EQ_PRESET_COUNT: number = 4
export const EQ_CUSTOM: number = 4
export const EQ_BAND_MIN: number = -6
export const EQ_BAND_MAX: number = 6
export const GAIN_MIN_DB: number = -12
export const GAIN_MAX_DB: number = 12
export const SYSTEM_GAIN_MIN_DB: number = -90
export const SYSTEM_GAIN_MAX_DB: number = 24

export class TuningState {
  preset: number = 0
  bands: number[] = [0, 0, 0, 0, 0]
  gainDb: number = 0
}

export function clampBand(value: number): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return 0
  }
  return Math.max(EQ_BAND_MIN, Math.min(EQ_BAND_MAX, Math.round(value)))
}

export function clampGain(value: number): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return 0
  }
  const rounded = Math.round(value * 2) / 2
  return Math.max(GAIN_MIN_DB, Math.min(GAIN_MAX_DB, rounded))
}

export function presetBands(preset: number): number[] {
  if (preset >= 0 && preset < EQ_PRESET_COUNT) {
    return EQ_PRESET_BANDS[preset].slice()
  }
  return [0, 0, 0, 0, 0]
}

export function sanitizeBands(bands: number[]): number[] {
  const next: number[] = []
  for (let index = 0; index < EQ_BANDS_HZ.length; index++) {
    next.push(clampBand(index < bands.length ? bands[index] : 0))
  }
  return next
}

// The system exposes loudness gain rather than per-band filters to AVPlayer.
// Presets keep their band intent locally and contribute their average energy
// as a small, bounded loudness trim.
export function eqTrimDb(bands: number[]): number {
  const safe = sanitizeBands(bands)
  let sum = 0
  for (let index = 0; index < safe.length; index++) {
    sum += safe[index]
  }
  return Math.max(EQ_BAND_MIN, Math.min(EQ_BAND_MAX, sum / safe.length))
}

export function effectiveGainDb(gainDb: number, bands: number[]): number {
  const value = clampGain(gainDb) + eqTrimDb(bands)
  return Math.max(SYSTEM_GAIN_MIN_DB, Math.min(SYSTEM_GAIN_MAX_DB, Math.round(value * 100) / 100))
}

export function bandLabel(hz: number): string {
  return hz >= 1000 ? (hz / 1000).toString() + ' kHz' : hz.toString() + ' Hz'
}

export function signedDb(value: number): string {
  const rounded = Math.round(value * 10) / 10
  return (rounded > 0 ? '+' : '') + rounded.toString() + ' dB'
}

export function defaultTuning(): TuningState {
  return new TuningState()
}

export function serializeTuning(state: TuningState): string {
  const bands = sanitizeBands(state.bands)
  const preset = Number.isFinite(state.preset) ? Math.max(0, Math.min(EQ_CUSTOM, Math.round(state.preset))) : 0
  return preset.toString() + ';' + bands.join(',') + ';' + clampGain(state.gainDb).toString()
}

export function parseTuning(raw: string): TuningState {
  const result = defaultTuning()
  if (!raw) {
    return result
  }
  const parts = raw.split(';')
  if (parts.length !== 3) {
    return result
  }
  const preset = Number(parts[0])
  if (!Number.isFinite(preset)) {
    return result
  }
  const bandParts = parts[1].split(',')
  if (bandParts.length !== EQ_BANDS_HZ.length) {
    return result
  }
  const bands: number[] = []
  for (let index = 0; index < bandParts.length; index++) {
    const value = Number(bandParts[index])
    if (!Number.isFinite(value)) {
      return result
    }
    bands.push(clampBand(value))
  }
  const gain = Number(parts[2])
  if (!Number.isFinite(gain)) {
    return result
  }
  result.preset = Math.max(0, Math.min(EQ_CUSTOM, Math.round(preset)))
  result.bands = bands
  result.gainDb = clampGain(gain)
  return result
}
