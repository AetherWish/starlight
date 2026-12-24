import { deviceInfo } from '@kit.BasicServicesKit'
import { allowsFolders, fileOnlyImage } from './ImportPolicy'

export function pickerLimited(): boolean {
  return deviceInfo.deviceType === 'phone' &&
    fileOnlyImage(deviceInfo.sdkApiVersion, deviceInfo.productModel, deviceInfo.abiList)
}

export function supportsFolders(): boolean {
  return allowsFolders(deviceInfo.sdkApiVersion,
    canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection'),
    canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization'))
}
