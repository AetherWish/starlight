import * as multimedia from '../common/Multimedia'
import { fileIo } from '@kit.CoreFileKit'

const GAIN_TIMEOUT_MS = 1200

export interface IAudioEngine {
  open(uri: string): Promise<void>
  prepare(): Promise<void>
  seek(ms: number): void
  confirmedSeek?(ms: number): Promise<number>
  play(): Promise<void>
  pause(): Promise<void>
  close(): Promise<void>
  setSpeed?(speed: number): void
  volume?(value: number): void
  setGain?(gainDb: number): Promise<void>
  codec?(): Promise<CodecInfo>
}

export class CodecInfo {
  codec: string = ''
  bitrate: number = 0
  sampleRate: number = 0
  channels: number = 0
  sampleDepth: number = 0
}

export class Engine implements IAudioEngine {
  outputChanged: (devices: multimedia.audio.AudioDeviceDescriptors) => void = () => {}
  private player?: multimedia.media.AVPlayer
  private file?: fileIo.File

  private state: (value: multimedia.media.AVPlayerState, duration: number) => void
  private tick: (ms: number) => void
  private interrupt: () => void

  constructor(state: (value: multimedia.media.AVPlayerState, duration: number) => void,
    tick: (ms: number) => void, interrupt: () => void) {
    this.state = state
    this.tick = tick
    this.interrupt = interrupt
  }

  async open(uri: string): Promise<void> {
    try {
      if (!canIUse('SystemCapability.Multimedia.Media.Core') ||
        !canIUse('SystemCapability.Multimedia.Media.AVPlayer')) {
        throw new Error('Audio playback unavailable')
      }
      const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
      this.file = file
      const p = await multimedia.media.createAVPlayer()
      this.player = p
      p.on('stateChange', (value: multimedia.media.AVPlayerState) => {
        if (this.player === p) {
          this.state(value, value === 'prepared' ? p.duration : 0)
        }
      })
      p.on('error', () => {
        if (this.player === p) {
          this.state('error', 0)
        }
      })
      p.on('seekDone', (actual: number) => {
        if (this.player === p) { this.finishSeek?.(actual) }
      })
      p.on('timeUpdate', (ms: number) => {
        if (this.player === p) {
          this.tick(ms)
        }
      })
      if (canIUse('SystemCapability.Multimedia.Audio.Core') &&
        canIUse('SystemCapability.Multimedia.Audio.Renderer')) {
        p.on('audioInterrupt', (event: multimedia.audio.InterruptEvent) => {
          if (this.player === p && (event.hintType === multimedia.audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
            event.hintType === multimedia.audio.InterruptHint.INTERRUPT_HINT_STOP)) {
            this.interrupt()
          }
        })
      }
      if (canIUse('SystemCapability.Multimedia.Audio.Core') &&
        canIUse('SystemCapability.Multimedia.Audio.Device')) {
        p.on('audioOutputDeviceChangeWithInfo', (event: multimedia.audio.AudioStreamDeviceChangeInfo) => {
          if (this.player !== p) { return }
          this.outputChanged(event.devices)
          if (event.changeReason === multimedia.audio.AudioStreamDeviceChangeReason.REASON_OLD_DEVICE_UNAVAILABLE) {
            this.interrupt()
          }
        })
      }
      p.fdSrc = { fd: file.fd }
    } catch {
      await this.close()
      throw new Error('Audio source initialization failed')
    }
  }

  async prepare(): Promise<void> {
    try {
      if (this.player?.state === 'initialized') {
        await this.player.prepare()
      }
    } catch {
      throw new Error('Audio prepare failed')
    }
  }

  private finishSeek?: (actual: number) => void

  confirmedSeek(ms: number): Promise<number> {
    return new Promise<number>((resolve, reject) => {
      const p = this.player
      if (!p || this.finishSeek || (p.state !== 'playing' && p.state !== 'paused' && p.state !== 'prepared')) {
        reject(new Error('Cannot seek'))
        return
      }
      const timer = setTimeout(() => {
        this.finishSeek = undefined
        reject(new Error('Seek timeout'))
      }, 2500)
      this.finishSeek = (actual: number) => {
        clearTimeout(timer)
        this.finishSeek = undefined
        if (actual >= 0 && this.player === p) { resolve(actual) } else { reject(new Error('Seek failed')) }
      }
      try {
        p.seek(ms)
      } catch {
        this.finishSeek(-1)
      }
    })
  }

  seek(ms: number): void {
    this.confirmedSeek(ms).catch(() => {})
  }

  volume(value: number): void {
    try {
      this.player?.setVolume(value)
    } catch {
      // Some routes have fixed volume.
    }
  }

  async play(): Promise<void> {
    try {
      const p = this.player
      if (p && (p.state === 'prepared' || p.state === 'paused' || p.state === 'completed')) {
        await p.play()
      }
    } catch {
      throw new Error('Audio play failed')
    }
  }

  async pause(): Promise<void> {
    try {
      if (this.player?.state === 'playing') {
        await this.player.pause()
      }
    } catch {
      throw new Error('Audio pause failed')
    }
  }

  setSpeed(speed: number): void {
    const p = this.player
    if (!p || (p.state !== 'prepared' && p.state !== 'playing' && p.state !== 'paused' && p.state !== 'completed')) {
      return
    }
    if (!canIUse('SystemCapability.Multimedia.Media.Core') ||
      !canIUse('SystemCapability.Multimedia.Media.VideoPlayer')) {
      throw new Error('Playback speed unavailable')
    }
    let mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_1_00_X
    if (speed === 0.5) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_0_50_X
    } else if (speed === 0.75) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_0_75_X
    } else if (speed === 1.25) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_1_25_X
    } else if (speed === 1.5) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_1_50_X
    } else if (speed === 1.75) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_1_75_X
    } else if (speed === 2) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_2_00_X
    } else if (speed === 3) {
      mode = multimedia.media.PlaybackSpeed.SPEED_FORWARD_3_00_X
    }
    p.setSpeed(mode)
  }

  // System loudness gain, in dB. AVPlayer accepts [-90, 24] for media playback.
  async setGain(gainDb: number): Promise<void> {
    const p = this.player
    if (!p || (p.state !== 'prepared' && p.state !== 'playing' &&
      p.state !== 'paused' && p.state !== 'completed')) {
      throw new Error('Audio gain unavailable')
    }
    // Some emulators and devices leave setLoudnessGain pending. Never stall playback for gain.
    let timer = -1
    const timeout = new Promise<void>((_resolve, reject) => {
      timer = setTimeout(() => reject(new Error('Audio gain timeout')), GAIN_TIMEOUT_MS)
    })
    try {
      await Promise.race([p.setLoudnessGain(gainDb), timeout])
    } finally {
      clearTimeout(timer)
    }
  }

  async codec(): Promise<CodecInfo> {
    const info = new CodecInfo()
    const p = this.player
    if (!p || (p.state !== 'prepared' && p.state !== 'playing' && p.state !== 'paused' && p.state !== 'completed')) {
      return info
    }
    if (canIUse('SystemCapability.Multimedia.Media.Core')) {
      try {
        const tracks = await p.getTrackDescription()
        for (const track of tracks) {
          const kind = track[multimedia.media.MediaDescriptionKey.MD_KEY_TRACK_TYPE]
          const mime = track[multimedia.media.MediaDescriptionKey.MD_KEY_CODEC_MIME]
          if (kind === multimedia.media.MediaType.MEDIA_TYPE_AUD && typeof mime === 'string') {
            info.codec = mime
            info.bitrate = Number(track[multimedia.media.MediaDescriptionKey.MD_KEY_BITRATE] || 0)
            info.sampleRate = Number(track[multimedia.media.MediaDescriptionKey.MD_KEY_AUD_SAMPLE_RATE] || 0)
            info.channels = Number(track[multimedia.media.MediaDescriptionKey.MD_KEY_AUD_CHANNEL_COUNT] || 0)
            info.sampleDepth = Number(track[multimedia.media.MediaDescriptionKey.MD_KEY_AUD_SAMPLE_DEPTH] || 0)
            break
          }
        }
      } catch {
        // Some containers do not expose track descriptions. File metadata remains available.
      }
    }
    return info
  }

  async close(): Promise<void> {
    const p = this.player
    const file = this.file
    this.finishSeek?.(-1)
    this.player = undefined
    this.file = undefined
    try {
      if (p) {
        await p.release()
      }
    } catch {
      throw new Error('Player release failed')
    } finally {
      if (file) {
        try {
          await fileIo.close(file)
        } catch {
          throw new Error('Audio file close failed')
        }
      }
    }
  }
}
