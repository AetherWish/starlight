import { deviceInfo } from '@kit.BasicServicesKit'
import { uiMaterial } from '@kit.ArkUI'
import { glassSurfaceEnabled } from '../adaptive_layout/Layout'

export { glassSurfaceEnabled }

// Visual thickness mapped to the HarmonyOS 7+ immersive material styles.
export enum GlassDepth {
  Thin,
  Regular,
  Thick
}

export function deviceGlassSupported(): boolean {
  if (deviceInfo.sdkApiVersion < 26) {
    return false
  }
  try {
    return uiMaterial.isImmersiveMaterialSupported()
  } catch {
    return false
  }
}

export function glassEnabled(reduced: boolean, saving: boolean): boolean {
  return glassSurfaceEnabled(deviceInfo.sdkApiVersion, deviceGlassSupported(), reduced, saving)
}

// Only call on API 26+ devices that report immersive material support.
function glassMaterial(depth: GlassDepth = GlassDepth.Regular, interactive: boolean = false,
  tintColor?: ResourceColor, followTouchLight: boolean = true): uiMaterial.ImmersiveMaterial {
  if (deviceInfo.apiAvailable('26.0.0')) {
    const style = depth === GlassDepth.Thin ? uiMaterial.ImmersiveStyle.THIN :
      (depth === GlassDepth.Thick ? uiMaterial.ImmersiveStyle.THICK : uiMaterial.ImmersiveStyle.REGULAR)
    const options: uiMaterial.ImmersiveOptions = {
      style: style,
      interactive: interactive,
      applyShadow: true
    }
    if (tintColor !== undefined) {
      options.materialColor = tintColor
    }
    if (!followTouchLight) {
      options.lightEffect = null
    } else if (interactive) {
      options.lightEffect = { color: Color.White }
    }
    return new uiMaterial.ImmersiveMaterial(options)
  }
  throw new Error('Immersive material unavailable')
}

// Keep the API 26 attribute inside a version-checked native modifier.
export class GlassModifier implements AttributeModifier<CommonAttribute> {
  private depth: GlassDepth
  private interactive: boolean
  private color?: ResourceColor
  private enabled: boolean
  private followTouchLight: boolean

  constructor(depth: GlassDepth, interactive: boolean, color?: ResourceColor, enabled: boolean = true,
    followTouchLight: boolean = true) {
    this.depth = depth
    this.interactive = interactive
    this.color = color
    this.enabled = enabled
    this.followTouchLight = followTouchLight
  }

  applyNormalAttribute(component: CommonAttribute): void {
    if (this.enabled) {
      if (deviceInfo.apiAvailable('26.0.0')) {
        component.systemMaterial(glassMaterial(this.depth, this.interactive, this.color, this.followTouchLight))
      }
    }
  }
}

// Adds the immersive sheet material on API 26+; older devices keep the solid sheet color.
export function applySheetMaterial(options: SheetOptions, reduced: boolean, saving: boolean,
  fallback: ResourceColor): SheetOptions {
  options.showClose = false
  options.radius = { topLeft: 28, topRight: 28 }
  if (options.height !== SheetSize.FIT_CONTENT) {
    // Regular menus stay half-height; only large sheets may expand and collapse.
    options.detents = options.height === SheetSize.LARGE ?
      [SheetSize.LARGE, SheetSize.MEDIUM] : [SheetSize.MEDIUM]
  }
  if (glassEnabled(reduced, saving)) {
    if (deviceInfo.apiAvailable('26.0.0')) {
      options.systemMaterial = glassMaterial(GlassDepth.Regular, false)
      return options
    }
  }
  options.backgroundColor = fallback
  return options
}
