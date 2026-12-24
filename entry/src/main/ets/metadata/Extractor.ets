import * as multimedia from '../common/Multimedia'

// Both TaskPool scans and UI reads use the same capability checks.
export async function createExtractor(): Promise<multimedia.media.AVMetadataExtractor> {
  if (!canIUse('SystemCapability.Multimedia.Media.Core') ||
    !canIUse('SystemCapability.Multimedia.Media.AVMetadataExtractor')) {
    throw new Error('Metadata extraction unsupported')
  }
  try {
    return await multimedia.media.createAVMetadataExtractor()
  } catch {
    throw new Error('Metadata extractor unavailable')
  }
}
