# API 兼容清单

## 列表与投播输出

滑选使用 ArkUI 手势、Scroller 和 FrameNode。AVSession.getOutputDeviceSync 与 outputDeviceChange 提供投播目标。音频设备能力可用时读取音乐首选路由，后续以当前播放器 audioOutputDeviceChangeWithInfo 返回的设备显示名更新。不读取蓝牙地址，不增加权限。上述接口均在 API 22 内可用。

## 未发布 · 手账

带操作的提示条由 ArkUI 页面控件构成。沿用已有 AppIcon、GlassModifier 和 applySheetMaterial。系统达到 API 26 且设备支持沉浸材质时应用光感。启用减少动态效果或省电模式时回退为实色。API 22–25 和不支持该材质的设备同样使用实色。播放页手账和手账页编辑均使用 SheetSize.MEDIUM。减少动态效果或省电时，分栏、手账本选择页和保存提示条过渡时长归零。提示条通过已有 GlassModifier 关闭交互形变和跟随触点的光效。无新增权限和依赖。

## 0.7.0 星光手账

使用当前 SDK 中的 AVPlayer.seekDone 与现有 ArkUI 控件、手势和本地 RDB。最低 API 22、目标 API 26。未增加权限、依赖或新的高版本专用能力。API 22–25 文件导入、API 26+ 目录能力判定沿用原实现。进度点使用普通圆角背景。

## 未发布 · 播放面板

- 使用 API 12 起的 `onTouchIntercept` 区分进度条起手与页面滑动。系统 `setLoopMode` 回调按点击处理，由播放服务在串行命令内计算下一模式，状态推送继续使用 `sessionMode` 映射。
- `bindContentCover` 展示独立封面副本。有图库能力时使用纯图标 `SaveButton`，仅授权成功后通过 `PhotoAccessHelper.createAsset` 新建 PNG，写入当前预览副本。未申请常驻图库读写权限，未修改音频文件。

## 未发布 · 发布前构建与运行时守卫（2026-12-24）

本机已升级至 DevEco Studio 26.0.1.450，默认 SDK 为 HarmonyOS 26.0.1 Release（API 26，26.0.1.130），配套 Hvigor 6.26.22、OHPM 26.0.1.220 与 Node 24.14.1。已在升级后重新核对 `openharmony/ets/kits`、对应的 `openharmony/ets/api` 声明及 `openharmony/toolchains/lib/PermissionDefinitions.json`；`build-profile.json5` 仍为 compatible 22、target 26，没有新增权限、依赖或高版本调用。

| 边界 | 本地 SDK 声明与处理 | 低版本／失败路径 |
| --- | --- | --- |
| RDB 结果集（`Store.ets`） | `RdbStore.querySql`、`ResultSet.goToFirstRow/goToNextRow/getString/close` 均为 API 9 起声明并标注可抛 `BusinessError`。`checkSnapshot` 与 `schema` 在既有 `finally` 关闭结果集之外显式捕获并重抛，保留原始失败的传播。 | 查询、完整性或外键校验失败时恢复流程继续回滚并报错，不把空结果当成合法备份。API 22 起可用，无分支变化。 |
| 文件、分享与歌单导入（`LocalFile.ets`） | `fileIo.mkdir/open/write/read/stat/close`、`ShareController.show` 与 `DocumentViewPicker.select` 均在 API 22 基线内且声明可抛错。导出、分享与 M3U8 读取显式捕获后重抛，已打开的文件仍在 `finally` 关闭。 | 分享能力仍由 `SystemCapability.Collaboration.SystemShare` 判定；临时目录、写入、系统分享面板或歌单读取失败时调用方显示原有失败提示，不留下半读状态。 |
| 握持检测（`Index.ets`） | `HoldingHandStatus`、`motion.on/off('holdingHandChanged')` 自 API 20 声明，`@syscap SystemCapability.MultimodalAwareness.Motion`；`PermissionDefinitions.json` 中 `ohos.permission.DETECT_GESTURE` 为 normal／system_grant、since 20。调用现直接位于 `if (canIUse('SystemCapability.MultimodalAwareness.Motion'))` 内，满足编译器能力分支规则。 | API 22–25、设备无该 SysCap 或订阅失败时不调用 motion API，握持索引保持左侧；仅 `RIGHT_HAND_HELD` 移右。权限清单未改变。 |
| Toast 错误提示 | `PromptAction.showToast` 声明 401／100001 可抛异常。关于页、歌单导入反馈与旋转失败提示按尽力展示处理；异常只跳过提示，不回滚已完成的业务状态。 | Toast 上下文不可用时不崩溃；旋转状态、歌单导入结果与原业务返回语义保持。 |
| 歌词按钮组件 ID | 横屏分支使用 `lyricsLandscape`，竖屏分支保留 `lyrics`，避免单个 `PlayerPage` 的互斥分支出现重复组件 ID。 | 仅影响测试标识，不改变布局、点击回调、播放器生命周期或 API 版本。 |

签名配置不属于 API 或运行时代码。`build-profile.json5` 已移除全部签名路径与口令，未配置本地签名时 HAP 为 unsigned，Hvigor 输出一条 `No signingConfig found`；发布签名必须在仓库外注入。上述改动已通过主机 Hypium 与 HAP 强制重编译，设备行为仍未在本轮验证，记录见 [测试记录](TEST_PLAN.md)。

## 当前安装与导入基线

最低 HarmonyOS 6.0.2（API 22），目标 API 26。以下历史阶段的版本号仅说明当时的构建或接口引入时间。

| 系统 | 导入策略 |
| --- | --- |
| API 22–25 | 只显示歌曲多选，保留单文件试听和手动歌词选择。即使系统报告目录能力也不使用 FOLDER |
| API 26+ | deviceInfo.sdkApiVersion 达标且 FolderSelection、FolderAuthorization 都可用时额外开放目录入口。选择器和扫描器独立复查策略 |
| 目录返回异常 | 只接受单个本地 file://docs/ 目录。普通文件、多项返回或不支持的来源不会进入递归扫描。明确不支持时本次会话隐藏目录入口，保留文件多选 |

依据华为[选择用户文件](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/select-user-file/)和 [fileShare 参考](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/js-apis-fileshare/)。手机 FOLDER 从 26.0.0 开始支持。媒体类 URI 从 API 22 起可申请持久化，仍须获得临时授权并符合设备和来源限制。远端 URI 不保证持久化。

### 未发布 · 功能迭代的 API 边界（2026-12-23）

| 能力 | 使用与兼容 |
| --- | --- |
| 下拉刷新与横向切换 | 曲库歌曲列表使用 `Refresh`（`onRefreshing`／`refreshing`），统计顶部切换为现有 Button 与 PanGesture；复用既有 ArkUI 能力，无新增权限、无新增第三方依赖 |
| 主题输入与动画 | HEX 输入沿用 `TextInput`，颜色经字符串解析为 `ResourceColor`；过渡沿用 `animateTo`，`reduced || saving` 时 duration=0；无新增平台接口 |
| 文件夹分栏 | 仍沿用 `music_library/FolderSupport` 的 API 26+ 能力检查、目录与文件授权、picker 受限状态判定；API 22–25 仅文件导入，不显示文件夹分栏，不递归访问循环链接或授权范围外目录。查询只按授权根内音频的直接父目录分组并复用 `selection()`，未新增权限 |
| ReplayGain／内嵌歌词 | 系统 `customInfo` 为主，FLAC 另有只读 Vorbis Comment 解析；结果仅用于资料展示与歌词，不进入播放器或 DSP。128 KiB 内嵌歌词上限在导入阅读器与实时播放共用；超限／畸形／±100 dB 外增益忽略。真实格式标签覆盖率由设备决定，仍需真机验收 |
| 横屏重排 | `PlayerPage.landscape()` 只在直板机（`!side`、宽 ≥ 540 vp、宽 > 高、可用高 < 600 vp）启用；并排双栏、方屏和较矮窗口继续走既有分支。不创建新播放器、不新增方向 API 或权限 |
| 播放页复制与队列拖拽 | 长按复制经系统 `pasteboard.createData`／`getSystemPasteboard().setData`（`@kit.BasicServicesKit`）写入纯文本，不新增剪贴板权限、不自行读取剪贴板；失败只忽略并保持菜单状态可重试。长按与竖直拖拽使用 ArkUI `LongPressGesture`／`PanGesture` 顺序手势组，不注册系统返回拦截或新权限；低版本无差异 API |
| 专辑背景、歌词图标与模式菜单 | `PlayerBackdrop` 复用既有 `image.createImageSource`／`createPixelMap` 只读加载用户已有封面，模糊通过 ArkUI `.blur()`，无新增权限。`blur()`、`bindMenu`、`List.onScrollStart/onScrollIndex` 等均为 API 22 已有能力；`MenuItem.symbolStartIcon` 使用 `SymbolGlyphModifier`（导入 `@kit.ArkUI`），高版本字段继续沿用项目 ArkTS 版本告警审查；实际最低版本安装仍需真机验证。新增的图标是本地 SVG 资源，不增加权限、依赖或网络访问 |

## Phase 2 增量

| 本机 SDK 声明 | API 12 路径 |
| --- | --- |
| MediaKit / AVMetadata.customInfo | 自 API 12 起可读取平台暴露的自定义键。早期仅尝试识别四个歌词键；当前代码统一经 `metadata/Tags.ets` 归一化，识别更多歌词及 ReplayGain 键，具体覆盖以目标 SDK／格式实际返回为准 |
| CoreFileKit / ArkTS | DocumentViewPicker 选取 .lrc，TaskPool 内只读 openSync、statSync、readSync 和 closeSync。util.TextDecoder.create('utf-8').decodeToString 处理文本。没有目录权限时允许手动选择 |
| ArkUI | Menu、MenuItem、TextInput、Scroll、LazyForEach、Scroller.scrollToIndex、UIContext.showAlertDialog 和 API 12 的 getHostContext 用于交互 |
| ArkData / 计时 | 沿用关系库与 Preferences。定时使用 ArkTS 运行时 setInterval、clearInterval 和截止时间，不引入网络、后台唤醒或新权限 |

## Phase 1 增量

| 本地声明 | 使用与兼容 |
| --- | --- |
| @ohos.data.relationalStore | getRdbStore、querySql、executeSql、insert、beginTransaction、commit、rollBack、version 和 ResultSet.close。RdbStore.close 自 API 12 起可用。未使用高版本独立 Transaction 对象 |
| @ohos.file.picker | DocumentSelectOptions.maxSelectNumber 设置 100。FOLDER 枚举自 API 11 声明，手机端适用版本见当前基线 |
| @ohos.fileshare | 只对用户选择的文件或目录根 persistPermission、activatePermission。避免使用 API 17 才有的 checkPersistentPermission。失败保留临时访问尝试 |
| @ohos.taskpool、@ohos.file.fs | @Concurrent 与 taskpool.execute 处理单目录枚举和逐文件提取。listFileSync、lstatSync、statSync、openSync 和 closeSync 位于任务线程。目录仅接受本地 file://docs/ 来源 |
| @ohos.multimedia.media | API 11 起的 createAVMetadataExtractor、fetchMetadata、release，AVPlayer.seek 使用 SEEK_PREV_SYNC。读取标签不代表支持所有编码 |
| @ohos.multimedia.avsession | 新增 playNext、playPrevious 和 seek 监听，保留 play、pause、stop。系统按钮可用性依赖队列边界和系统面板 |
| ArkUI | LazyForEach、IDataSource、Slider、UIContext.showAlertDialog（API 10）。使用界面上下文避免全局 AlertDialog 的弃用告警 |

## Phase 0 基线

本机 DevEco Studio/sdk/default/sdk-pkg.json 标记 26.0.0.105 Release。由工具选择内置 SDK。构建产物 pack.info 记录 compatible 12、target 26、Release。以下依据本机 openharmony/ets/api 声明和 toolchains/lib/PermissionDefinitions.json。当前版本不再支持 API 12。

| 路径 | 声明与基线 | 限制及处理 |
| --- | --- | --- |
| CoreFileKit | @ohos.file.picker，DocumentViewPicker(context) 12，fileSuffixFilters 10 | 只选择一项。后缀只过滤候选，不保证解码 |
| 只读文件 | fileIo.open / close，AVPlayer.fdSrc，基线内 | 不推断全盘权限。避免 API 15 的 FileUri.name，使用 URI 末段显示 |
| 授权 | @ohos.fileshare，persistPermission、activatePermission、revokePermission 11 | FILE_ACCESS_PERSIST 为 normal、system_grant。检查 FolderAuthorization，失败保留本次只读访问或提示重选 |
| ArkData | Preferences.getPreferences、get、put、flush，基线内 | 只保存最近的持久 URI，不保存文件内容 |
| MediaKit | @ohos.multimedia.media，createAVPlayer 9、stateChange、timeUpdate、error、audioInterrupt 9，audioOutputDeviceChangeWithInfo 11 | 无设备能力或解码失败时释放并重选。耳机、通话需实机 |
| AVSessionKit | @ohos.multimedia.avsession，createAVSession、setLaunchAbility 10，audio 会话、play / pause / stop、元数据与位置 | stop 暂按暂停处理，失败提示受限 |
| BackgroundTasksKit | @ohos.resourceschedule.backgroundTaskManager，字符串数组版 startBackgroundRunning 12、stopBackgroundRunning 9 | 声明 KEEP_BACKGROUND_RUNNING、audioPlayback，配合 WantAgent 和已激活会话。系统可回收，尚未覆盖全部取消原因 |
| ArkUI | onAreaChange、非全屏窗口、Scroll、资源限定符，基线内 | 外屏能否启动由系统决定，无法展示时依赖系统媒体面板或转内屏操作 |

未直接使用 API 12 以上调用。更高系统的后台策略仍需单独测试。仅声明上述两项权限。构建器仍报告可抛异常和部分设备缺少媒体能力的警告，主要异常由播放服务队列或系统桥调用方捕获。

## Phase 3 窗口 API

最低 API 22，目标 26。主窗口使用 setWindowLayoutFullScreen、setWindowSystemBarProperties、getWindowAvoidArea 及 windowSizeChange、avoidAreaChange 监听。合并 TYPE_SYSTEM、TYPE_CUTOUT、TYPE_NAVIGATION_INDICATOR，配置变化时刷新前景色。未依赖 API 26 的窗口能力。外屏启动由系统决定，未获准时沿用已有的系统媒体控制。

## Phase 4

沿用 API 22 下限、目标 26。使用本地 SDK 声明的 RdbStore.backup/restore（API 9 起）、Preferences、只读文件描述符和 statSync。目录枚举仍受 supportsFolders 控制。未新增权限或第三方依赖。

## 播放页材质与取色

AVMetadataExtractor.fetchAlbumCover、PixelMap、effectKit.createColorPicker 和 power.getPowerMode 使用最低版本可用的声明。仅 API 26 及以上且 uiMaterial.isImmersiveMaterialSupported() 返回 true 时启用 ImmersiveMaterial（最初用于播放页控制条，现扩展到下文列出的界面表面）。每 15 秒检查电源模式。节能时停用取色、渐变着色与动态材质，用户减少动态效果时保留静态配色，关闭渐变过渡和歌词平滑跟随。仅在 API 26 以上的执行分支调用 systemMaterial。官方作用域约束见下方「沉浸光感作用域与内联歌词」。

## 未发布 · 原生组件与沉浸光感

最低 API 22、目标 26 不变，未新增依赖、权限或网络能力。材质调用集中在 `common/Immersive.ets`，所有入口先经 `glassEnabled`（API ≥ 26、运行时能力检查通过、未减少动态效果、非省电）再执行；不满足时走原有实色分支。

| 能力 | 声明与使用 | 低版本与失败处理 |
| --- | --- | --- |
| `@ohos.arkui.uiMaterial` | `ImmersiveMaterial`、`ImmersiveOptions`（`style`、`materialColor`、`interactive`、`applyShadow`、`lightEffect`）、`ImmersiveStyle` 的 `THIN`/`REGULAR`/`THICK`、`isImmersiveMaterialSupported()` 均声明为 `@since 26.0.0`。只在 `glassEnabled` 为 true 时构造并传入 `systemMaterial`。 | API 22–25 先由 `deviceInfo.sdkApiVersion < 26` 返回 false，不访问该模块成员；API 26+ 的能力查询包在 try/catch 内，异常按不支持处理。类型导入为编译期，运行期仅在受保护分支内解引用。 |
| `CommonMethod.systemMaterial` | `@since 26.0.0`，用于 `Column`、`Row`、`Button` 等节点。页面以 if/else 生成两个分支：玻璃分支只调用 `systemMaterial`，实色分支沿用 `backgroundColor`/`border`/`shadow`，不混用。 | 低版本与非玻璃分支保留原外观；`ImmersiveOptions.materialColor` 使用半透明主题色，`applyShadow` 保持默认 true，交互按钮额外启用 `interactive` 与 `lightEffect`。 |
| `SheetOptions.systemMaterial` | `bindSheet` 的 `SheetOptions.systemMaterial` 为 `@since 26.0.0`。`applySheetMaterial` 在启用时设置 `systemMaterial`，否则写回 `backgroundColor` 回退色。用于歌曲操作、播放队列、曲目详情、歌单操作四个半模态面板。 | `onDisappear` 复位打开状态的逻辑不变；面板内容行的半透明填充由 `glass_tint`/`glass_accent` 主题色提供，不依赖材质 API。 |
| 原生组件与系统符号 | 曲库搜索改用 `Search`（`searchIcon`、`placeholderColor`、`placeholderFont`、`textFont`、`cancelButton`），统计占比条改用 `Progress`（`ProgressType.Linear`），播放页控制符改用 `SymbolGlyph` 系统符号 `backward_end_fill`、`pause_fill`、`play_fill`、`forward_end_fill`。 | 均为基线 API，无需版本分支；构建通过表示符号名在当前 SDK 中可解析。主机测试不渲染真实字形，视觉对齐与对比度仍需设备确认。 |

本轮新增的 API 26 告警为 `systemMaterial`/`uiMaterial` 的「supported since SDK version 26」提示，属于受运行时版本与能力门控的预期告警；历史记录中的重复 ID 告警已随本轮模板收拢清理，最终构建无 ERROR/WARN。材质作用域与实测范围见下方和 [测试记录](TEST_PLAN.md)，低版本设备仍需实机验收。

### 未发布 · 底部材质裁形与返回转场

- 迷你播放条、底部导航胶囊与折叠导航的材质层使用 `RectShape`／`CircleShape` 配合 `CommonMethod.clipShape`。本地 SDK 声明 `clipShape` 与两种形状自 API 12 可用，低于项目 API 22 下限，因此无需新增版本分支；`systemMaterial` 仍只经 `GlassModifier` 的 API 26 与运行时能力门控进入。API 22–25 和非玻璃分支只显示原实色圆角／圆形，不创建形状材质层。
- 底部播放条与导航的透明材质使用 `ImmersiveOptions` 默认的透明 `materialColor`，不再传入 `glass_tint`，并保持 `GlassDepth.Regular`。交互式材质设置 `interactive: true` 与受支持的 `lightEffect: { color: Color.White }`，由 API 26 系统按触摸位置驱动形变和高光；`LightEffectOptions` 只允许指定颜色，不提供光斑半径、强度或位置字段，具体反馈强度由设备能力与系统实现决定。两者仍在 `GlassModifier` 的版本与运行时能力门控内构造；列表覆盖布局、形状裁剪和共享转场期间的裁切切换是纯 ArkUI 布局，不新增 API 或权限。
- 返回转场只组合既有 `animateTo`、`getFrameNodeById`、`getPositionToWindow` 与 `getComponentSnapshot().getSync`，没有新增高版本系统 API、权限或依赖。临时 `PixelMap` 仅在单次详情往返期间存在，结束、取消、窗口变化或页面销毁时释放。

## 未发布 · 沉浸光感作用域与内联歌词

- 官方文档（[开启沉浸光感](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-immersive-light-sense-enable)、[组件适配](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-immersive-light-sense-component-adaptation)、[常见问题](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-guides/arkts-immersive-light-sense-faq)）规定：除指定弹窗、菜单、半模态及 Slider/Toggle/Select 外，通用容器的 `systemMaterial` 只在 `Navigation`/`NavDestination` 标题栏或 `barPosition=End` 的横向底部 `TabBar` 中生效；越界日志为 `Material inactive: out of scope. Use component in navigation title bar or Tabbar.`。本轮在 `pages/Index.ets` 恢复 `Navigation(host).title({ builder: workspace, height: '100%' }, { barStyle: BarStyle.STACK })` 作为作用域宿主，`entry/src/main/module.json5` 维持 `ohos.arkui.UIMaterial.state=enable`。因此既有 `GlassModifier` 在 API 26 支持设备上恢复；普通低版本不进入 API 26 分支，仍为实色。状态栏与底部导航条由全屏窗口和深色播放背景透出，系统栏图标颜色按亮暗切换。
- 歌单详情不再使用原生 `pushPath` 或 `NavDestination` 标题栏包裹，而是 `pages/Index.ets` 的工作区根 `Stack` 内的 `playlistOverlay`；它覆盖迷你播放条与底栏、避让系统安全区，`animateTo` 驱动进入／退出，边缘返回由系统处理，应用通过 `onBackPress` 关闭详情。这样不会挂起 `Navigation` 标题栏宿主中的材质节点。返回后调色板或筛选复位为全部歌曲（scope `0`），不再传入代表收藏的 `-1`。
- 内联歌词由 `PlayerPage.ets` 的 `lyricsOpen` 状态驱动，同一播放页内切换标题区、封面与歌词列表；`Text` 歌名使用 `TextOverflow.MARQUEE`（减少动态效果时保留静态截断）、艺人单行省略、控件整体上移，歌词列表使用已有的行定位和滚动。偏移与对齐入口在底部右侧，全部使用现有 `Menu`/`Button`，动画时长受 `reduced || saving` 门控。没有新增权限、依赖或数据库迁移。
- 自动同名歌词：`lyrics/LyricsMatch.ets` 是纯匹配函数；`lyrics/LyricsStore.ets` 先检查 `sources.root_uri` 为音频上级目录的目录授权来源，再通过 TaskPool 的 `readFolderSidecar` 只读列举该目录、匹配同一主文件名、限制 512 KiB，并返回文本而非路径。已保存（手动/绑定/内嵌）→ 目录同名 → 兼容直连邻居授权的顺序保持向后兼容，失败静默为暂无歌词。单文件 URI 授权不触发目录枚举。

## API 26 手机目录选择修正

DocumentSelectOptions 使用 FOLDER、maxSelectNumber=1，不传后缀或聚合模式。两项 SysCap 不能保证系统界面实现了目录确认。仅对 API 26、phone、productModel 为 emulator 且 ABI 含 x86_64 的组合停用目录选择入口，保留原有已授权来源扫描策略。后续镜像升级应复测该例外。

## 未发布 · 整体界面与体验更新

最低 API 22、目标 26 不变，未新增依赖、权限或网络能力。本机 SDK 声明和运行时路径如下：

| 能力 | 声明与使用 | 低版本与失败处理 |
| --- | --- | --- |
| MediaKit / AVMetadata.encoder | `@ohos.multimedia.media.d.ts` 中 `@since 26.0.0`。播放页「信息」只在 `deviceInfo.sdkApiVersion >= 26` 且值非空时读取 `meta.encoder` | API 22–25 不访问该字段；`TrackDetails.encoderFrom` 回退检查已有 `customInfo` 的常见编码键。缺失时显示占位，不据此推断编码器。结束时释放提取器并关闭文件描述符 |
| CoreFileKit / ShareKit 歌单 | DocumentViewPicker.select 选择单个 M3U8。tempDir、fileIo.open/write/close、fileUri.getUriFromPath 和 ShareController.show 均在 API 22 基线内 | 仅在具备 SystemCapability.Collaboration.SystemShare 时分享应用生成的临时文件。无能力或打开失败时提示。无新增权限 |
| 歌词滚动 | List.contentStartOffset、contentEndOffset（API 11）和 onSizeChange（API 12） | 按窗口与首尾歌词行高重新计算间距 |
| ArkUI 与定时 | 迷你播放条水平滑动、播放页详情展开和响应式导航使用现有 ArkUI 组件。电源模式沿用已接入的 `power.getPowerMode`，`setInterval` 每 15 秒采样；取色、渐变和材质继续受系统能力、减少动态效果及省电降级控制 | 电源读取抛异常时按省电保守处理。用户减少动态效果或开启省电时停用流光、过渡和高成本视觉效果，不中断音频播放。页面只订阅播放快照，不在布局或列表项创建引擎 |

本轮增加的是交互、只读元数据展示、本地文本导出、只读统计和歌单字段迁移。实际系统分享与歌单导入、M3U8 在其他播放器中的路径解析、编码器标签覆盖率、电源模式切换、真实折叠与动态效果需设备复测；验证计数和未覆盖项见 [测试记录](TEST_PLAN.md)。

## 未发布 · 系统媒体控件与半模态面板

最低 API 22、目标 26 不变，未新增依赖、权限或网络能力。本机 SDK 声明和运行时路径如下：

| 能力 | 声明与使用 | 低版本与失败处理 |
| --- | --- | --- |
| AVSession 元数据 | `AVMetadata` 的 `artist`、`album`、`mediaImage`、`lyric` 自 API 10 起声明，`singleLyricText` 自 API 17 起声明；本项目最低 API 22，均无需版本分支。`mediaImage` 传入由 `AVMetadataExtractor.fetchAlbumCover` 读取并缩至 512 像素上限的 `PixelMap`；`lyric` 为标准 LRC 文本，`singleLyricText` 为当前行。 | 会话跨曲目复用，仅出错、恢复曲库或销毁时关闭。封面、歌词或字段读取失败时省略对应字段并继续播放；无封面/无歌词时不保留上一曲内容。未调用 API 23 的 `enableDesktopLyric`/`setDesktopLyricVisible` 等桌面歌词接口。 |
| AVSession 状态 | 沿用 `setAVPlaybackState` 的 PLAY/PAUSE/COMPLETED 状态与位置；加载下一曲时保持 PLAY 与后台任务，暂停/空闲时才停止持续任务。 | `setAVMetadata`/`setAVPlaybackState` 失败由 `Playback.sync` 捕获并置 `limited`，不中断音频。系统实际展示（通知页/控制中心是否显示歌词）取决于系统版本与实现，待设备验证。 |
| ArkUI 半模态 | `bindSheet(isShow, builder, options)` 与 `SheetOptions` 的 `height`（`SheetSize.LARGE`/`MEDIUM`/`FIT_CONTENT`）、`dragBar`、`backgroundColor`、`onDisappear` 自 API 10/11 起声明，低于 API 22 下限。用于 `Index` 的歌曲操作与队列面板、`PlayerPage` 曲目详情、`PlaylistPage` 歌单操作菜单。 | 面板通过 `onDisappear` 将拖动/关闭结果写回 `library.manager`、`player.panel`、`showInfo`、`manageId`；关闭队列面板复用 `PlayerViewModel.closePanel` 恢复歌词缓存。未改变现有 `bindMenu`（排序、播放模式、倍速、睡眠定时）。 |
| SVG 资源与图标 | 新增 `entry/src/main/resources/base/media/ic_public_more_list.svg`（24×24 三点图标），由 `Image` 加载并用 `fillColor` 跟随 `app.color.ink`。图标按钮增加 `padding(0)` 并在固定尺寸 `Stack` 中居中绘制。 | 图标资源随包内置，不访问网络；深浅色使用现有颜色资源。没有找到用户预先提供的同名 SVG 文件，本轮按“三点”描述补充资源，若后续提供官方素材可直接替换该文件。 |

本轮仅新增主机测试与构建验证；真机或模拟器上的通知页/控制中心切歌、封面与歌词展示、半模态交互及图标位置需按 [测试记录](TEST_PLAN.md) 复测。

## 智感握持

本地 MultimodalAwarenessKit 的 motion.holdingHandChanged 从 API 20 可用。PermissionDefinitions.json 中 ohos.permission.DETECT_GESTURE 为 normal、system_grant。检查 SystemCapability.MultimodalAwareness.Motion，订阅失败、双手及未握持时使用左侧展开键。不申请活动识别或网络权限。API 22 下限和目录开放条件不变。

同一握持状态经 `Index.rightHand` 传给曲库 `LibraryPage`：仅 `HoldingHandStatus.RIGHT_HAND_HELD` 时把 `#`／`A`–`Z` 标题索引条放在右侧并为列表右侧留白，其它状态（左手、双手、未握持、传感器不可用或订阅异常）保持左侧。未新增权限或高版本 API。

## 标题转写键（v10）

`TitleKey.ets` 使用 `@kit.LocalizationKit` 的 `i18n.Transliterator.getInstance()`／`transform()`，在 API 22 基线可用，不新增依赖、权限或网络访问；仅当标题含 CJK 字符时调用，先尝试 `Han-Latin`，失败则尝试 `Any-Latin`，无引擎或结果为空时回退原文折叠。所有调用在字段写入或一次性旧库回填中执行，不位于列表项渲染。宿主测试运行时不提供转换器，因此 Hypium 仅验证 ASCII 折叠与转写条件；拼音分桶在 API 26 模拟器 UI 实测。`title_key` v10 对 API 22–25 同样生效，不依赖 API 26+ 目录能力。

## 构建检查与系统能力

- API 26 编码器字段和沉浸材质采用 deviceInfo.apiAvailable('26.0.0') 分支，页面材质由 GlassModifier.applyNormalAttribute 设置，保留硬件支持、减少动态效果和省电条件。低版本继续使用实色和容器元数据。
- 音频引擎检查 Media.Core、AVPlayer、Audio.Core、Renderer、Device 及倍速枚举所属的 VideoPlayer 能力。缺少可选音频事件时跳过对应订阅。metadata/Extractor 统一检查 Media.Core 和 AVMetadataExtractor。查询错误不作为空结果提交，扫描目录失败不会被当成授权目录已清空。

## 未发布 · 播放体验、更多面板与列表修正

最低 API 22、目标 26 不变，未新增依赖或权限。本轮新增调用及限制：

| 能力 | 声明与使用 | 低版本、失败与限制 |
| --- | --- | --- |
| `AVCastPicker` 投播 | 自 `@kit.AVSessionKit` 导入 `AVCastPicker`、`AVCastPickerColorMode`、`AVCastPickerStyle`。播放页「更多」→「投播」使用 `colorMode: AUTO`、`pickerStyle: STYLE_PANEL`、`sessionType: 'audio'`，并通过 `customPicker` 绘制与其它操作项一致的行；实际设备面板由系统提供。 | 组件仅在 `canIUse('SystemCapability.Multimedia.AVSession.AVCast')` 为真时创建，否则显示不可用的说明行。未自行扫描设备或申请新权限。是否列出期望设备、双端连接与面板外观取决于设备、系统版本和投播接收端，API 26 模拟器已打开系统面板并列出本机，真机连接接收端未验证。 |
| `AVPlayer.setLoudnessGain` | `IAudioEngine.setGain?(gainDb)` 可选方法由 `Engine` 实现，调用 `player.setLoudnessGain(gainDb)`。该 API 自 API 21 起可用，高于最低 API 22；只在引擎处于 `prepared`、`playing`、`paused` 或 `completed` 状态时调用，并通过 `applyTuning` 的异步错误捕获置 `gainLimited`；`Engine.setGain` 对调用加 1.2 秒 `Promise.race` 超时，`transition` 不等待该调用就启动 `play()`，系统 Promise 不返回时不阻塞加载或命令队列。 | 界面增益限制 -12..+12 dB、0.5 dB 步进；叠加均衡平均值后仍在系统可接受范围内。系统不支持该音源、调用抛错时保留本机设置并置 `gainLimited` 提示。`AVPlayer` 的音频默认 usage 为 MUSIC；未验证全部容器/设备是否实际改变响度。当前 SDK 没有面向 `AVPlayer` 的通用逐频段均衡器，本地频段只折算为平均响度增益，不是真实多段 DSP。 |
| 自定义定时 | 沿用 ArkTS `setInterval`、`clearInterval` 与截止时间，无新系统接口。`parseTimerMinutes` 仅接受 1–1440 的十进制整数分钟；`Playback.timer` 以秒计数并限制到 86400。 | 到期后默认暂停；开启播完当前曲时仅在播放/加载中等待当前曲 `completed`，不在归零时暂停，也不自动下一首。手动切歌、关闭开关、取消或销毁会清除待完成状态；进程结束后不恢复。台架单测只验证输入解析、秒数裁剪和基本策略，未在设备上验证长时倒计时后台冻结后的精度与真实结束切歌行为。 |
| `bindSheet` 与键盘避让 | 歌曲操作与定时输入用 `SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE`；歌单新建／编辑表单改用 `SheetKeyboardAvoidMode.RESIZE_ONLY`。普通非 fit 面板使用 `SheetSize.MEDIUM`，并由 `applySheetMaterial` 固定为 `[SheetSize.MEDIUM]`；`FIT_CONTENT` 留给内容较少的歌单重命名/删除菜单；`LARGE` 兼容分支保留 `[LARGE, MEDIUM]`，当前无调用者。 | 面板仍按 `onDisappear` 复位。歌单表单固定头部与底部操作栏，中部 `Scroll` 承载输入和长字体内容；模拟器实测 `RESIZE_ONLY` 把面板压到键盘上方，取消／新建完整可见，原先的 `TRANSLATE_AND_RESIZE` 会把按钮留在键盘下。OSD 不同高度、横屏、分屏、1.3 倍字体和深色仍需复测。 |
| 系统符号与图标 | 播放页「更多」入口复用本地 `ic_public_more_list` SVG 三点（系统 `sys.symbol.more` 在模拟器呈四格造型）；子页使用 `info_circle`、`slider_vertical_3`、`speaker_wave_3`、`cast_smartscreen` 等系统库符号；既有用户 SVG 保留用于歌曲操作列表入口。 | 系统符号的最终外观随系统版本/主题变化；未验证全部符号在 API 22 设备、1.3× 字体、六组窗口尺寸下的对齐。 |
| 歌词解除标记与 v7 | 新表 `lyric_unlinked(audio TEXT PRIMARY KEY)` 由 Schema v7 创建，Store 顺序迁移；`LyricsStore.unlinked/detach/choose` 用参数绑定 SQL 读写，没有格式转换或新权限。 | 解除会优先于手动 LRC、内嵌与目录同名匹配；重新选择 LRC 后恢复绑定。`tests/schema.mjs` 已覆盖表迁移、重复主键与删除，设备 RDB 上的解除、重新绑定、旧快照迁移与回滚仍需实测。 |

### 本轮构建与验证

- `assembleHap`：使用内置 HarmonyOS 26.0.0 SDK / Hvigor 6.26.4，`hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon` 成功（8 s 699 ms），编译输出无 ERROR/WARN；生成签名与未签名 HAP，`pack.info` 仍为 versionName 0.5.0、versionCode 5、兼容 API 22、目标 26。
- `test`：同一环境下 Hypium 49 项通过、0 失败、0 错误、0 忽略（新增 `SwipeMotion` 3、`Tuning` 4、`TimerInput` 2；既有 `DockScroll` 期望已按翻转方向更新）；`tests/schema.mjs` 在 100–30000 行五档均 PASS。HTML 报告位于构建产物 `entry/.test/default/outputs/test/reports/index.html`，结果文本为 `entry/.test/default/intermediates/test/coverage_data/test_result.txt`。
- 未验证项目：API 22 及 API 26 真机/模拟器上的投播面板与连接、实际响度变化、均衡折算听感、软键盘遮挡、设备端 `SheetSize.MEDIUM` 高度与拖动、真实滚动手势方向与触感、文字平移动画视觉、封面过渡和装饰布局、投播/系统媒体在后台、来电、切歌等场景的表现。以上均不能由主机单测或构建成功代替签收。

后续在 API 26 Pura 90 Pro 模拟器使用 48 首合成素材的独立测试包复核：下滑收起／上滑展开、折叠后的玻璃导航按钮、三点「更多」半屏面板四项、均衡低音预设数值改变、增益受限提示、系统投播面板列出本机、定时 25 分钟＋播完当前开关后倒计时显示、歌词关联菜单的状态、歌单表单键盘弹出时取消／新建可见。模拟器上 `setLoudnessGain` 不返回，最终以 1.2 秒超时提示受限且不阻塞播放。实际响度改变、投播连接、归零后自然播完、实际歌词绑定再解除、深色、1.3 倍字体、六组窗口尺寸与真机兼容性仍未验证，详见 [测试计划](TEST_PLAN.md)。

## 未发布 · 分享和系统媒体控制

HarmonyOS ShareKit 在 SystemCapability.Collaboration.SystemShare 存在时展示入口，以 general.audio 交给系统面板。未新增权限或第三方解码库。AVSession 使用 setLoopMode、toggleFavorite、loopMode、isFavorite，API 26 且具备 AVSession.Core 时额外调用 setSupportedLoopModes；低版本保留回调和状态推送。应用列表循环和单曲循环分别映射系统值 2 和 1。系统是否在实况窗显示这些按钮仍需设备确认。

API 26 独立包通过 getController / sendControlCommand 回环，单曲循环与红心均正确回读。已在本地模拟器打开华为系统分享面板，未选择接收方。仅测试包为合成文件使用私有绝对路径，分享入口会将路径转为文件 URI；用户已授权的 URI 保持原样。

应用显示模式使用 AbilityKit 的 ApplicationContext.setColorMode（API 11）及 ConfigurationConstant.ColorMode（API 9），自动对应 COLOR_MODE_NOT_SET。无需新增权限。

歌单更多与编辑图标使用随包 SVG。光感沿用 glassEnabled 与普通底色回退。TXT 与 M3U8 共用 DocumentViewPicker.save，无新增权限或高版本调用。

歌单自定义封面调用 MediaLibraryKit 的 PhotoViewPicker.select，仅请求一张图片，使用临时授权只读打开，ImageKit 限尺寸解码、裁剪与 JPEG 编码。无需全库读取权限。歌曲管理使用 ArkUI List 内 ForEach.onMove 的单参数版本（API 12 起），保持 API 22 下限。
