export function sectionMotion(x: number, still: boolean): TransitionEffect {
  return TransitionEffect.translate({ x: x }).combine(TransitionEffect.opacity(0))
    .animation({ duration: still ? 0 : 210, curve: Curve.EaseOut })
}
