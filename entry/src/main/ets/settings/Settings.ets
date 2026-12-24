import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'

export interface ISettingsRepository {
  last(): Promise<string>
  remember(uri: string): Promise<void>
}

export class Settings implements ISettingsRepository {
  private context: common.UIAbilityContext

  constructor(context: common.UIAbilityContext) {
    this.context = context
  }

  private async read(key: string, fallback: number | string): Promise<number | string> {
    try {
      const db = await preferences.getPreferences(this.context, 'local')
      const value = await db.get(key, fallback)
      if (typeof value === 'string' && typeof fallback === 'string') {
        return value
      }
      if (typeof value === 'number' && typeof fallback === 'number') {
        return value
      }
    } catch {
      return fallback
    }
    return fallback
  }

  private async save(key: string, value: number | string): Promise<void> {
    try {
      const db = await preferences.getPreferences(this.context, 'local')
      await db.put(key, value)
      await db.flush()
    } catch {
      throw new Error('Local preference write failed')
    }
  }

  async option(key: string): Promise<number> {
    return await this.read(key, 0) as number
  }

  setOption(key: string, value: number): Promise<void> {
    return this.save(key, value)
  }

  async mode(): Promise<number> {
    return await this.read('mode', 0) as number
  }

  saveMode(mode: number): Promise<void> {
    return this.save('mode', mode)
  }

  async speed(): Promise<number> {
    const value = await this.read('speed', 1) as number
    return value > 0 ? value : 1
  }

  saveSpeed(speed: number): Promise<void> {
    return this.save('speed', speed)
  }

  async tuning(): Promise<string> {
    return await this.read('tuning', '') as string
  }

  saveTuning(raw: string): Promise<void> {
    return this.save('tuning', raw)
  }

  async last(): Promise<string> {
    return await this.read('last', '') as string
  }

  remember(uri: string): Promise<void> {
    return this.save('last', uri)
  }
}
