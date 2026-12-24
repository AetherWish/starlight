// Keep the original metadata for editing. Only membership and presentation use these names.
export function artistNames(tag: string): string[] {
  const names: string[] = []
  const parts = tag.split(/\s+(?:feat\.?|ft\.?|featuring|x)\s+|[;；、，,|／&＆×\u0000\r\n]+/i)
  for (const part of parts) {
    const credit = part.trim()
    const values = credit.toUpperCase() === 'AC/DC' ? [credit] : credit.split('/')
    for (const value of values) {
      const name = value.trim()
      if (name && !names.includes(name)) { names.push(name) }
    }
  }
  return names
}
