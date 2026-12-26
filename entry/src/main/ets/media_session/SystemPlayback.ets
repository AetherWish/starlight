import * as multimedia from '../common/Multimedia'
import { sessionMode, supportsModeList } from '../playback_service/Policy'
import { deviceInfo } from '@kit.BasicServicesKit'
import { common, wantAgent } from '@kit.AbilityKit'
import { avSession } from '@kit.AVSessionKit'
import { backgroundTaskManager } from '@kit.BackgroundTasksKit'
import { image } from '@kit.ImageKit'
import { CoverInfo, loadCover } from './CoverLoader'

const COVER_SIDE = 512

// One AVSession lives for the whole playback service. Track changes only replace
// metadata, so notification and control-center controls never disappear while the
// next engine is preparing.
export class SystemPlayback {
  cycleMode: () => void = () => {}
  heartChanged: (id: string) => void = () => {}
  outputChanged: () => void = () => {}
  private casting: boolean = false
  private remoteName: string = ''
  private localName: string = ''
  private routeName: string = ''

  outputName(): string {
    return this.casting ? this.remoteName : this.routeName || this.localName
  }

  updateRoute(devices: multimedia.audio.AudioDeviceDescriptors): void {
    this.routeName = devices.map(device => (device.displayName || '').trim()).filter(name => !!name).join(' · ')
  }

  private readRoute(): void {
    this.routeName = ''
    if (canIUse('SystemCapability.Multimedia.Audio.Core') &&
      canIUse('SystemCapability.Multimedia.Audio.Device')) {
      try {
        const routing = multimedia.audio.getAudioManager().getRoutingManager()
        this.updateRoute(routing.getPreferredOutputDeviceForRendererInfoSync({
          usage: multimedia.audio.StreamUsage.STREAM_USAGE_MUSIC, rendererFlags: 0
        }))
      } catch {
        // The session may still supply a display name on devices without routing information.
      }
    }
  }

  private readOutput(info: avSession.OutputDeviceInfo): void {
    const remote = info.devices.filter(device => device.castCategory === avSession.AVCastCategory.CATEGORY_REMOTE)
    this.casting = remote.length > 0
    this.remoteName = remote.map(device => (device.deviceName || '').trim()).filter(name => !!name).join(' · ')
    const local = info.devices.find(device => device.castCategory === avSession.AVCastCategory.CATEGORY_LOCAL)
    this.localName = (local?.deviceName || '').trim()
  }

  private watchOutput(session: avSession.AVSession): void {
    try {
      session.on('outputDeviceChange', (state, info) => {
        if (this.session !== session || state === avSession.ConnectionState.STATE_CONNECTING) { return }
        if (state === avSession.ConnectionState.STATE_DISCONNECTED) {
          this.casting = false
          this.remoteName = ''
          this.readRoute()
        } else {
          this.readOutput(info)
        }
        this.outputChanged()
      })
    } catch {
      // Output reporting is optional and must not interrupt transport controls.
    }
    try { this.readOutput(session.getOutputDeviceSync()) } catch {}
  }

  private asset: string = '0'
  private session?: avSession.AVSession
  private running: boolean = false
  private context: common.UIAbilityContext
  private uri: string = ''
  private title: string = ''
  private artist: string = ''
  private sourceArtist: string = ''
  private tagArtist: string = ''
  private album: string = ''
  private duration: number = 0
  private lyric: string = ''
  private line: string = ''
  private artwork?: image.PixelMap
  private ticket: number = 0
  private meta: Promise<void> = Promise.resolve()

  constructor(context: common.UIAbilityContext) {
    this.context = context
  }

  async connect(play: () => void, pause: () => void, next?: () => void,
    previous?: () => void, seek?: (ms: number) => void): Promise<void> {
    if (this.session) {
      return
    }
    this.readRoute()
    let s: avSession.AVSession | undefined
    try {
      s = await avSession.createAVSession(this.context, 'Starlight', 'audio')
      s.on('play', play)
      s.on('pause', pause)
      s.on('stop', pause)
      if (next) {
        s.on('playNext', next)
      }
      if (previous) {
        s.on('playPrevious', previous)
      }
      if (seek) {
        s.on('seek', seek)
      }
      s.on('setLoopMode', () => {
        if (this.session === s) { this.cycleMode() }
      })
      s.on('toggleFavorite', id => {
        if (this.session === s && id === this.asset) { this.heartChanged(id) }
      })
      await s.activate()
      if (deviceInfo.apiAvailable('26.0.0') &&
        supportsModeList(deviceInfo.sdkApiVersion, canIUse('SystemCapability.Multimedia.AVSession.Core'))) {
        await s.setSupportedLoopModes([avSession.LoopMode.LOOP_MODE_SEQUENCE, avSession.LoopMode.LOOP_MODE_LIST,
          avSession.LoopMode.LOOP_MODE_SINGLE, avSession.LoopMode.LOOP_MODE_SHUFFLE]).catch(() => {})
      }
      this.session = s
      await this.push()
      this.watchOutput(s)
    } catch (err) {
      this.session = undefined
      if (s) {
        await s.destroy().catch(() => {})
      }
      throw err as Error
    }
  }

  private push(): Promise<void> {
    const run = this.meta.then(async () => {
      const s = this.session
      if (!s) {
        return
      }
      const data: avSession.AVMetadata = {
        assetId: this.asset,
        title: this.title,
        duration: this.duration
      }
      if (this.artist) {
        data.artist = this.artist
      }
      if (this.album) {
        data.album = this.album
      }
      if (this.lyric) {
        data.lyric = this.lyric
      }
      if (this.line) {
        data.singleLyricText = this.line
      }
      if (this.artwork) {
        data.mediaImage = this.artwork
      }
      await s.setAVMetadata(data)
    })
    this.meta = run.then(() => {}, () => {})
    return run
  }

  async update(uri: string, title: string, artist: string, duration: number, state: string,
    position: number, speed: number = 1, mode: number = 0, liked: boolean = false, track: number = 0): Promise<void> {
    const assetChanged = this.asset !== track.toString()
    this.asset = track.toString()
    if (uri !== this.uri) {
      const ticket = ++this.ticket
      const old = this.artwork
      this.artwork = undefined
      this.uri = uri
      this.title = title
      this.sourceArtist = artist
      this.tagArtist = ''
      this.artist = artist
      this.album = ''
      this.duration = duration
      this.lyric = ''
      this.line = ''
      try {
        await this.push()
      } finally {
        if (old) {
          old.release().catch(() => {})
        }
        if (uri) {
          this.loadArtwork(uri, ticket)
        }
      }
    } else {
      let changed = assetChanged
      if (title !== this.title) {
        this.title = title
        changed = true
      }
      if (artist !== this.artist) {
        this.sourceArtist = artist
        const effective = artist || this.tagArtist
        if (effective !== this.artist) {
          this.artist = effective
          changed = true
        }
      } else {
        this.sourceArtist = artist
      }
      if (duration !== this.duration) {
        this.duration = duration
        changed = true
      }
      if (changed) {
        await this.push()
      }
    }
    const s = this.session
    if (!s) {
      return
    }
    const active = state === 'playing' || state === 'loading' || state === 'completed'
    if (!active) {
      await this.stopTask()
    }
    let avState = avSession.PlaybackState.PLAYBACK_STATE_PLAY
    if (state === 'paused' || state === 'idle' || state === 'error') {
      avState = avSession.PlaybackState.PLAYBACK_STATE_PAUSE
    } else if (state === 'completed') {
      avState = avSession.PlaybackState.PLAYBACK_STATE_COMPLETED
    }
    try {
      await s.setAVPlaybackState({
        loopMode: sessionMode(mode), isFavorite: liked, state: avState, speed: speed, position: { elapsedTime: position, updateTime: Date.now() }
      })
    } catch {
      throw new Error('System playback state update failed')
    }
    if (state === 'playing' && !this.running) {
      await this.startTask()
    }
  }

  private loadArtwork(uri: string, ticket: number, attempt: number = 0): void {
    loadCover(uri, COVER_SIDE).then((info: CoverInfo) => {
      if (ticket !== this.ticket) {
        info.cover?.release().catch(() => {})
        return
      }
      const previous = this.artwork
      if (info.cover) {
        this.artwork = info.cover
      }
      this.tagArtist = info.artist
      const effective = this.sourceArtist || this.tagArtist
      if (effective !== this.artist) {
        this.artist = effective
      }
      if (info.album) {
        this.album = info.album
      }
      if (previous && previous !== this.artwork) {
        previous.release().catch(() => {})
      }
      // A freshly restored track can race its first extraction with the engine opening
      // the same file. Retry a missing cover shortly after so a resumed session receives
      // its artwork without requiring a track change.
      if (!info.cover && attempt < 2) {
        setTimeout(() => {
          if (ticket === this.ticket && this.uri === uri) {
            this.loadArtwork(uri, ticket, attempt + 1)
          }
        }, 450 * (attempt + 1))
      }
      this.pushWithRetry(ticket, attempt).catch(() => {})
    }).catch(() => {
      if (ticket === this.ticket && attempt < 2) {
        setTimeout(() => {
          if (ticket === this.ticket && this.uri === uri) {
            this.loadArtwork(uri, ticket, attempt + 1)
          }
        }, 450 * (attempt + 1))
      }
    })
  }

  private pushWithRetry(ticket: number, attempt: number): Promise<void> {
    return this.push().catch(() => {
      if (ticket === this.ticket && attempt < 2) {
        return new Promise<void>(resolve => {
          setTimeout(() => {
            if (ticket === this.ticket) {
              this.pushWithRetry(ticket, attempt + 1).then(resolve, resolve)
            } else {
              resolve()
            }
          }, 300 * (attempt + 1))
        })
      }
      return Promise.resolve()
    })
  }

  async setLyric(text: string): Promise<void> {
    if (text === this.lyric) {
      return
    }
    this.lyric = text
    await this.push()
  }

  async setLine(line: string): Promise<void> {
    if (line === this.line) {
      return
    }
    this.line = line
    await this.push()
  }

  private async startTask(): Promise<void> {
    try {
      const info = this.context.abilityInfo
      const agent = await wantAgent.getWantAgent({
        wants: [{ bundleName: info.bundleName, abilityName: info.name }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 1,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      })
      const s = this.session
      if (!s) {
        return
      }
      await s.setLaunchAbility(agent)
      await backgroundTaskManager.startBackgroundRunning(this.context, ['audioPlayback'], agent)
      this.running = true
    } catch {
      throw new Error('Background playback start failed')
    }
  }

  private async stopTask(): Promise<void> {
    if (this.running) {
      try {
        await backgroundTaskManager.stopBackgroundRunning(this.context)
        this.running = false
      } catch {
        throw new Error('Background playback stop failed')
      }
    }
  }

  async close(): Promise<void> {
    this.ticket++
    try {
      await this.stopTask()
    } finally {
      const s = this.session
      this.session = undefined
      this.casting = false
      this.remoteName = ''
      this.localName = ''
      this.routeName = ''
      this.uri = ''
      this.title = ''
      this.artist = ''
      this.sourceArtist = ''
      this.tagArtist = ''
      this.album = ''
      this.duration = 0
      this.lyric = ''
      this.line = ''
      const art = this.artwork
      this.artwork = undefined
      try {
        if (s) {
          await s.destroy()
        }
      } catch {
        throw new Error('Media session cleanup failed')
      } finally {
        if (art) {
          art.release().catch(() => {})
        }
      }
    }
  }
}
