export function allowsFolders(api: number, selection: boolean, authorization: boolean): boolean {
  return api >= 26 && selection && authorization
}

// The API 26 phone image reports FolderSelection but displays a file-only sheet.
export function fileOnlyImage(api: number, model: string, abi: string): boolean {
  return api === 26 && model.toLowerCase() === 'emulator' && abi.split(',').includes('x86_64')
}
