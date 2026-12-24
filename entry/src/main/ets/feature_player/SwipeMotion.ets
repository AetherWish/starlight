// Pure gesture policy for the mini player's horizontal swipe text motion.
export const SWIPE_THRESHOLD: number = 36
export const SLIDE_LIMIT: number = 56
export const SLIDE_FOLLOW: number = 0.45

// Returns 1 for the next track (left swipe), -1 for the previous track (right swipe), 0 otherwise.
export function swipeDirection(offsetX: number): number {
  if (offsetX <= -SWIPE_THRESHOLD) {
    return 1
  }
  if (offsetX >= SWIPE_THRESHOLD) {
    return -1
  }
  return 0
}

// Text follows the finger at a lower rate and stops at the slide limit.
export function slideResistance(offsetX: number): number {
  if (!Number.isFinite(offsetX)) {
    return 0
  }
  const value = offsetX * SLIDE_FOLLOW
  return Math.max(-SLIDE_LIMIT, Math.min(SLIDE_LIMIT, Math.round(value)))
}

// Outgoing text leaves opposite the incoming direction; incoming text enters from the direction of travel.
export function slideExit(direction: number): number {
  return -direction * SLIDE_LIMIT
}

export function slideEnter(direction: number): number {
  return direction * SLIDE_LIMIT
}
