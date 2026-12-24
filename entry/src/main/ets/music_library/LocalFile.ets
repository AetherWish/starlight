import { common } from '@kit.AbilityKit'
import { systemShare } from '@kit.ShareKit'
import { fileIo, fileShare, fileUri, picker } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { pickerLimited, supportsFolders } from './FolderSupport'
import { ISettingsRepository } from '../settings/Settings'
import { IMusicRepository } from './Repository'

export class PlaylistTooLarge extends Error {}

export class PlaylistDocument {
  name: string = ''
  content: string = ''
}

export interface IMediaSource {
  pick(folder: boolean): Promise<string[]>
  persist(uri: string): Promise<boolean>
  activate(uri: string): Promise<void>
  last(): Promise<string>
  remember(uri: string): Promise<boolean>
  select(): Promise<string>
  restore(): Promise<string>
  shareBackup?(path: string): Promise<void>
  pickBackup?(): Promise<string>
  sharePlaylist?(name: string, content: string, plain: boolean): Promise<void>
  pickPlaylist?(): Promise<PlaylistDocument | undefined>
}

export class FolderUnavailable extends Error {}

export class LocalFile implements IMediaSource {
  private context: common.UIAbilityContext

  private repo: IMusicRepository
  private settings: ISettingsRepository

  constructor(context: common.UIAbilityContext, repo: IMusicRepository, settings: ISettingsRepository) {
    this.repo = repo
    this.settings = settings
    this.context = context
  }

  async select(): Promise<string> {
    const options = new picker.DocumentSelectOptions()
    options.maxSelectNumber = 1
    options.fileSuffixFilters = ['.mp3,.flac,.aac,.m4a,.wav,.ogg,.opus,.m4b,.amr']
    const files = await new picker.DocumentViewPicker(this.context).select(options)
    return files.length > 0 ? files[0] : ''
  }

  async pick(folder: boolean): Promise<string[]> {
    const options = new picker.DocumentSelectOptions()
    if (folder) {
      if (!supportsFolders() || pickerLimited()) {
        throw new FolderUnavailable('No folder picker')
      }
      options.selectMode = picker.DocumentSelectMode.FOLDER
      options.maxSelectNumber = 1
    } else {
      options.maxSelectNumber = 100
      options.fileSuffixFilters = ['.mp3,.flac,.aac,.m4a,.wav,.ogg,.opus,.m4b,.amr']
    }
    const files = await new picker.DocumentViewPicker(this.context).select(options)
    if (folder && files.length > 0) {
      const root = files[0]
      if (files.length !== 1 || !root.startsWith('file://docs/') || root.includes('?') || root.includes('#')) {
        throw new FolderUnavailable('Unexpected folder result')
      }
      const path = decodeURIComponent(root.substring('file://docs'.length))
      try {
        if (!path.split('/').includes('..') && (await fileIo.lstat(path)).isDirectory()) {
          return files
        }
      } catch {
        throw new FolderUnavailable('Directory inaccessible')
      }
      throw new FolderUnavailable('Expected a local directory')
    }
    return files
  }

  async activate(uri: string): Promise<void> {
    if (!canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization')) {
      throw new Error('Unavailable grant')
    }
    try {
      await fileShare.activatePermission(this.policy(uri))
    } catch {
      throw new Error('Read grant unavailable')
    }
  }

  async persist(uri: string): Promise<boolean> {
    if (!canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization')) {
      return false
    }
    try {
      const policies = this.policy(uri)
      await fileShare.persistPermission(policies)
      return true
    } catch {
      return false
    }
  }

  private policy(uri: string): fileShare.PolicyInfo[] {
    return [{ uri: uri, operationMode: fileShare.OperationMode.READ_MODE }]
  }

  async last(): Promise<string> {
    return this.settings.last()
  }

  async remember(uri: string): Promise<boolean> {
    try {
      const old = await this.last()
      if (!await this.persist(uri)) {
        return false
      }
      await this.settings.remember(uri)
      if (old && old !== uri && !await this.repo.retained(old)) {
        try {
          await fileShare.revokePermission(this.policy(old))
        } catch {
          console.warn('Previous grant cleanup failed')
        }
      }
      return true
    } catch {
      return false
    }
  }

  async restore(): Promise<string> {
    const uri = await this.last()
    if (!uri) {
      throw new Error('Unavailable grant')
    }
    await this.activate(uri)
    return uri
  }

  async sharePlaylist(name: string, content: string, plain: boolean): Promise<void> {
    if (!canIUse('SystemCapability.Collaboration.SystemShare')) { throw new Error('Sharing unavailable') }
    try {
      // Separate directories let a receiving app finish reading an earlier version.
      const dir = this.context.tempDir + '/playlist-' + Date.now()
      await fileIo.mkdir(dir)
      const safe = name.replace(/[\\/:*?"<>|\u0000-\u001f]/g, '_').trim().slice(0, 60) || 'Starlight'
      const path = dir + '/' + safe + (plain ? '.txt' : '.m3u8')
      const bytes = new util.TextEncoder().encodeInto(content)
      const file = await fileIo.open(path, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
      try {
        let offset = 0
        while (offset < bytes.byteLength) {
          const chunk = bytes.buffer.slice(bytes.byteOffset + offset, bytes.byteOffset + Math.min(offset + 65536, bytes.byteLength)) as ArrayBuffer
          const written = await fileIo.write(file.fd, chunk)
          if (written <= 0) { throw new Error('Incomplete export') }
          offset += written
        }
      } finally {
        await fileIo.close(file)
      }
      await this.shareFile(path)
    } catch (error) {
      throw error as Error
    }
  }

  async shareBackup(path: string): Promise<void> {
    if (!canIUse('SystemCapability.Collaboration.SystemShare')) { throw new Error('Sharing unavailable') }
    await this.shareFile(path)
  }

  async pickBackup(): Promise<string> {
    const options = new picker.DocumentSelectOptions()
    options.maxSelectNumber = 1
    options.fileSuffixFilters = ['.db']
    const files = await new picker.DocumentViewPicker(this.context).select(options)
    return files[0] || ''
  }

  private async shareFile(path: string): Promise<void> {
    try {
      const data = new systemShare.SharedData({ utd: 'general.file', uri: fileUri.getUriFromPath(path) })
      await new systemShare.ShareController(data).show(this.context, {})
    } catch (error) {
      throw error as Error
    }
  }

  async pickPlaylist(): Promise<PlaylistDocument | undefined> {
    try {
      const options = new picker.DocumentSelectOptions()
      options.maxSelectNumber = 1
      options.fileSuffixFilters = ['.m3u8']
      const files = await new picker.DocumentViewPicker(this.context).select(options)
      if (!files.length) { return undefined }
      const doc = new PlaylistDocument()
      doc.name = new fileUri.FileUri(files[0]).name.replace(/\.m3u8$/i, '')
      const file = await fileIo.open(files[0], fileIo.OpenMode.READ_ONLY)
      try {
        const size = (await fileIo.stat(file.fd)).size
        if (size > 16 * 1024 * 1024) { throw new PlaylistTooLarge('Playlist too large') }
        if (size < 1) { throw new Error('Invalid playlist size') }
        const bytes = new Uint8Array(size)
        let offset = 0
        while (offset < size) {
          const chunk = new ArrayBuffer(Math.min(65536, size - offset))
          const count = await fileIo.read(file.fd, chunk)
          if (!count) { throw new Error('Incomplete playlist') }
          bytes.set(new Uint8Array(chunk, 0, count), offset)
          offset += count
        }
        doc.content = util.TextDecoder.create('utf-8').decodeToString(bytes)
        return doc
      } finally {
        await fileIo.close(file)
      }
    } catch (error) {
      throw error as Error
    }
  }
}
