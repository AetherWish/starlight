// Choose a same-directory sidecar without guessing a title or crossing a directory boundary.
// The audio and lyric names must have the same stem (case-insensitive).
export function matchSidecarName(audioName: string, names: string[]): string {
  const dot = audioName.lastIndexOf('.')
  if (dot <= 0 || !/\.(mp3|flac|aac|m4a|wav|ogg|opus|m4b|amr)$/i.test(audioName)) {
    return ''
  }
  const stem = audioName.substring(0, dot).toLowerCase()
  const candidates: string[] = []
  for (const name of names) {
    if (!name || name.includes('/') || name.includes('\\') || name === '.' || name === '..') {
      continue
    }
    const ext = name.lastIndexOf('.')
    if (ext <= 0 || !/^\.(lrc|ttml)$/i.test(name.substring(ext))) {
      continue
    }
    if (name.substring(0, ext).toLowerCase() === stem) {
      candidates.push(name)
    }
  }
  candidates.sort((left, right) => {
    const exactLeft = left === audioName.substring(0, dot) + '.lrc'
    const exactRight = right === audioName.substring(0, dot) + '.lrc'
    return (exactRight ? 1 : 0) - (exactLeft ? 1 : 0) || left.localeCompare(right)
  })
  return candidates.length > 0 ? candidates[0] : ''
}
