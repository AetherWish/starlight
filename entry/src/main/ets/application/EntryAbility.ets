import { Insets } from '../adaptive_layout/Layout'
import { UIAbility } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import { Services } from './Services'

export default class EntryAbility extends UIAbility {
  private services?: Services
  private main?: window.Window
  private darkBars: boolean = false

  private measure = (): void => {
    const win = this.main
    if (!win) {
      return
    }
    const insets = new Insets()
    for (const type of [window.AvoidAreaType.TYPE_SYSTEM, window.AvoidAreaType.TYPE_CUTOUT,
      window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR]) {
      try {
        const area = win.getWindowAvoidArea(type)
        insets.merge(area.topRect.height, area.bottomRect.height, area.leftRect.width, area.rightRect.width)
      } catch {
        console.warn('Avoid area unavailable')
      }
    }
    AppStorage.setOrCreate('windowInsets', insets)
  }

  private unbind(): void {
    const win = this.main
    this.main = undefined
    if (win) {
      try {
        win.off('avoidAreaChange', this.measure)
        win.off('windowSizeChange', this.measure)
      } catch {
        console.warn('Window already released')
      }
    }
  }

  private async updateBars(): Promise<void> {
    const win = this.main
    if (!win) {
      return
    }
    try {
      const ink = this.context.resourceManager.getColorSync($r('app.color.ink').id)
      const foreground = this.darkBars ? '#FFFFFFFF' : '#' + (ink >>> 0).toString(16).padStart(8, '0')
      await win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: foreground,
        navigationBarContentColor: foreground,
        enableStatusBarAnimation: true,
        enableNavigationBarAnimation: true
      })
    } catch {
      console.warn('System bar appearance managed by the window manager')
    }
  }

  onConfigurationUpdate(): void {
    this.measure()
    this.updateBars()
  }

  onWindowStageDestroy(): void {
    this.unbind()
  }

  onCreate(): void {
    this.services = new Services(this.context)
    this.services.orientationChanged = async (mode: number): Promise<void> => {
      const orientations = [window.Orientation.AUTO_ROTATION_RESTRICTED, window.Orientation.AUTO_ROTATION,
        window.Orientation.LANDSCAPE, window.Orientation.PORTRAIT]
      const win = this.main
      if (!win) { throw new Error('Window unavailable') }
      await win.setPreferredOrientation(orientations[mode] ?? orientations[0])
    }
    this.services.setSystemBarHandler((dark: boolean) => {
      this.darkBars = dark
      this.updateBars()
    })
    AppStorage.setOrCreate('services', this.services)
  }

  async onWindowStageCreate(stage: window.WindowStage): Promise<void> {
    try {
      this.unbind()
      AppStorage.setOrCreate('windowInsets', new Insets())
      this.main = stage.getMainWindowSync()
      await this.main.setWindowLayoutFullScreen(true)
      this.measure()
      this.main.on('avoidAreaChange', this.measure)
      this.main.on('windowSizeChange', this.measure)
      await this.updateBars()
    } catch {
      console.warn('Window insets unavailable')
    }
    try {
      await stage.loadContent('pages/Index')
    } catch {
      console.error('Player page failed to load')
    }
  }

  onDestroy(): void {
    this.unbind()
    this.services?.setSystemBarHandler(undefined)
    if (this.services) { this.services.orientationChanged = undefined }
    AppStorage.delete('windowInsets')
    this.services?.destroy().catch(() => console.warn('Service cleanup failed'))
    AppStorage.delete('services')
  }
}
