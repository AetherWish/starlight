import { i18n } from '@kit.LocalizationKit'

let transliterator: i18n.Transliterator | undefined = undefined
let loaded: boolean = false

function latinTransliterator(): i18n.Transliterator | undefined {
  if (!loaded) {
    loaded = true
    for (const id of ['Han-Latin', 'Any-Latin']) {
      try {
        transliterator = i18n.Transliterator.getInstance(id)
        break
      } catch {
        transliterator = undefined
      }
    }
  }
  return transliterator
}

// Collation key for the title index: Latin titles keep their folded letters, Han titles
// use the platform's ICU transliteration so 提瓦特... lands under T. If no transliterator
// is available the folded original is kept, which preserves the previous behaviour.
export function titleKey(title: string): string {
  let text = title
  if (/[\u2e80-\u9fff\uf900-\ufaff]/u.test(title)) {
    const translator = latinTransliterator()
    if (translator) {
      try {
        const romanized = translator.transform(title)
        if (romanized && /[A-Za-z]/.test(romanized)) {
          text = romanized
        }
      } catch {
        text = title
      }
    }
  }
  return text.normalize('NFD').toLowerCase().replace(/[\u0300-\u036f]/g, '').replace(/\s+/g, '')
}
