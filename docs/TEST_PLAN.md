## 未发布 · 多选、歌单和投播

- 本轮未运行自动化测试。待在六组窗口、深浅色和放大字体下验证以下项目。
- 曲库、歌单、成员、队列、时刻、手账本分别从已选和未选起滑，覆盖跨行、回划、停留上下边缘、取消、松手、分页、非勾选区域普通滚动及原有拖动排序。
- 单曲、批量歌曲、重复队列项分别创建并添加。检查空名称、取消、重复点击、失败回滚和空歌单列表。
- 核对手账下拉菜单各项行高和滚动、列表底部余量、三个页面切换动画与省电降级。
- 核对本机、耳机、外部投播目标、切换和断开时的名称，检查长名称截断和系统未提供名称时的回退。

## 手账双分栏与多选

以下项目待验证，旧版结果不代表本轮。

- 对照歌单页与统计页检查「手账」标题、分栏点按和滑动、大字体、明暗色及六组窗口尺寸。
- 检查手账页各尺寸半屏编辑和键盘避让。核对两栏空列表、满 50 条、跨页与筛选后的居中总数，滑到底时总数可见，滚动途中内容透过底部两栏。
- 检查分栏、保存提示和添加至手账本的进退动画、返回键光感与省电或减少动态效果时的降级。
- 检查播放页两处半屏入口、码率行提示与超时恢复、连续打星精准撤销、提示条无形变且光效不跟手。其他页面不应提供撤销星标。
- 核对单条菜单仅含编辑、添加至手账本和删除。检查标题左侧下拉选色、清空颜色不影响心情、底部通栏保存。
- 检查曲名、标题、笔记和手账本名称搜索。分别组合全部、未标注、具体颜色和心情，核对分页与全选范围。清除两项后搜索与手账本范围应保留。检查右上角新建手账本。
- 检查单条与多条删除的取消和确认、关闭后丢弃未保存输入。旧标签和关联不应出现在界面。
- 通过独立测试包检查搜索后跨页全选、手账本多选、批量收录和移出、删除手账本后时刻保留。确认本曲面板不会选中或删除其他曲目的记录。
- 回归脚本已调整，尚未执行。涉及备份覆盖的场景仅使用全新独立测试包。

## 历史验证 · 手账独立页（双分栏调整前）

- 主机按 README 执行。Hypium 结果文件中 85 条 Success。schema.mjs 验证 v18 原色索引 0 迁入 v19、约束与万条分页。journal.mjs 验证颜色与表情四种组合、同毫秒撤销、切歌迟到写入、草稿冲突与本曲过滤。contrast.mjs 主题模型结果为浅色 11.03、深色 11.35。
- 用 BuildViewportProbe.ps1 指定全新 Suffix 和 -DarkLarge 或 -EnglishLight，安装并启动对应独立包，再用同一 Suffix 运行 JournalSmoke.ps1。仅使用测试包内的合成曲目。验证本曲不显示另一首的笔记、全库关联和跨曲回听、切歌后恢复草稿。英文浅色 1.5 倍下完整脚本通过，覆盖连点两次后只撤销最近一条、快捷编辑、清除颜色后保留表情。连续写入曾复用上一条的提示回调，现按新记录 ID 重建操作按钮。
- 本机 API 26 模拟器已在简中暗色 1.3 倍、英文浅色 1.5 倍下检查窗口切换与手账节点，含 280×280、360×800、480×800、720×780、800×360、1200×800 vp。英文大字体实际画面发现标题折行与导航截字后已调整并复查。窗口测试以节点为准，未逐像素验收全部尺寸。
- 在新的简中独立包执行 ViewportSmoke.ps1 -Maintenance -JournalBackup，验证元数据、两轮扫描、收藏与星标随整库恢复。仅在独立包测试覆盖恢复。未对个人曲库执行此操作。
- 应用 HAP 使用 entry、phone/tablet、API 22–26、0.7.0（10）。本机现有构建环境输出 signed 与 unsigned 两个 HAP，核对了 unsigned 包中的 pack.info，未修改签名配置。应用编译保留 CoverViewer 的 WRITE_IMAGEVIDEO 提示。探针强制语言、字体或主题的 EntryAbility 代码另有异常处理提示。
- 待设备验证 API 22–25、真机沉浸材质与省电降级、系统读屏、真实旧版外部备份和后台切歌。主机 SQLite 与模拟器不能覆盖这些条件。

## 0.7.0（10）星光手账

### 主机回归

按 README 设置 DevEco 环境后执行 ohpm install、模块 test、node tests/schema.mjs、node tests/journal.mjs、node tests/contrast.mjs 和模块 assembleHap。按 test_result.txt 的 result 行计数。四阶段分别为 81、81、83、84 Success，均无失败。每阶段运行 SQL、对比度与 HAP 构建。首次构建提示两个圆点 fill 兼容告警，改圆角背景后消除。最终应用构建仅保留 CoverViewer.ets 的 WRITE_IMAGEVIDEO 提示。pack.info 中应用为 com.aetherwish.starlight，版本 0.7.0（10），entry 模块支持 phone、tablet，API 22–26。使用本机既有构建环境，未改签名配置。

- SQL 覆盖新库、逐版升级、分类关系去重、删除分类保留时刻、双向关联约束、重复曲目队列选择及一万条模拟标记。一次主机内存 SQLite 末页搜索、注入字符串和索引计划断言合计约 1.9 ms，不代表设备 RDB 性能。
- journal.mjs 从生产源码载入命令与草稿逻辑，以替身验证连续点击、迟到结果、失效目标、提前回听、切歌后保存和连续 1000 次进度更新不触发查询。另通过 SQLite 适配器执行 JournalRepository 实际 SQL，验证新增、修改、删除、字面量搜索、分组、双向关联与软移除。不能替代真实解码器测试。
- 对比度脚本浅色 11.03、深色 11.35，覆盖原脚本中的主题模型，未测所有手账控件、沉浸材质或自定义颜色。Node 对 SQLite 和类型剥离输出实验性提示。

### 独立模拟器测试

仅使用本机 HDC 回环地址。每次选择未用过的后缀，测试包内自动生成 48 首静音合成素材。先确认包不存在，再构建、安装、启动。维护与手账各用一个全新包。示例为简中深色大字体。

```powershell
$target = '127.0.0.1:5555'
$suffix = 'journalcheck01'
$bundle = 'com.aetherwish.starlight.viewportprobe' + $suffix
hdc -t $target shell bm dump -n $bundle
./tests/BuildViewportProbe.ps1 -DarkLarge -FontScale 1.5 -Suffix $suffix
hdc -t $target install entry/build/viewport-probe/entry/build/default/outputs/default/entry-default-unsigned.hap
hdc -t $target shell aa start -a EntryAbility -b $bundle
./tests/JournalSmoke.ps1 -Target $target -Suffix $suffix
```

另用 -EnglishLight -FontScale 2 构建英文浅色。维护包使用简中 -DarkLarge 和 ./tests/ViewportSmoke.ps1 -Maintenance -Suffix $suffix。附加 -JournalBackup 在备份前创建时刻，备份后撤销，确认恢复后检查原时刻。测试程序不调用系统文件选择器，使用独立包的内部快照。

模拟器 API 26，简中暗色 1.3、1.5 倍字体下，JournalSmoke 检查两首曲目的星标、建立关联、跨曲目回听、工作台切换、切歌与缩窗时保留草稿、保存后查询。依次经过 374×827、440×744、440×707、326×326、711×798、939×664、740×359、374×827、280×280、360×800、480×800、720×780、800×360、1200×800 vp。检查布局节点和行为，未逐像素验收。另在 1.3 倍独立包重启后查到笔记，点本曲记录回听。维护脚本通过编辑、两轮扫描、备份与收藏恢复。另在全新独立包运行 -Maintenance -JournalBackup，确认备份后撤销的时刻随整库恢复重新出现。未实测含多手账本、标签和关联的旧版本外部文件恢复。

英文浅色 2 倍字号下，首轮脚本因目标行在屏幕下方停止。检查实时节点并滚动后分段完成关联、回听、所有窗口切换、草稿及保存验证。已在脚本中补入滚动，未在英文环境从头重跑修改后的整套脚本。独立探针构建另有未签名和测试用 EntryAbility 配置调用异常处理提示。

待验证真实折叠和多窗口、API 22–25、真实录音格式与定位误差、后台 AVSession、授权撤销、预载与淡入淡出组合、定时停止、歌词偏移、分类管理全流程、读屏、减少动态效果、自定义主题及长列表滚动锚点。未在个人曲库执行恢复。

## 0.6.3（9）回归

- 本地模拟器暗色、1.3 倍字号下，独立包 `ViewportSmoke.ps1 -Maintenance` 通过元数据编辑、两次增量扫描、备份及收藏恢复。常规脚本通过艺人和专辑顶部返回、专辑内从距左侧 24 vp 处右滑后封面区域位置不变、系统 Back 回到专辑列表。未测量首帧耗时。
- 374×827 → 440×744 → 440×707 → 326×326 → 711×798 → 939×664 → 740×359 → 374×827 全程首行保持第 8 首，播放从 0:03 推进到 0:23，队列打开和关闭正常。

- Hypium 78/78，失败、异常、忽略均为 0。新增系统播控与队列共用的模式轮换测试。数据库脚本 6 项通过，明暗对比度分别为 11.03、11.35。
- HAP 构建成功，`pack.info` 确认 0.6.3（9）、最低 API 22、目标 26、Release、phone/tablet。正式模块编译有 1 条图库写入权限静态告警，保存依赖系统 SaveButton 的单次授权，未在清单中申请图库写权限。
- 模拟器使用 `BuildViewportProbe.ps1 -DarkLarge` 和独立包名。维护测试只在生成的测试副本内将分享、文件选择替换为包内备份路径，恢复校验只允许本包生成的 48 个测试音频路径。正式包的文档和媒体 URI 校验、系统分享与选择器不在此次维护测试覆盖范围内。
- 真机待验收：从不同列表位置进入专辑，确认顶部按钮和系统返回均立即开始转场。连续进入和退出、转场中旋转、无封面、缓存失效、减少动态效果与省电模式下检查无残影。检查歌单、收藏、艺人、文件夹的系统边缘返回与取消。

### 播放面板手工验收（待执行）

- 在封面页和歌词页横拖进度条，再明显上移或下移后松手。确认只改变进度，下一次从进度条外起手仍能正常切页或返回。
- 在系统播控连续点击模式按钮，核对顺序播放 → 列表循环 → 单曲循环 → 随机播放 → 顺序播放。检查队列、模式菜单和系统图标同步，原速显示“倍速”或“Speed”，其他档位显示数值。
- 长按测试曲目封面，切歌后保存，核对图库 PNG 与预览一致。检查取消授权、无封面、关闭大图、横滑切歌。覆盖中英文、暗色、大字体和六组窗口尺寸。

## 未发布 · 发布前自动化、告警与隐私清理（2026-12-24）

### DevEco Studio 26.0.1 复验

- 环境：DevEco Studio 26.0.1.450、内置 HarmonyOS 26.0.1 Release SDK（API 26，26.0.1.130）、Hvigor／插件 6.26.22、OHPM 26.0.1.220、Node 24.14.1。已重新核对 `openharmony/ets/kits`、对应 `ets/api` 声明与 `PermissionDefinitions.json`，最低 API 22、目标 26 未变。
- 清除 26.0.0 的 `.hvigor`、`entry/.test`、`entry/build` 后执行新版 `ohpm install`；`@ohos/hypium` 仍锁定 1.0.30，integrity 与来源未变，新 OHPM 仅补充 `addonSdk: false`。新版 Hvigor 首次写入用户级项目缓存受沙箱限制，授权重跑后完成。
- `hvigorw ... test --no-daemon --rerun`：21 个任务全部实际执行，`UnitTestArkTS` **0 WARN／0 ERROR**，结果文件为 `Tests run: 77, Failure: 0, Error: 0, Pass: 77, Ignore: 0`。
- `hvigorw ... assembleHap --no-daemon --rerun`：`CompileArkTS`、`PackageHap`、`PackingCheck` 实际执行，ArkTS **0 WARN／0 ERROR**，`BUILD SUCCESSFUL`。唯一警告仍是预期的 `No signingConfig found for product default`；未签名 HAP 为 3,066,527 字节，`pack.info` 为 0.6.2（code 8）、compatible 22、target 26、Release、phone/tablet。
- Node 24.14.1：`tests/schema.mjs` 的 import/reimport 与 100／1000／5000／10000／30000 六项全部 PASS；`tests/contrast.mjs` 为 base 11.03、dark 11.35。`hdc list targets` 返回 `[Empty]`，仍无可用设备。

### DevEco Studio 26.0.0 初始清理

- 环境：DevEco Studio 内置 HarmonyOS 26.0.0 Release SDK（API 26，26.0.0.105）、Hvigor 6.26.4、Node 24；先删除旧的 `.hvigor`、`entry/.test`、`entry/build` 与历史根日志，再执行 `--rerun`，避免增量缓存掩盖告警。
- 初始强制重跑：Hypium 编译 27 条告警、HAP 编译 38 条告警（其中 27 条与 Hypium 重叠），集中在 `Store.checkSnapshot/schema`、`LocalFile` 文件与分享路径、Toast 调用和握持能力的 `@syscap` 检查；清缓存后的完整 `CompileArkTS` 另发现 `PlayerPage` 横竖屏歌词按钮重复 ID 1 条。全部 39 条已按 SDK 声明修正，没有关闭检查或降低 API 级别。
- 最终 `hvigorw --mode module -p module=entry@default -p product=default test --no-daemon --rerun`：21 个任务全部实际执行，`UnitTestArkTS` **0 WARN／0 ERROR**，结果文件为 `Tests run: 77, Failure: 0, Error: 0, Pass: 77, Ignore: 0`。
- 最终 `hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon --rerun`：`CompileArkTS`、`PackageHap`、`PackingCheck` 实际执行，ArkTS **0 WARN／0 ERROR**，`BUILD SUCCESSFUL`。唯一警告是移除仓库签名材料后的预期打包提示 `No signingConfig found for product default`；仅生成 `entry-default-unsigned.hap`（3,060,593 字节）。`pack.info` 为 `com.aetherwish.starlight` 0.6.2（code 8），compatible 22、target 26、Release、phone/tablet。
- `node tests/schema.mjs`：import/reimport 与 100／1000／5000／10000／30000 六项全部 PASS；Node 24 对内置 SQLite 与 TypeScript 类型擦除给出两条运行时 `ExperimentalWarning`，不是应用编译告警。`node tests/contrast.mjs`：base 11.03、dark 11.35。
- 隐私核验：删除 `build-profile.json5` 的签名配置；扩大 `.gitignore`；清理文档中的本地媒体路径、曲名／艺人与歌词摘录；清理旧构建／测试缓存和根日志；核对拟纳入 Git 的图标二进制仅为 1024×1024 RGB PNG（`IHDR/IDAT/IEND`，无文本／元数据块），应用图标与 AppGallery 素材 SHA-256 相同。

### 未执行／待验收

- `hdc list targets` 返回空列表，本轮未运行 `ViewportSmoke.ps1`、`FeatureSmoke.ps1`、`PlaybackSmoke.ps1`、`PlaylistSmoke.ps1` 或 `QueueDragSmoke.ps1`，也未覆盖 API 22–25 真机、暗色、1.3 倍字体、六组窗口及真实文件授权。
- 仓库不含发布签名材料，本轮未生成签名发布包、未上传 AppGallery；上架前仍需在本地或 CI 配置发布签名并完成商店预检。

## 0.6.2 主题色输入与外观卡片调整

- 按要求未运行 Hypium、schema.mjs、contrast.mjs、设备或任何自动化测试。仅执行 HAP 构建：`assembleHap` 成功，38 行既有 ArkTS 告警、0 ERROR；`pack.info` 为 `com.aetherwish.starlight` 0.6.2（8）、compatible 22、target 26、Release、phone/tablet；未签名 HAP 为 3,057,276 字节。
- 待人工复核：外观卡片顺序显示模式→界面旋转→智感握姿，材质卡片不再出现粉／红强调边与柔光；主题色卡片在预设选中时隐藏 HEX 输入，点击预设右侧 `customPalette` 后出现；输入合法／非法 HEX、应用后全局强调色及自定义按钮颜色更新；开启封面配色时输入隐藏，切回自定义色后重新显示；重新进入设置页和深浅色／放大字体／紧凑窗口下布局正常。

## 设置与歌单卡片光效

- 待设备复核：在支持沉浸材质的 API 26 设备上，按住并滑过设置页操作卡片及歌单页「卡片样式」的自建歌单卡片，确认触点高光与按压形变均已关闭，沉浸材质仍生效，点击可触发原操作。核对深浅色、1.3 倍字体、六组窗口及 API 22–25／省电／减少动态效果下的实色回退。本次按要求跳过测试。
- HAP 构建受本地权限限制中断：项目构建无法访问 ArkTS 中间输出目录，独立构建无法启动资源编译工具。本次没有生成可核验的 HAP。

## 0.6.1 关于页页脚与版本

- 版本源 `AppScope/app.json5` 为 0.6.1（7）。`assembleHap` 成功，日志 38 行既有 ArkTS 告警、0 ERROR；`pack.info` 为 `com.aetherwish.starlight` 0.6.1（7）、compatible 22、target 26、Release、phone/tablet；未签名 HAP 为 3,050,459 字节。Hypium 77/77，失败、错误、忽略为 0，日志 27 行既有告警、0 ERROR；新增 `bottomChromeClearance` 覆盖普通／紧凑、展开／折叠、详情、并排与全屏播放器九种组合。
- 设置页不再渲染盾牌图标和 `privacy_note`；关于页在滚动列表外新增固定底部页脚，使用 `checkmark_shield` 与同一 `privacy_note` 资源，水平居中、文字居中对齐并允许在窄窗与 1.3 倍字体下换行。该调整未新增 API、权限、依赖或资源键。
- 待实机复核：普通／紧凑／横屏窗口及 1.3 倍字体下页脚不挤压顶部栏与许可证列表，深浅色、自定义主题色和较长英文说明均完整居中；系统返回及玻璃返回按钮行为不变。
- 底部遮罩修复后待实机复核：API 26 支持沉浸材质的设备上，曲库、歌单首页与详情、统计、设置应能在展开导航和迷你播放条后看到被模糊／着色的列表行；滚动到底部检查最后一行、页脚、分页按钮、定位按钮及成员管理行均能完整移到控件上方。再检查折叠态、并排布局左侧导航、全屏播放页、深浅色、1.3 倍字体、六组窗口以及 API 22–25／省电／减少动态效果时的实色回退与点击滑动。
- 光随指动待实机复核：API 26 支持沉浸材质的设备上分别按住并沿迷你播放条、展开导航、折叠圆形导航按钮滑动，确认系统高光随触点移动、按压形变不被子按钮吞掉、白色高光在深浅色和封面着色背景上均可辨认；同时检查播放条进出全屏播放页的 320 ms 内封面飞行不被圆角裁断、转场结束后材质重新按圆角裁切。系统不提供可编程光斑位置或强度，实际表现受机型算力与系统版本影响；API 22–25、省电和减少动态效果仍沿用实色或静态降级。
- 索引与设置卡片待实机复核：普通／紧凑窗口滚动后显示 `#`／A–Z，参与高度计算后所有键仍可见，条带底部不压低到播放条或导航后，左右手位置、点击与拖动槽位仍正确；设置页合并卡片在显示模式菜单、握持开关和界面旋转菜单间切换正常，API 26 强调色描边与同色柔光在深浅色和自定义主题下清晰，低版本／减少动态效果／省电时回退实色细边框。

## 0.6.0 列表与封面缓存

- Hypium 76/76，失败、错误、忽略均为 0。新增测试覆盖分组详情与父页隔离、页码、排序方向、搜索词、空页、歌单槽位替换及清空。schema.mjs 通过至 30000 首，contrast.mjs 浅色 11.03、暗色 11.35。简英资源各 400 项，键一致。
- assembleHap 成功，pack.info 为 0.6.0（6），API 22–26，phone/tablet。测试和打包分别有 27、38 行告警，涉及异常处理、握持能力和歌词组件 ID 重复。ohpm 安装成功，IDE TraceLogData 写入受限。
- HDC 未列出设备。待在独立测试包检查六组窗口、暗色、放大字体、返回动画及滚动位置。专辑翻至第二页后进入详情，分别用返回键和边缘滑动退出，确认原页封面和排序。进入收藏和自建歌单后退出，确认卡片、双列封面与收藏轮播不重置。再编辑歌曲、换封面、增删成员或扫描，核对数量和内容更新。未执行 ViewportSmoke.ps1 -Maintenance，覆盖恢复仅限干净独立测试包。

## 详情返回转场与底部材质裁形（本轮）

- 主机侧：`hvigorw ... test` 运行 Hypium **76/76**，失败、错误、忽略均为 0，日志 27 行 ArkTS 告警、0 ERROR；`hvigorw ... assembleHap` 成功，日志 38 行 ArkTS 告警、0 ERROR，`pack.info` 保持 0.6.0（6）、compatible 22、target 26、Release、phone/tablet，未签名 HAP 为 3,027,070 字节。`node tests/schema.mjs` 通过 100／1000／5000／10000／30000 五档，`node tests/contrast.mjs` 为 base 11.03、dark 11.35。告警均沿用既有可抛异常、握持能力及 SDK 能力提示，本轮新增代码没有新增告警类型。
- 实机反馈后已修复导航胶囊高度：玻璃 `Stack` 明确限制为 64／56 vp，背景层仍为 100% 只表示填充该固定高度。修订后的 HAP 已重新构建，修复后的实机截图仍待安装确认。
- 空歌单详情的头部封面改为与歌单首页同款的纯色圆角占位与系统歌单图标；待实机确认普通／紧凑窗口下图标比例、说明文字位置和深浅色主题，以及创建后首曲加入时从占位切换到真实封面的过程。
- `hdc list targets` 未列出设备，本轮未安装到模拟器或真机。以下项目均待设备复核：
  - 自建歌单卡片／双列封面、无自选封面、自选封面进入后分别用顶部返回、系统返回键与左缘滑动退出，核对封面、标题、描述和整页淡出的相对时序；收藏详情确认普通过渡。
  - 专辑详情分别翻页、排序、长标题后返回，确认父列表页码／滚动位置保留、落点为原专辑行、父项只在飞行期间隐藏且没有闪回；系统返回键和旋转中断无残留快照。
  - API 26 支持沉浸材质的设备核对展开底栏、折叠迷你条与圆形导航按钮，在浅色／暗色、六组窗口、1.3 倍字体下确认不再出现方形材质底，按压光效与进度线圆角完整；API 22–25、省电、减少动态效果及不支持设备确认实色回退且无动画闪屏。

## 专辑和自建歌单详情转场修正

本轮只做编译和包信息检查，未运行自动化或设备验证。下方模拟器记录对应旧实现。待检查滚动后点选专辑、歌单卡片和双列封面，核对起点、长标题、空歌单、自选封面、缩放窗口下的落点，确认提前返回、触摸滚动、旋转时没有残留。另需检查六组窗口、暗色、字体放大、减少动态效果及省电模式。

## 浮动索引与队列插入预览

本轮仅执行 HAP 构建并核对 pack.info，未运行自动化和设备测试。下方旧版拖动记录仅适用于当时的实现。

- 核对标题升序时滚动浮现索引、按住不隐藏、松手或停滚 1.5 秒后消失，左右手布局均不改变列表宽度。检查跨页跳转与搜索、排序切换。
- 检查普通行左对齐及当前项无底色三角。拖动时只有插入线变位，验证上移、下移、首尾、边缘滚动、取消、重复曲目、随机模式原队列和第二页。检查多选及随机顺序下不重排，减少动态效果时无起止动画。

## 迷你条、详情转场与队列拖动

API 26 本地模拟器使用独立 viewportprobedrag1224b，48 条静音样本。构建 tests/BuildViewportProbe.ps1 -QueueDrag -Suffix drag1224b，安装独立包后在初始窗口运行 tests/QueueDragSmoke.ps1 -Suffix drag1224b。脚本按节点位置拖动，模拟器仅识别长按且顺序未变时最多重试两次。

- 实测首行移到第四行，前四项由 1/2/3/4 变为 2/3/4/1，四行 hashcode 跟随各自样本保留，关闭再打开顺序一致。另手动模拟向上拖动。未逐帧测闪烁。
- 374×827 下实测进入专辑、自建歌单卡片和返回，截图确认详情封面居中、迷你条进度线在圆角内。轮换 374×827、440×744、440×707、326×326、711×798、939×664 检查迷你条节点，711×798 并排布局无迷你条。未逐窗复测拖动或转场，未实测双列、自选封面、深色、放大字体、省电、减少动态效果及真机。本轮未运行维护恢复。
- Hypium 74/74，含重复曲目和第二页来回拖动。HAP 构建成功，pack.info 22/26，末次两份日志分别有 27、38 行告警，涉及异常处理和设备能力。

## 专辑归属与播放页转场

主机通过 tests/schema.mjs（含 v15 迁移、合作曲先导入、显式专辑艺人保护，规模至 30000）、tests/contrast.mjs（base 11.03、dark 11.35）。Hypium 73/73，HAP 构建成功，pack.info 最低 22、目标 26。末次测试和构建日志分别有 27、38 行告警，含异常处理和握持能力提示。

HDC 未列出设备，以下未实测。

- 独立测试包先导入双人署名第 12 曲，再导入同名专辑其他独唱曲。核对专辑总数、详情、艺人分组与队列顺序。旧库增量扫描后核对显式标签与手动编辑。只在干净的独立测试包运行 tests/ViewportSmoke.ps1 -Maintenance。
- 从歌单、随机队列进入「更多」，检查「歌曲信息」下方的「查看所属专辑」及英文文案、同名专辑区分、返回与播放连续性。
- 六组窗口、暗色、放大字体、减少动态效果及省电模式下，核对迷你条与详情、播放页双向切换，检查快速返回、横滑切歌和冷缓存大图。测量实际帧率及预载耗时。

## 歌单分享与导入 · 待实机验证

本轮按要求未运行 Hypium、HAP 构建、自动化或设备验证。新增的歌单文本往返和旧版兼容用例尚未执行。

- 分别分享 TXT、M3U8，检查接收端可读、中文名称、无音频副本、取消和分享能力缺失时的表现。验证超 200 首的歌单、旧文件、重复项、部分或全部未匹配、超 16 MiB 以及取消选择。使用独立测试素材。
- 六组窗口、深浅色及放大字体下，检查歌单与收藏状态栏、单人直达、合作艺人选择与切歌时关闭列表，核对播放器不中断。
- 横竖屏下滚动至首尾歌词，核对多行译文、字号切换、行时间、点按跳转、自动跟随和偏移菜单图标。
- 关于页检查进入、系统返回与光感按钮返回、减少动态效果、设置滚动位置保留。连续点击图标五次应出现一次提示，停顿超过 800 ms 后重新计数。

## 播放来源与列表编辑 · 本轮待实机验证

按要求未执行 Hypium、schema.mjs、HAP 构建、设备自动化及实机操作。以下各项均待验证。

- 同一曲目由曲库、两个同名歌单和手动插队分别播放，检查来源跳转、切歌、预载、暂停续播、重启和排行。检查 v13 升级后旧记录不归入歌单。
- 验证合作艺人分别计数，跨年周归属 ISO 周年，切换历史日、周、月、年。核对非当前单曲的播放次数。
- 队列超过 40 项、歌单和曲库超过 50 首时验证翻页全选、取消、拖动、侧滑跨页和整单逆序。随机顺序禁用拖动，保留当前播放器与下一首标记。
- 长按歌曲验证收藏和歌单仅移出所在集合。检查卡片及双列搜索、软键盘避让、宽高图片拖动缩放、重置和保存。
- 六组窗口、暗色与放大字体下检查横屏歌词菜单、封面流光、减少动态效果、关于页返回和浏览器链接。

## 曲库面板、缩略图与滑动多选

本轮仅编译 assembleHap，最终无编译告警。未运行全套自动化或设备测试。待核对遮罩关闭一次、冷启动已授权单文件与目录的封面、失效授权占位、勾选区正反向滑动与列表滚动分区。

## 曲库长按与多选

- 正式模块 Hypium 71/71，失败、错误、忽略均为 0。test 和 assembleHap 无编译告警或错误。pack.info 为 0.5.0（5）、API 22–26、phone/tablet。简中与英文各 361 项，键一致。ohpm 安装成功，写入 IDE TraceLogData 目录受沙箱限制。暗色大字体独立包有测试注入和未签名告警。
- 主机运行 node tests/schema.mjs，100、1000、5000、10000、30000 条数据均通过。新增从第一页、第二页和末页反序提供 ID，核对所选队列仍按浏览顺序生成，并拒绝非法 ID。node tests/contrast.mjs 结果为 11.03 和 11.35。
- 模拟器仅用独立包。tests/BuildViewportProbe.ps1 -Suffix songs43 构建后全新安装，对应 tests/ViewportSmoke.ps1 -Suffix songs43 -SongActions 通过。反向勾选第 4、2 首后，立即播放从第 2 首开始，队列共 2 项。艺人详情插播两项后共 4 项，专辑详情追加两项后共 6 项。多选面板无收藏与编辑。
- 暗色 1.3 倍字体的 songs41 合成歌单探针上，实测单曲长按打开操作、移除取消、批量加歌单和确认移除。移除后列表排除所选曲目，队列仍保留原 4 项。窗口在 374×827、440×744、440×707、326×326、711×798、939×664、740×359 间切换时，选择数量和操作入口均保留。
- 干净的 songsm42 独立测试包执行 tests/ViewportSmoke.ps1 -Suffix songsm42 -Maintenance，使用歌曲节点实时边界长按进入信息编辑，两轮增量扫描、备份、取消收藏及恢复回读通过。重跑请使用新的独立后缀。
- 未完成界面跨页勾选与长标题滚动的实测。tests/BuildViewportProbe.ps1 -SongGroups -DarkLarge 可生成 64 首歌曲与超长艺人名的探针。未验证真机、低版本、英文布局、支持目录授权设备的文件夹详情，以及普通歌单详情改用长按后的操作。未修改真机应用。

## 歌单与自定义封面 · RDB v13

- 正式模块 Hypium 71/71（0 失败、错误或忽略），含移动选中块、导出字段、方形裁剪边界及拖动位置。node tests/schema.mjs 验证迁移、封面字段、显示顺序、成员 ID 和五档数据集，node tests/contrast.mjs 通过。HAP 构建无编译告警，pack.info 为 compatible 22、target 26。沙箱下 ohpm 安装成功但写 DevEco TraceLogData 目录出现 EPERM 告警。独立探针无签名，暗色大字体注入有测试专用告警。
- 只在本地模拟器使用新后缀的独立包，构建和运行传相同的 -Suffix。使用 tests/BuildViewportProbe.ps1 -Suffix maint27 后全新安装对应未签名包，再执行 tests/ViewportSmoke.ps1 -Suffix maint27 -Maintenance。验证 48 首合成曲目中的标签编辑、两次增量扫描、备份、取消收藏、恢复和收藏回读。通过。
- tests/BuildViewportProbe.ps1 -Playlists -DarkLarge -Suffix final28 在测试包内预置 3 个歌单，合成 960×640 测试图，仅在测试包中替代系统图片选择结果。启动该独立包后使用 tests/PlaylistSmoke.ps1 -Suffix final28。完整脚本已通过。已清理本轮新建的五个探针包，保留原有独立测试包。请给新一轮测试使用尚未安装的后缀。
- 分项实测四点菜单、收藏数、双列封面、进入详情、编辑入口、方形封面保存与再次进入、TXT 与 M3U8 菜单；勾选第 2、3 首长按拖动后顺序为 1、4、5、6、2、3。暗色 1.3 倍字号下管理页 UI 树覆盖 374×827、440×744、440×707、326×326、711×798、939×664、740×359。
- 待实测真实照片选择、取消和授权失效、旋转照片与超大图、裁剪滑块视觉对齐、重置封面、不同专辑轮播过渡、样式冷启动、搜索与删除确认、跨页边界、保存文件及第三方播放、含自定义封面的跨版本恢复。未做每个界面的逐像素检查、API 22 真机和折叠屏实测。

## 音乐导入写入回归

- tests/schema.mjs 直接执行 Schema.UPSERT_TRACK。修复前 SQLite 在 prepare 阶段报 13 values for 12 columns。修复后首写、同 URI 再导入、来源更新、专辑关联、编号、时长与时间字段断言及原有五档数据集均通过。
- tests/BuildViewportProbe.ps1 -ImportProbe 生成独立 viewportprobe。仅在模拟器全新安装该探针。它不预填曲库，用应用私有目录的 17 个合成 MP3 替代系统选择结果。空库页点导入歌曲，在设置查看摘要，再点设置页的导入歌曲。实测首次处理 17、重复 0、失败 0，再次处理 17、重复 17、失败 0，列表总数 17。覆盖 TaskPool 读取、16 首批处理与尾批、RDB 写入、去重和列表刷新。临时授权均为 17，未验证系统选择器、真实持久授权或真机目录导入。
- Hypium 66/66。test 与 assembleHap 无编译告警或错误。ohpm 安装成功，写入 IDE TraceLogData 目录受沙箱限制。pack.info 仍为 0.5.0（5），API 22–26、Release、phone/tablet。未改动数据库版本或权限。

- 另用干净的常规独立探针运行 ViewportSmoke.ps1 -Maintenance，编辑、增量扫描、备份与收藏恢复通过。经确认在 API 26 真机覆盖安装签名修复包，包管理器返回成功，首次安装时间未变，更新时间已变化。未操作个人曲库或选择个人音频。

## 曲库分组与定位图标（v11）

- Hypium 66/66，test、assembleHap 无编译告警或错误。ohpm 安装完成，IDE TraceLogData 目录写入受沙箱限制。pack.info 为 0.5.0（5）、API 22–26、Release、phone/tablet。中英文键各 332 个且一致。contrast.mjs 浅色 11.03、暗色 11.35。
- schema.mjs 五档通过。新增合作曲目成员、艺人跨页索引、艺人及专辑数量升降序、手动导入与目录分离、详情与队列一致性断言。Hypium 覆盖分隔符和去重。
- API 26 独立探针升级后验证艺人数量排序（1 首、47 首）、进入详情无艺术家排序、返回保留排序。专辑和艺人标题升序有索引，数量排序无索引。干净独立包执行 ViewportSmoke.ps1 -Maintenance 已通过编辑、两轮扫描、备份与收藏恢复。探针修复了合成歌曲缺少 title_key 的问题。之后补充读取 FLAC 重复 ARTIST 字段，最终版重跑主机测试、构建与模拟器六组窗口（暗色、1.3 倍字体），艺人首行与 27 个索引节点均可读取。核对定位 SVG 与输入文件哈希一致，截图确认显示，点按返回当前曲目。
- 未实测真机、API 22–25、英文排版、重复 ARTIST 的真实 FLAC、真实大库升级耗时、跨页拖动及多专辑界面。该模拟器限制文件夹入口，手动导入仅在主机 SQLite 验证，需在支持目录的设备核对入口与播放来源。未在个人曲库测试。

## 曲库与设置修订验证

- Hypium 65/65，test 与 assembleHap 无 WARN/ERROR。ohpm 安装成功，沙箱阻止创建 IDE TraceLogData 目录。pack.info 为 0.5.0 (5)，API 22–26，phone/tablet。schema.mjs 五档通过，contrast.mjs 浅色 11.03、暗色 11.35。
- API 26 独立 viewportprobe，暗色、1.3 倍字体，六组窗口与返回初始尺寸均能读取歌曲列表。升序修订后在 374 × 827 复测，标题升序、降序、再升序时索引节点数依次为 27、0、27。schema.mjs 覆盖六种排序的升降序组合。滑动手势沿用此前实现，本次未复测跨页滑动。播放首曲滚动后定位浮层出现，展开导航可见「共 48 首歌曲」，点击末项进入播放页。浅色和深色按钮可切换，关于页可进入和返回。
- Maintenance 在干净的独立包上执行，更新旧编辑入口 ID 后已写入合成数据。系统引导打断流程，未完成增量扫描及备份恢复断言。未验证真机、API 22–25、英文排版、系统自动换色与重启、跨页拖动、多页艺人和专辑末项、各尺寸逐项点击。

# 测试与证据

## 最新一轮 · 曲库专辑、定位与标题导航修订（2026-12-24）

### 已执行

- `hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon`：最终成功，最终 `assembleHap.log` 无 WARN／ERROR。此前新增的 `Store.backfillTitleKeys` 可能抛错告警已由外层 `try/catch` 统一转为“Title index backfill failed”消除。
- `hvigorw … test --no-daemon`：最终 `entry/.test/default/intermediates/test/coverage_data/test_result.txt` 为 **65 项 Success、0 项 Failure**（`grep -c '^result=Success'` 与失败计数）。新增 `AlbumOrder.buildsFoldedTitleKeys`：ASCII 空白／大小写／变音折叠，有 ICU 时断言汉字转为 T／Z 开头（宿主运行时无转换器、返回空串时回退原文并跳过拼音断言）；`buildsAlbumOrderAndTitleIndexQueries` 增 `t.title_key`、`>='a'`、`THEN upper` 断言。此前 `AlbumOrder` 的编号解析、ID3v2.2/2.3/2.4 提取与 SQL 排序测试继续通过。
- `node tests/schema.mjs`：100／1000／5000／10000／30000 全部 PASS。新增 v10 迁移列／索引检查、编辑标签同步 `title_key`、同键分页 `Object.values(boundary)[6]` 游标正确、标题键分桶 fixtures（ASCII 大小写、带空格数字标题、重音、CJK 模拟键、下划线／括号归 #）在升降序中各桶都有命中。
- `pack.info`：0.5.0（5）、compatible 22、target 26、Release、phone/tablet。字符串资源 321 项简英键一致。
- 设备：将未签名调试 HAP（`entry-default-unsigned.hap`）用 `hdc -t 127.0.0.1:5555 install -r` 更新到 API 26 模拟器，启动后只读检查既有测试库。自动签名包因与模拟器既有签名不一致未安装；未卸载应用或改动其数据。
  - 曲库全部歌曲：截图 `artifacts/screenshots/after-index.png` 显示完整 `# A–Z` 纵条与高亮 **T**；中文单曲「提瓦特民谣」标题键转写后不落在 `#`。列表底部无悬浮 ◎、无异常留白。
  - 专辑列表：截图 `artifacts/screenshots/albums-list-fixed.png`，长艺人行省略，`1 首歌曲` 与箭头都显示在卡片内。
  - 专辑详情：截图 `artifacts/screenshots/album-detail-final.png` 与 UI 树 `artifacts/screenshots/album-layout.json`；只有 `groupBack`、`albumHero`、`albumDuration`、`playAlbum`、`shuffleAlbum`、`song-1` 等，无排序控件。`song-1` 的首个子文本为「—」，非封面图。顶部大封面、时长、满宽播放按钮与圆形随机按钮可见。

### 未执行／待验收

1. 独立 `viewportprobe` 的 64 首多音多桶、多月份、多碟编号、末页末行与切歌后定位在本轮最终代码未重建／未重跑；只读单曲库不能替代这些 UI 证据。
2. 真实带 `TRACKNUMBER` / `DISCNUMBER`、ID3 `TRCK` / `TPOS`、多碟专辑的标签提取与显示正数轨号、双碟前缀 `2-1`；专辑只按编号排序的队列顺序由主机 SQL 测试覆盖，设备播放顺序未重验。
3. 真实旧版大库的 v10 首启回填耗时、升级／恢复失败路径，以及多音字／日文／韩文／不同 ICU 平台转写结果。
4. 多桶索引实际点击跨页及反向、连续点击票号、滚动与分页按钮不重叠；智感握持 `RIGHT_HAND_HELD` 把索引条移右且其它状态回左（本轮未模拟传感器）。
5. 暗色、1.3 倍字体、六组窗口与窄窗、分栏 180 ms 动画中间帧、歌曲操作键盘避让；真机均未测。
6. 需求 8 原文仅“在全部歌曲排序中”，未实现，等待补充。

> 旧探针记录属于历史构建；其“悬浮定位按钮固定留白”“专辑按编号按钮切换”“未转写中文归 # 尾桶”的描述已被本轮修订取代。

## 未发布 · 取色光影、逐字扫光、中线锁定与来源四态

- **实现自检**：`PlayerBackdrop` 取色分支不再触发 `loadCover`，不读取专辑位图；流光由 5 层 gradient（主光／副光／顶光／斜光幕 A/B）构成，派生色来自 `backdropLights`；关闭流光或 `reduced/saving` 时不启动 7600 ms 相位定时器，只显示静态取色光影。`PlayerPage` 的歌词跟随已有 `manualLyric` 锁：`activeChanged` 在中线期间仅更新 active 索引不滚动；5 秒空闲才恢复跟随并平滑居中。逐字行使用 40 ms 本地预测与整数百分比 Span key；暂停／降低动态效果时不做动画插值；非当前行不创建逐字 Span。歌词来源按 `source ∈ {embedded, external}` 与 `format ∈ {lrc, ttml}` 组合读取本地化文案；TTML 判定覆盖 BOM、命名空间、无根 `<p begin>`。
- **已执行主机验证**：Hypium `Tests run: 61, Failure: 0, Error: 0, Pass: 61, Ignore: 0`（新增 `Lyrics.lyricFormatAndColorLights`）；`tests/schema.mjs` 五档通过；`tests/contrast.mjs` 为 11.03／11.35；`assembleHap` 成功，`test.log` 与 `assembleHap.log` 无 WARN／ERROR，最终未签名 HAP 2,192,586 字节、自动签名开发包 2,244,248 字节，`pack.info` 保持 0.5.0（5）、compatible 22、target 26、Release、phone/tablet，中英文字符串各 314 项一致。
- **独立探针（API 26 模拟器，viewportprobe，未操作主包）**：重新构建 feature 探针并全新安装，从曲库打开 Sample 01 后截取 `entry/build/screens/light_stage.jpg`，实际渲染为封面主色驱动的青绿／蓝紫渐变舞台光影（顶部冷色亮区、斜向光束、右下类似色反光、底部暗角），无封面模糊位图、无蓝色关闭按钮；证明新背景运行时不崩溃。该静态截图不证明动画流畅度。
- **尚未在设备验证**：多个封面色相（红／蓝／紫／灰白及无封面主题回退）的光影观感；流光开启／关闭与专辑原图切换；逐字歌词在真机上的平滑度、CPU／GPU 占用、长行和 0.5×／2× 倍速；中线显示时跨歌词行切换、手指持续按住、快速上下翻动与 5 秒回焦；四种歌词来源菜单在真实内嵌 TTML／LRC、手动 LRC／TTML、同目录文件、解除后再关联内置歌词的端到端流程；暗色、浅色、英文、1.3 倍与六组窗口尺寸。

## 未发布 · 最终按钮去蓝与内嵌逐字歌词适配

- **按钮去蓝**：`PlayerPage.circleButton` 与 `QueueSheet.iconButton` 最终移除全部交互式 `systemMaterial`，统一为 `plate` 实色圆形按钮 + 普通系统按压态；材质仅保留在页面背景与非交互绘制层，因此不存在交互材质蓝色水波纹透出。较早的浅色探针截图（`entry/build/screens/timer_glass.jpg`、`more_glass.jpg`）已确认深色 × 图标无蓝色圆底；本轮代码改动后主机最终重跑：Hypium `Tests run: 60, Failure: 0, Error: 0, Pass: 60, Ignore: 0`，`test.log`／`assembleHap.log` 0 WARN／ERROR，未签名 HAP 2,160,337 字节、自动签名开发包 2,225,280 字节，`pack.info` 仍为 0.5.0（5）、compatible 22、target 26、Release、phone/tablet，中英文字符串各 314 项；`tests/schema.mjs` 五档通过，`tests/contrast.mjs` 11.03／11.35。未再重跑暗色／自定义主题设备截图。
- **本地示例 FLAC**（只读，未提交仓库，不记录文件标识或歌词原文）内嵌 `LYRICS` 标签为 8535 字符行内逐字 LRC；以生产 `Tags.flacFields` 读取原生 Vorbis Comment，再经 `tagValues` 与 `Lrc.parse`，主机得到 78 条有序歌词、624 个字／词时间点、无残留标签、无空行。`ExtraTags.extraTags` 改为 FLAC 始终读取原生块且原生值优先于可能截断的系统 `customInfo`，修复了此前在 ReplayGain／歌词已有非空截断值时跳过原生读取的路径；`Lrc.parse` 剥离 BOM、TTML 检测兼容大小写与无根 `<tt>` 的 `<p begin>` 片段；逐字 Span 使用显式 key。Hypium 与构建在最终改动后重新通过。
- **尚未验证**：真实设备上导入示例 FLAC 后的内嵌读取、歌词来源识别、逐字染色刷新频率、行内大文本性能与滚动；把示例放到模拟器／真机由系统选择器授权、既有内嵌歌词缓存迁移；深色／英文／大字体下的无材质按钮、队列工具栏与设置页全矩阵。主机解析结果不等同于设备端渲染验收。

## 未发布 · 歌词来源／图标与播放页背景整合验证

- **主机构建与单测**：最终 `hvigorw test` 记录 `Tests run: 60, Failure: 0, Error: 0, Pass: 60, Ignore: 0`；`assembleHap` BUILD SUCCESSFUL，`test.log` 与 `assembleHap.log` 无 WARN／ERROR；最终未签名 HAP 2,163,899 字节、自动签名开发包 2,213,882 字节（仅本地验证）；`pack.info` 保持 0.5.0（5）、compatible 22、target 26、Release、phone/tablet。中英 `string.json` 各 314 项且键集合一致。`PlayerBackdrop`／`PlayerPage`／`Index`／`SettingsPage` 的属性采用 `artBlur`、`softness`，避免与 ArkUI 内置 `blur`／`backdropBlur` 重名导致编译冲突。
- **逐字 LRC 样本**：Node 类型擦除加载生产 `Lrc.parse`，对用户提供 FLAC 经 `ffprobe` 只读取得的 `LYRICS` 文本解析，结果为 78 行、624 个字词时间点，无残留方括号、无空行；示例内容未写入仓库或日志。Hypium `Lyrics.enhancedWordTimingLrc` 覆盖 `[mm:ss.xxx]` 行内逐字、`<mm:ss.xxx>`、offset、逐字原文 + 翻译、行首多标签保留。
- **图标**：用户提供的 `arrows-up-down.svg` 原字节保留在 `ic_lyric_offset.svg`（SHA-256 `118339aa41b8b431e2764c780180fdc67bf231759801c7227ed94cfdaf7d35d4`）；新绘制 `ic_lyric_time_adjust.svg`（`e9f14531c6614123debc81568e30c68a9b02c0707cac946ab5248b07794105c0`）和 `ic_lyric_translate_bilingual.svg`（`f43ab623defd4a4d42847649a6319f1979f523ff0f2cfa7d288b2bbfa44ab86c`）用于界面显示，统一为 24 栅格实心线性风格与白色着色。
- **模拟器探针复核（API 26 Pura 90 Pro，独立 `viewportprobe` 包，未操作主包／个人曲库）**：重装最新探针后进入设置页，默认「专辑取色」显示 `backdropFlow` 开关且无 `backdropBlur`；点 `backdropArt` 后 `backdropFlow` 隐藏并出现 `backdropBlur` Slider（初值 42.0）；切回 `backdropColor` 后进入播放页，捕获到封面背后增强柔光与背景流动光斑，间隔 4.8 秒的两张截图文件哈希不同（`entry/build/screens/player_flow.jpg` 与 `player_flow2.jpg`，也包含播放进度变化，非严格逐帧证明）。
- **玻璃关闭按钮观感**：`timer_glass.jpg`／`more_glass.jpg` 截图中定时与更多面板右上角 × 为深色图标、无蓝色圆底；两面板可先后打开，UI 树含 `timerZero=00:00`、`moreCast` 等控件。
- **尚未验证**：真实设备上的滑动光斑动画帧率／功耗、专辑原图模糊滑杆 0–80 实际视觉效果、设置重启持久化、暗色／1.3 倍字体／英文／方屏布局；内置／外部歌词来源菜单、内嵌歌词时解除置灰、解除后重新关联内置歌词、真实内嵌 TTML 与逐字高亮的端到端设备播放；示例 FLAC 未导入探针或主包做设备端播放。

## 未发布 · 逐字 LRC 兼容与玻璃图标按钮修复（2026-12-23 晚）

- **逐字 LRC（用户提供的本地示例 FLAC，只读主机校验）**：`ffprobe` 读取其 `format.tags.LYRICS`（8535 字符，原始歌词未写入仓库或日志）；用 Node 24 `stripTypeScriptTypes` 加载生产 `entry/src/main/ets/lyrics/Lrc.ets` 解析，得到 78 条有序歌词、624 个逐字／词时间点，首行 36 字 28 词，无残留时间标签、无空行。纯函数断言另覆盖 `<mm:ss.xxx>` 标签与空格、`[offset:+200]` 同时作用于行与词、逐字原文同时间戳翻译合并、行首多标签仍生成重复行。该验证不连接模拟器文件选择器、不修改示例音频、不证明真机音频标签读取器一定返回同一内容。
- **Hypium**：`Tests run: 60, Failure: 0, Error: 0, Pass: 60, Ignore: 0`；新增 `Lyrics.enhancedWordTimingLrc`（1 项），`test.log` 0 WARN／ERROR。
- **构建**：`assembleHap` BUILD SUCCESSFUL，`assembleHap.log` 0 WARN／ERROR；最终未签名包 2,128,192 字节、自动签名开发包 2,183,772 字节（仅本地验证），`pack.info` 保持 0.5.0（5）、compatible 22、target 26、Release、phone/tablet。`node tests/schema.mjs` 五档 PASS；`node tests/contrast.mjs` 11.03／11.35。中英文字符串仍各 309 项且键集合一致。
- **API 26 模拟器独立探针（`com.aetherwish.starlight.viewportprobe`，`-Features`，全新安装，未覆盖主包）**：点 Sample 01 播放后分别打开定时面板和更多面板，截图见本机 `entry/build/screens/timer_glass.jpg` 与 `more_glass.jpg`；定时面板的 × 为透明背景上的深色 `ink` 图标、00:00 与六个预设正常；更多面板的 × 同样无蓝色圆底／蓝色底块，菜单层级、投播、信息、均衡器、增益、编辑、添加至歌单、播放次数可见。UI 树确认 `timerDone`、`moreDone` 与两个面板入口存在。该探针使用应用私有合成素材，未导入示例 FLAC；真实内嵌逐字歌词的设备端高亮帧时、长曲滚动、双语翻译、歌词工具新图标以及主包真机观感仍需复测。

## 未发布 · 定时面板回归修复与队列定位备选方案（2026-12-23 晚）

- **定时面板修复**：`PlayerPage.build` 改为外层根 `Stack` 只绑定「更多」`bindSheet`，内层满尺寸 `Stack` 绑定定时 `bindSheet`。之前同一组件挂两个 `bindSheet` 时定时无法稳定弹出。修复后 `assembleHap` 通过，0 WARN／0 ERROR。
- **独立探针实机冒烟（API 26 Pura 90 Pro 模拟器，独立包 `com.aetherwish.starlight.viewportprobe`，64 首 `-Features` 合成素材，全新安装）**：
  - 从曲库点 Sample 01 进入播放页；点 `timer` 后 UI 树出现 `timerDone`、`timerCustom`、`timerStart`、`timerFinish`、`timerOff` 及 `timerZero=00:00`；点 `timerDone` 关闭后点 `more`，UI 树出现 `moreCast`、`moreInfo`、`moreEqualizer`、`moreGain`、`moreEdit`、`moreAddPlaylist`、`moreCounts`（`moreShare` 在下方滚动区）。两面板可反复正常打开。
  - 打开队列面板后 UI 树确认 `queueMode` 在标题下方撑满、右上角顺序为 `queueSelect`／`clearQueue`／`queueClose`，行内无序号、无 `queueBack`。
  - 对当前队列第 2 首（Sample 02）的手柄执行 `uitest uiInput longClick`，弹出 `moveTargetLabel`（第 2 位 · 共 64 首）、`moveTarget` Slider、`moveToTop`、`moveToBottom`、`moveCancel`、`moveConfirm`；点 `moveToTop` 再点 `moveConfirm` 后列表顺序由 Sample 01／02／03… 变为 Sample 02／01／03…，目标位置生效并自动刷新当前页。
  - 图标资源：用户提供的 `arrows-up-down.svg` 原样复制到 `entry/src/main/resources/base/media/ic_lyric_offset.svg`，SHA-256 与源一致（`118339aa41b8b431e2764c780180fdc67bf231759801c7227ed94cfdaf7d35d4`）。
- **仍待真机／更多场景验证**：定时预设／自定义分钟在真实倒计时中的交互、键盘避让与旋转；长按位置选择在 1.3 倍字体、英文、暗色、真实主包与真机触感；移动面板滑杆大总数与首尾边界；其他既有队列／歌词改动矩阵。此前“手写边界拖动自动滚动”描述已被本备选方案取代，不再宣称支持手势拖放。
- **主机结果（修复后最终工作区）**：Hypium `Tests run: 59, Failure: 0, Error: 0, Pass: 59, Ignore: 0`（`test.log` 无 WARN／ERROR）；`node tests/schema.mjs` 五档 PASS；`node tests/contrast.mjs` 11.03／11.35；`assembleHap` BUILD SUCCESSFUL，`test.log` 与 `assembleHap.log` 0 WARN／ERROR；最终未签名包 2,120,161 字节、自动签名开发包 2,184,020 字节（仅本地验证）；`pack.info` 仍为 0.5.0（5）、compatible 22、target 26、Release、phone/tablet。中英文字符串各 309 项且键集合一致。

## 未发布 · 队列滚动、播放背景与歌词工具

### 本轮实际取得的主机结果

- `hvigorw --mode module -p module=entry@default -p product=default test --no-daemon`：BUILD SUCCESSFUL，`test.log` 无 WARN／ERROR；`test_result.txt`：`Tests run: 59, Failure: 0, Error: 0, Pass: 59, Ignore: 0`。新增 `PlaybackOptions.lyricTimelineAndBackdrop`：验证 `lineTimestamp`（负值钳制、830ms、61234ms）和 `playerBackdropStops`（封面取色、无封面浅色主题压暗、深色主题回退）；原有 58 项全部通过。
- `node tests/schema.mjs`：100／1000／5000／10000／30000 五档通过（本轮无新增表或迁移，继续沿用 v8 队列重排、批量移除、随机序与下一首标记不变量）。`node tests/contrast.mjs`：浅色 11.03、深色 11.35。
- `hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon`：首次编译因 `SymbolGlyphModifier` 应从 `@kit.ArkUI` 导入、`UIContext.showDialog` 不存在、背景图标引用不存在的 `photo` 资源、`Circle().fill` 高版本 API 告警而失败；修复后 BUILD SUCCESSFUL。追加封面缓存时首次出现 `Not all code paths return a value`（`SystemPlayback.pushWithRetry`），补齐 catch 返回路径后再次构建通过。**最终代码**重新运行 test（59/59）与 assembleHap，日志均 0 WARN／0 ERROR；最终未签名包 2,110,089 字节、自动签名开发包 2,156,041 字节（仅本地验证），路径 `entry/build/default/outputs/default/entry-default-signed.hap` 与 unsigned；`pack.info` 保持 0.5.0（5）、compatible 22、target 26、Release、phone/tablet。
- 最终追加修复（已编译、未设备实测）：① 长按拖动落点改用长按起点全局 Y + Pan 相对位移，捕获/取消/边界停止后再次进入边缘区可重新起表；② 手动歌词停止操作 5 秒后清除中线、框选并平滑回到当前行自动跟随；离开歌词页/切歌/点击行/组件销毁清理该定时器；③ 空队列 emitter 在 `Index.playerChanged` 中同步退出播放页；④ `CoverLoader` 6 项 LRU 原图缓存 + 调用者 clone，`Artwork`/`PlayerBackdrop` 同步命中，`SystemPlayback` 缺图/推送有限重试。

### 本轮未在真机／模拟器验证

- 队列新播放模式按钮：横向撑满、随机三按钮等宽最左排布、小屏与大字体下文字截断、切换后当前播放/系统 AVSession 模式、切到随机后按钮组显隐。
- 长按拖动自动滚动：必须实机验证手指到达列表上／下边界后列表连续滚动、拖动手势不中断、预览落点与松手后队列一致、取消/返回/弹窗时停表、快速滚到边界、窄屏与 1.3 倍字体、每页 40 首以上跨页仍不会自动翻页（已知限制）。
- 垃圾桶弹窗：`showAlertDialog` 三按钮在 API 22、API 26 和暗色/大字体下显示顺序、按钮文字截断；「仅保留当前」仍保留当前并暂停其余队列；「清空所有队列条目」关闭面板、暂停、队列为空、系统会话释放、之后从曲库重新点歌正常；当前处于加载/错误/定时等待播完时清空的行为；快速点击与 `working` 锁。
- 逐条移除当前项：下一首存在、只有上一首、随机顺序、当前项位于第 1 页边界或第 40/41 页边界、移除动作失败（`editFailed` 提示）、移除当前与移除普通条目混合；新当前项的播放来源（originKind/originName/album）是否保持；多选模式下包含当前项时批量「移出队列」的后继切换、全选计数只有一处、跨页选择清空；批量加入歌单真实事务和重复项去重。
- 播放页背景：设置内两个按钮的选中态、重启保留、切换即时生效；有封面的专辑原图等比撑满/裁切/模糊半径/暗色蒙版在不同窗口纵横比、横屏与歌词模式的实际观感；无封面回退主题色与浅色主题压暗；快速切歌、切换页签和销毁页时 PixelMap 释放与旧图覆盖竞态；高斯模糊与全页渐变在真实 GPU 的功耗帧率。
- 模式菜单图标：顺序、列表循环、单曲循环、随机四项在 API 22/26 的 `symbolStartIcon` 渲染、选中标记与菜单宽度、点击切换后队列按钮文案图标同步。
- 歌词：手动滚动触发中线与框选的灵敏度和延迟、自动跟随不误触发中线、点击行跳转并恢复跟随、快速滑动/暂停/切歌后焦点重建；右侧首时间在 LRC 与 TTML、超过一小时、负时间时的显示；当前行放大加粗高亮与相邻行截断；双语同时间戳合并（原文上、译文下）以及译文显隐按钮只在有译文时出现；五级字号在最窄屏/横屏/大字体下溢出与工具栏换行；所有新增/替换 SVG 图标在浅深色、不同 DPI 与沉浸材质上的辨识度；偏移菜单显示 ±0.5 秒后的实际偏移方向和恢复同步。字号与译文开关不持久化（重新打开页面恢复默认），需确认符合预期。
- 最终追加项的验收重点：长按拖动到列表最上边界时是否连续滚动并可重新起表，拖到最下边界后落点是否正确；5 秒无操作后中线/框选消失并回到当前行，5 秒内再次滑动会重新计时，按住手指不动 5 秒不会误隐藏；清空全部队列后当前播放页是否立即退出且再次点歌正常；歌词页↔播放页与快速切歌后封面是否无闪烁、续播时通知栏/控制中心是否直接带封面，以及 LRU 淘汰/发布后内存释放。
- 全矩阵：API 22–25 与 API 26 真机、暗色、英文、系统 1.3 倍以上字号、六组窗口尺寸、减少动态效果与省电降级未复测。

## 未发布 · 功能迭代主机验证（2026-12-23）

本轮环境为 Windows、DevEco Studio 内置 HarmonyOS 26.0.0 Release SDK 与 Node 24。只执行主机侧检查，未启动模拟器、未连接真机、未操作个人曲库。

| 项目 | 实际结果与边界 |
| --- | --- |
| Hypium | `entry/.test/default/intermediates/test/coverage_data/test_result.txt`：`Tests run: 57, Failure: 0, Error: 0, Pass: 57, Ignore: 0`。包含 `PlaybackOptions.replayGainTags`、`PlaybackOptions.hexPaletteRoundtrip`、`PlaybackOptions.calendarBoundaries`、`Lyrics.sidecar*` 与 `SwipeMotion` 等策略用例；不驱动真实布局、手势、输入法、文件系统或媒体标签读取器。 |
| assembleHap | 最终 `assembleHap` 成功，日志 0 WARN／0 ERROR。主包 `pack.info`：`com.aetherwish.starlight` 0.5.0（5）、compatible 22、target 26、Release、phone/tablet；最终 signed／unsigned HAP 约 1.86 MB／1.81 MB，仅作本地开发验证，未发布。 |
| 资源与迁移 | 简中与英文 `string.json` 各 266 个键且键集合一致。`node tests/schema.mjs` 的 100、1000、5000、10000、30000 五档全部通过，覆盖 v1–v7、分页、统一排序与文件夹 scope=-4 查询；这是主机 SQLite 验证，不是设备 RDB 升级或性能实测。 |
| 对比度脚本 | `node tests/contrast.mjs`：base 11.03、dark 11.35。脚本只计算既定基础颜色模型，不覆盖新增自定义 HEX、强调色前景、自定义材质内部或禁用态；自定义前景改为主题 `ink` 或按 `lightInk` 启用黑／白反色（亮暗阈值处理论对比度约 4.58:1），仍需在真实材质与实际截图中复核。 |

### 待设备验收

- 统计两栏：点击与横滑切换、播放统计周期前后翻页与空态、曲库统计失败重试、宽窗双栏／窄屏／方屏、暗色、大字体与英文下的渲染；切换动画在减少动态效果／省电下是否立即完成。
- ReplayGain：用真实带标签的 FLAC／MP3／M4A 等验证导入与实时读取是否一致、`TXXX:REPLAYGAIN_*` 与厂商前缀、曲目／专辑增益显示、非法／NaN／无穷／越界忽略；确认仅展示未改变增益，并核对歌曲信息页在长名称和大字体下不截断。
- 下拉刷新：在曲库空态、短列表、长列表、忙碌扫描和歌单页分别下拉；验证只触发一次增量扫描、新增／修改／移除文件反映到列表、完成提示、失败／取消／授权撤销和刷新期间列表与播放不被重置。
- 歌词优先级：真实内嵌同步歌词与已授权目录同名 LRC 同时存在时优先内嵌；手动选择／已绑定歌词仍可覆盖；解除关联后不会重新自动匹配；核对 `SYNCEDLYRICS` 等标签识别、超过 128 KiB 忽略与单文件授权不触发目录匹配。
- 主题与统一视效：输入、粘贴、清空、纯 `#`、三位／八位等非法 HEX 的错误提示，应用后重启保留并关闭自动取色；在浅／深色、英文、1.3 倍字体、六组窗口尺寸下检查预设与高亮／低亮自定义色在导航、各 tab 右上角操作按钮、设置选项、播放器、队列、统计卡片、歌单、半模态与材质着色上的前景可读性和一致性；减少动态效果／省电切换是否停止过渡。
- 直板机横屏：在窄长屏旋转和连续横竖屏切换，检查左侧封面／歌名、右侧歌词／按钮／进度条是否完整且不遮挡；覆盖 540×360、640×360、740×359、711×360 等边界、长标题、大字体、歌词展开、系统挖孔／手势区与真实直板机差异；并排侧栏仍走既有双栏分支。
- 文件夹分栏：在 API 26 可确认目录授权的真机或模拟器导入含嵌套目录的文件夹，检查「文件夹」入口、按直接父目录归类、重名文件夹显示、点击进入筛选与播放队列一致、移除／重扫更新、撤销授权与嵌套未授权目录排除；在 API 22–25 或目录能力不满足设备确认不显示该分栏。
- 迷你播放条滑动手势：左右滑均确认专辑图与歌名／艺术家一起平移进出、无覆盖；慢速拖拽、快速连划、按钮切歌不触发滑动、切歌失败／超时复位、长标题与中文名、暗色、1.3 倍字体、减少动态效果／省电回退。

## 未发布 · 迷你播放条、播放页与队列优化

### 本轮实际取得的主机结果

- `hvigorw --mode module -p module=entry@default -p product=default test --no-daemon`：BUILD SUCCESSFUL，`test.log` 无 WARN／ERROR；`entry/.test/default/intermediates/test/coverage_data/test_result.txt` 记录 `Tests run: 58, Failure: 0, Error: 0, Pass: 58, Ignore: 0`。新增 `PlaybackOptions.playbackOrigins` 覆盖全部歌曲／艺人／专辑／歌单／我的收藏／文件夹的来源枚举与名称；`replayGainTags` 增加非法重复标签不覆盖有效值、同步歌词优先于非同步标签的断言。其余 57 项沿用。
- `node tests/schema.mjs`：100、1000、5000、10000、30000 五档均 PASS。每档验证 V1→V8 迁移、`next_mark` 默认值与持久写入、`origin_kind`／`origin_name` 默认值、队列连续位置、拖动重排保留随机序号与下一首标记、批量移除（含当前项保护）后的连续位置、随机的顺序视图、歌单批量添加去重与原有队列／歌词解除断言。实验性 SQLite／类型擦除提示来自 Node，与本工程编译告警无关。
- `node tests/contrast.mjs`：base 11.03、dark 11.35；只验证既有 canvas／ink 配色模型，不覆盖新按钮在真实沉浸材质上的对比度。
- `hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon`：BUILD SUCCESSFUL，日志 0 WARN／0 ERROR；最终未签名包 1,975,988 字节、自动签名开发包 2,031,501 字节（仅本地验证）。`entry/build/default/outputs/default/pack.info` 为 `com.aetherwish.starlight` 0.5.0（code 5）、compatible 22、target 26、Release、phone/tablet。

### 本轮尚未在真机／模拟器验证

- 迷你播放条：主题色按钮与未知艺术家在浅／深色、自定义 HEX 和真实播放标签缺失时的显示；折叠后与导航按钮的实际像素等高、不同宽度窗口、右/左手握持、减少动态效果和省电模式；上划收起／下划展开的手势竞争（长列表、下拉刷新、短列表不足一屏）。
- 队列：右上角三枚沉浸圆按钮（关闭／清空／多选）的实际点按与玻璃回退；多选跨页保留、全选排除当前项、批量加入歌单／移除的真实 RDB 事务与失败提示；三横线手柄的单击菜单与长按拖动在 List 垂直滚动竞争、自动滚屏和长队列下的实时预览及落位；下一首标记在自动切歌、手动点选、随机、重启恢复后的行为；「打乱顺序」和视图切换的视觉与顺序；点击遮罩只关闭一次、返回键、拖动面板关闭与延迟恢复歌词。
- 播放页：播放来源在全部歌曲、艺人、专辑、文件夹、歌单、我的收藏及旧断点恢复时是否正确刷新；长歌名在竖屏／横屏／歌词顶栏的单行循环滚动；长按复制歌名／艺人／专辑到系统剪贴板的成功与异常、字段为空时菜单项隐藏、编辑后快照更新；移除载入提示后加载失败与切换间隙的可用反馈；定时面板大号倒计时、`00:00`、等待播完、关闭及进程结束不恢复；更多菜单新顺序、拆分出的编辑与歌单页、播放次数卡片异步刷新和快速切歌丢弃旧请求、投播／分享与系统能力降级、所有子页图标关闭及返回按钮。
- 数据库：真实设备 RDB v7→v8 升级、旧应用内快照迁移至 v8、升级中断恢复、存储不足回滚和保留队列数据；`QueueSheet` 批量操作事务中通过 `readItem` 读取时是否遇到未提交／过期观测；主机单测不能替代系统 RDB 行为。
- 全矩阵：API 22–25 与 API 26 真机、暗色、英文、1.3 倍或更大字体、六组窗口尺寸、真实沉浸材质与 GPU 帧时间未复测；旧设备与窗口记录不覆盖本轮 UI。

## 未发布 · 歌词体验、材质与歌单导航

环境：Windows、DevEco Studio 内置 HarmonyOS 26.0.0 Release SDK、Pura 90 Pro 模拟器（API 26，支持沉浸材质、目录授权和减少动态效果）。最终 HAP 构建成功，日志无 ERROR/WARN；Hypium 40 项通过、0 失败、0 错误、0 忽略（新增 3 项同名歌词匹配，覆盖大小写、后缀、中文名、无关文件及路径穿越）；`node tests/schema.mjs` 的 100、1000、5000、10000、30000 五档均通过。

| 项目 | 实际观察 |
| --- | --- |
| 曲库与材质 | 曲库分组、当前歌曲高亮、搜索框、底部导航、迷你播放条在启用材质后呈现系统材质与阴影。先前把普通内容移出 `Navigation` 标题栏宿主后材质消失，恢复标题栏宿主并保留 `ohos.arkui.UIMaterial.state=enable` 后重新出现。 |
| 播放页系统栏 | 从曲库点歌后，播放页覆盖整屏，状态栏和底部手势区透出深蓝背景，图标为浅色；无白条。返回后系统栏恢复浅色背景深色图标。 |
| 内联歌词 | 点歌词后原页切换：顶部小号居中歌名循环滚动、艺人单行；封面与大标题隐藏，进度／切歌／功能按钮上抬，歌词与动画出现。用唯一命名的自建 `StarlightQA_9f3c.lrc` 经系统选择器绑定后，歌词居中高亮、播放到约 7 秒时第三行高亮并自动滚动；切「居左」有效，偏移菜单显示提前／延后／恢复同步；再点歌词恢复封面和原布局。测试后已删除该 LRC 与对应缓存行。 |
| 空态导入 | 不支持目录授权的历史设备策略由 Hypium 既有文件导入用例覆盖；当前 API 26 能力通过设备上的空范围界面同时显示「导入歌曲」和「导入文件夹」。真实目录导入器仍受设备目录确认入口限制。 |
| 歌单二级页 | 点歌单详情后从右侧滑入并覆盖迷你播放条与底栏，避让状态栏；屏幕左缘向右滑后仅详情退出，回到「歌单」上级页，应用仍在前台，底栏、卡片与迷你播放条材质继续正常显示。未用硬件返回键另行复测该动画。 |
| 自动同名歌词 | 纯匹配函数由 3 项 Hypium 覆盖，目录授权检查与 TaskPool 读取由最终构建覆盖；本轮设备绑定测试使用手动选择器，未在模拟器内重新执行一次获授权目录的导入并播放同目录 LRC。需在可确认目录的真机或后续模拟器验证目录授权、实际文件读取、撤权与 512 KiB 边界。 |

矩阵边界：本轮实机只覆盖窄屏浅色和播放页深色，以及系统字体默认档。API 22–25、暗色全页、字体放大、六组窗口尺寸、宽屏分栏、减少动态效果与省电降级的组合仍需按下方视口脚本和真机清单回归；不把本轮窄屏结果外推为全矩阵通过。

## Phase 3 前兼容性调整

最新包 pack.info 为 compatible 22 / target 26。Hvigor 构建通过，86 条 ArkTS 文件级警告，涉及异常处理和设备能力。Hypium 22 项通过，含 API 22、23、24、25 的文件导入策略及 API 26 两项能力组合与后续版本。主机 SQLite 五档验证通过。

本次未在设备上执行选择器回归。待检查 API 22–25 真机只显示文件入口、多选后持久重开，以及 API 26 手机的目录确认、错误返回、取消和嵌套扫描。以下旧版本记录不代表当前安装要求。

## Phase 2 · 0.3.0

API 26 Pura 90 Pro 模拟器，0.2.0 覆盖安装后保留曲库及断点入口。HDC 传输通道曾停滞，使用保留数据的 coldboot 后恢复。项目 SVG 与用户提供的 `music_app_icon.svg` 哈希相同，应用内占位图已实际渲染。未验证所有桌面图标蒙版。

| 层次 | 已取得的结果 |
| --- | --- |
| Hypium | 20 项通过。新增多时间标签、译文合并、无效标签、偏移和高亮边界，顺序、循环和随机策略，定时截止与搜索绑定参数 |
| 主机 SQLite | 100、1000、5000、10000、30000 五档通过。覆盖 v1–v4、四种普通排序的双向游标、同值跨页、字面搜索、收藏和歌单范围、反向生成队列及前序约束测试 |
| 收藏和搜索 | 收藏 Azure，切换收藏只显示该测试曲；搜索 Beacon 并点歌建立单条队列。实际打开排序菜单并切换添加时间 |
| 歌单 | 创建 StarTest03 并从歌曲添加成员，浏览、删除并确认曲库仍在。OrderCheck03 先添加 Azure、Beacon，再将 Beacon 上移到首位。播放时 Beacon 为 1/2。测试歌单已清理 |
| 队列和定时 | 选择一分钟后倒计时，到期显示播放按钮，进度停在 0:41。插入下一首、上移及移除后 Beacon 保持暂停且未重置。强停后继续，读数推进到 0:43，列表循环模式保留 |
| LRC | 通过系统选择器读取自制 StarlightP2.lrc，6 行显示，点 0:15 行后进度到 0:17，提前 250 ms，强停重开仍能显示歌词与偏移 |
| 播放回归 | 最终包 PlaybackSmoke.ps1 -Fixture Beacon 通过，0:03 → 0:07。回桌面后 Starlight 为活跃顶部会话，返回前台进度到 0:12 |

待实机验证 API 22、不同系统文件提供方、自动匹配同名 LRC、系统返回的内嵌歌词、耳机和锁屏命令、睡眠定时遇冻结、长时间随机和单曲循环、跨设备字号及折叠变化。排序语义和大库 SQL 测试不等于真机性能实测。

## Phase 1 · 0.2.0

开发机使用 DevEco 内置 Release SDK 26.0.0.105。Hvigor test 和 assembleHap 成功，pack.info 为 compatible 12、target 26。无签名，保留异常处理和设备能力警告。以下结果来自不同测试层。

| 环境 | 结果与边界 |
| --- | --- |
| Hypium | 12 通过，0 失败，0 错误，0 忽略。原 6 项外，新增后缀、URI 名称、断点边界、子目录、批次和取消。导入测试注入假来源、仓储和元数据读取器 |
| Node 24 SQLite | `node tests/schema.mjs` 使用生产 Schema.ets 常量，100、1000、5000、10000、30000 各档通过。检查迁移、重复 URI 拒绝、同名分页无重漏、队列排序、检查点回滚、移除不改队列和外键一致性。没有测量真机性能 |
| API 26 模拟器 | 系统文件选择器分别导入静音 Azure.mp3（48 秒）与 Beacon.flac（120 秒），显示元数据。重复导入摘要为处理 1、重复 1、失败 0。损坏 WAV 为失败 1，无额外曲目。覆盖安装 v1、v2、v3 后仍能读库与恢复队列 |
| 同一模拟器 | 曲库点歌、底部控制、顺序推进、切歌和拖动。第二首 70.53 秒暂停、强停、启动、点继续后约 72.18 秒，条目仍为 2/2。最终包脚本用 Beacon 验证暂停后继续，0:02 到 0:06 |
| 后台与系统面板 | 最终包从 0:07 退到桌面，AVSessionService 显示 active 和 topsession、标签 Starlight。控制中心显示 Beacon，点击暂停后回应用，两次读数均为 0:27，日志有持续任务启停 |
| 操作边界 | 旧脚本依赖固定位置，曾误导入模拟器已有单曲。已通过长按并确认从曲库移除，列表核对只剩两个测试条目，源文件未改动。后续只按唯一可识别的测试名称操作 |

### 复测素材

在独立测试目录生成以下文件，复制到专用模拟器测试文件夹。使用系统选择器明确选取这些文件，避免操作其他本地音乐。点 Beacon 后执行脚本。

```powershell
ffmpeg -f lavfi -i anullsrc=r=44100:cl=stereo -t 48 -metadata title=Azure -metadata artist=Test -metadata album=Starlight Azure.mp3
ffmpeg -f lavfi -i anullsrc=r=44100:cl=stereo -t 120 -metadata title=Beacon Beacon.flac
Set-Content Broken.wav 'invalid'
./tests/PlaybackSmoke.ps1 -Fixture Beacon
```

### 仍待设备验收

模拟器日志确认文件选择器收到 maxSelectNumber=100、目录选择器收到 selectMode=1。浏览页点文件直接返回一项，目录页没有可用的确认按钮。尚未完成单次多选、实际授权目录递归及大规模真机取消。需在支持设备上验证中文路径、空格、符号链接、撤权、来源重选，以及任务中断后重新导入。未复测 API 22、AAC、M4A、来电、蓝牙、锁屏、折叠和长时间保活。静音素材只验证播放管线和进度。

## Phase 0 已执行

环境为 Windows、DevEco Studio 内置 API 26 Release、Pura 90 Pro 无窗口模拟器。未连接真机。

| 项目 | 观察结果 |
| --- | --- |
| Hvigor test | Hypium 6 个用例通过，失败 0、错误 0、忽略 0 |
| assembleHap | ArkTS 编译和打包通过，unsigned。pack.info 为 compatible 12 / target 26。仍有异常处理、设备能力和未签名告警 |
| 系统选择 | 从系统文件管理的 Download 下选择 StarlightProbe.wav。时长 3:00、进度递增，显示已保存授权 |
| 重开 | 强停后启动，点击打开上次文件，可从头播放。重启模拟器后也能重开 |
| 暂停与恢复 | HDC uitest 脚本检查暂停时读数不变，恢复后从 0:03 到 0:07，随后再次暂停 |
| 后台和控制中心 | 切到桌面后 AVSessionService 显示 Starlight active、top。控制中心显示文件名。离开前 3.526 秒，控制中心暂停后回应用为 28.630 秒，两次读数稳定。系统日志见持续任务启动、停止、恢复后重启及系统暂停后停止 |
| 窗口 | 竖屏界面和按键经 UI 树核对。模拟器 -noWindow 模式执行 -instance 旋转时提示实例不可用且 HDC 掉线，重复启动后仍未取得横屏 UI 树，无法确认状态连续性 |

静音 WAV 仅验证播放管线与时间轴，不证明扬声器输出、音质或其他编码支持。短时后台通过不代表锁屏或长时保活。没有把系统面板暂停推断为蓝牙、来电或系统恢复命令验证。

## 复现

按 README 构建安装。在本机用 FFmpeg 生成测试素材，将其放到测试模拟器 Download 下，通过系统选择器打开，保持应用前台，剩余时长至少 15 秒。以下脚本依赖 PowerShell 7 和 PATH 下的 HDC，只操作指定本地模拟器。脚本结束时暂停。

```powershell
ffmpeg -f lavfi -i anullsrc=r=16000:cl=mono -t 180 entry/build/StarlightProbe.wav
hdc -t 127.0.0.1:5555 file send entry/build/StarlightProbe.wav /storage/media/100/local/files/Docs/Download/
# 在应用选择 StarlightProbe.wav
./tests/PlaybackSmoke.ps1 -Target 127.0.0.1:5555
hdc shell hidumper -s AVSessionService -a -show_session_info
```

后台复测时恢复播放、回桌面、检查会话、等待 20 秒，再从控制中心暂停并返回应用，核对时间与系统任务启停。Hypium 计数见 entry/.test/default/intermediates/test/coverage_data/test_result.txt。

## 布局断言与实机计划

| 可用区域 vp | 预期策略 |
| --- | --- |
| 374 × 827、359 × 740 | Standard |
| 440 × 744、440 × 707 | WideCompact |
| 326 × 326 | SquareMini |
| 711 × 798、740 × 359 | DualPane |
| 939 × 664 | Desktop |

上述为选择函数测试。待检查实际渲染、系统栏、暗色、英文、大字体、读屏、分屏拖动和自由窗口。实机覆盖 API 22 和最新系统、阔屏、Pura X 内外屏、Mate X、平板。切换时核对引擎数量、曲目和进度连续性，后续再核对队列、页面、选中项、歌词和滚动锚点。

## 待测风险

- 实机逐项播放 MP3、FLAC、AAC、M4A、WAV，记录编码、采样率、声道和输出。测试损坏文件、撤销授权、文件移动、取消、连续换源、播放结束重播及重复销毁。
- 有线及蓝牙拔出、来电、焦点抢占、锁屏、系统恢复、低电量和后台 30 分钟。核对声音、面板状态、持续任务与 fd 数量。
- Phase 1 起按 100、1000、5000、10000、30000 首分档，固定设备、标签和封面分布。每档冷启动、全量及 1% 增量、分页滚动、检索和取消各跑五次，记录首屏、吞吐、查询 P50/P95、掉帧、峰值内存、文件描述符和重复扫描记录差异。保存基线后制定发布阈值。

## 0.4.0 · Phase 3 验证记录

Hypium 27 项通过，无忽略。assembleHap 成功，未签名包 pack.info 为 compatible 22、target 26。构建仍有 86 条 ArkTS 告警，涉及异常处理和系统能力等。schema.mjs 在 100、1000、5000、10000、30000 首规模通过。

Mate X7 模拟器运行主包，内容区从 y=122 px 开始，顶部按钮从 y=146 px 开始。模拟器切换折叠状态时退出，平板缺少系统镜像。以下测试在 API 26 手机模拟器的独立包中完成，采用指定 vp 约束并缩放展示，替换了窗口避让输入。它验证 ArkUI 重排，不覆盖系统折叠事件。

在 README 的构建环境中准备 ffmpeg 和 hdc，使用空白本地模拟器。第二轮给构建脚本加 -DarkLarge，卸载上轮独立包后重装。

```powershell
./tests/BuildViewportProbe.ps1
hdc -t 127.0.0.1:5555 install -r entry/build/viewport-probe/entry/build/default/outputs/default/entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b com.aetherwish.starlight.viewportprobe
./tests/ViewportSmoke.ps1
```

独立包生成 48 首静音 WAV。播放 Sample 01，返回曲库滚动，依次切换 374×827 → 440×744 → 440×707 → 326×326 → 711×798 → 939×664 → 740×359 → 374×827。默认首项始终为第 9 首，进度 0:03 → 0:22。深色及 1.3 倍字号配置下首项始终为第 8 首，进度 0:03 → 0:21。两轮均返回原歌曲。

待验收 API 22 真机、Pura X 内外屏切换与外屏准入、大折叠展开、平板旋转、分屏和自由窗口连续拖动。分别打开搜索、歌单编辑、队列和歌词，核对草稿、选中项、滚动位置、音频连续性和系统媒体面板。检查浅深切换、放大字体、软键盘、开孔和手势条遮挡。系统不开放外屏应用时检查媒体控制降级。

## 0.5.0 · Phase 4 验证记录

Hvigor test 30 项通过，0 失败、0 错误、0 忽略。assembleHap 成功，pack.info 版本 0.5.0（5），最低 22、目标 26。主包未签名，build.log 有 90 条 ArkTS 文件告警，涉及异常处理和系统能力等。主包不包含探针 WAV。Node 24 schema.mjs 在 100、1000、5000、10000、30000 首规模验证 v4 至 v5 迁移、分页、搜索、编辑后的队列引用、收藏、外键与来源查询。

API 26 Pura 90 Pro 模拟器使用独立测试包，生成 48 首合成 WAV。把第一首的 mtime 置零以触发重新读取。按 Phase 3 的安装步骤运行，使用简体中文和全新测试包数据，在 374×827 起始页执行下列命令。维护与窗口回归分开安装，禁止指向正式包。

```powershell
./tests/ViewportSmoke.ps1 -Maintenance
```

- 默认样式下手动验证艺术家编辑，重扫结果依次为更新 1 / 跳过 47 和更新 0 / 跳过 48，两轮失败均为 0。备份后再次改名、播放、确认恢复，艺术家回到第一次编辑值。验证重复备份及再次恢复。
- 使用 -DarkLarge 构建后，自动化验证艺术家编辑、两次扫描、收藏、备份、取消收藏、确认恢复，收藏及编辑内容均恢复。目录缺失与跳过策略有 Hypium 覆盖。
- 待实机验证 API 22 与 26 授权失效、目录新增和移除、生产库升级、大库时延、低存储空间、损坏快照及回滚中断。需在测试素材上比较前后文件内容，验证系统面板、蓝牙及后台播放。测试包内的本地 WAV 不涉及真实文件选择器授权。
- 深色及 1.3 倍字号的独立包完成七次尺寸切换回归，首项保持第 8 首，Sample 01 从 0:03 推进至 0:22。中英文资源各 102 项，键名一致。

## 播放页重设计 · 未发布

主包仍为 0.5.0（5），compatible 22、target 26。assembleHap 成功，Hypium 32 项通过，无失败和忽略，覆盖安全区逐边合并、封面高度预算、API 26 分支和降级。assembleHap.log 有 102 条 ArkTS 文件告警，其中 3 条来自已加运行时版本判断的材质调用。Node schema.mjs 五档规模通过。node tests/contrast.mjs 按 sRGB 通道混合计算封面着色最不利情况下 ink 主文字对比度，浅色 8.74、深色 9.72。此计算不评价材质内部渲染或禁用控件。

本次探针改用 48 首带单色内嵌封面的合成 MP3，仍使用独立包名。BuildViewportProbe.ps1 -DarkLarge，使用 API 26 Pura 90 Pro 模拟器，分别全新安装运行 ViewportSmoke.ps1 -Maintenance 与 ViewportSmoke.ps1。维护流程验证保留编辑、首次更新 1 首、跳过 47 首，二次跳过全部 48 首及备份恢复收藏。测试脚本对暂未出现在界面树中的节点最多重读 3 次。

真机待测 API 22 安装和降级、系统沉浸材质实际观感、节能切换、长标题多艺术家、真实折叠与开孔、长时间同步歌词和 GPU 功耗。探针覆盖布局约束，不模拟物理折叠和真实系统安全区。
最终窗口回归通过，内嵌封面节点可见。七次切换列表首项保持第 8 首，Sample 01 从 0:03 播放到 0:22，双栏歌词与队列互切和桌面三栏断言通过。

## API 26 选择器回归

Pura 90 Pro x86_64 模拟器 7.0.0.107，独立包指定 FOLDER 和单选仍打开最近 / 浏览，指定初始 Download 目录也无路径确认。修正后检查 folderLimit 和 importFiles 存在，点击文件入口可打开系统选择器，未选取任何用户文件。Hypium 33/33，主包构建成功，102 条 ArkTS 文件告警，pack.info compatible 22 / target 26。待 API 26 手机真机验证路径页、取消、目录返回和授权扫描。此次未重跑窗口和维护回归。

## 未发布 · 整体界面与体验更新

以下为本轮最终工作区实际取得的主机结果，不代表上一节或更早设备记录已覆盖新界面。

| 验证项 | 结果与边界 |
| --- | --- |
| Hypium | `test_result.txt` 记录 `Tests run: 33, Failure: 0, Error: 0, Pass: 33, Ignore: 0`。覆盖范围沿用前面已有用例，本轮未为导出、统计页或新导航新增设备自动化 |
| assembleHap | `entry:assembleHap` 成功，0 构建错误。最终主包 unsigned 为 1,138,755 字节，自动签名开发包为 1,187,636 字节；仅本地验证使用，未发布。`pack.info` 为 `com.aetherwish.starlight` 0.5.0（code 5），`compatible 22 / target 26`，phone/tablet，Stage entry |
| ArkTS 告警 | 最终主包构建日志有 127 条 `ArkTS:WARN File` 文件级告警，涉及异常处理、系统能力和新增只读元数据读取；其中新增 `TrackDetails` 对 API 26 `encoder` 的访问有运行时版本保护与低版本回退，不将告警数等同于零告警或已验证所有设备 |
| Node 24 SQLite | `node tests/schema.mjs` 五档规模通过，覆盖 v6 歌单描述的默认值/写入及既有迁移、分页、队列、收藏、备份恢复语义；属于主机测试，不是设备升级或性能实测 |
| 对比度 | `node tests/contrast.mjs` 通过。按既有 sRGB 混合模型计算最不利封面着色下主文字对比度：浅色 8.74、深色 9.72；不覆盖材质内部、次要文字或禁用控件 |

### 本轮尚未验证

- 未在真机或模拟器安装本轮新包进行端到端验收。底部四页、迷你播放条左右滑切歌、宽窗完整播放页、设置页迁移入口、新统计页和新信息卡仍需逐项检查实际渲染与操作。
- 未验证真实设备上的 v1–v5 曲库升级到 v6、既有歌单描述默认值、升级中断恢复，以及 v6 快照的覆盖备份和恢复；仅主机五档与单测验证。
- 未验证 M3U8 导出在真实系统保存界面的选位、取消、重名处理、写入失败和低存储表现，也未把导出的歌单交给其他播放器验证 URI 路径或跨设备可用性。导出不复制音频，原文件不变。
- 未验证 API 26 真实文件或编码器标签覆盖率、API 22–25 的低版本 `customInfo` 回退、缺失字段显示、元数据读取性能和长时间打开失败后的资源释放；AVMetadataExtractor/媒体标签能力以设备实现为准。
- 未验证 API 22 真机、API 26 以及六组窗口尺寸下的新页面重排、暗色、1.3 倍或更大字体、英文、长标题、多艺术家、软键盘与安全区遮挡；旧视口/维护记录未在本轮重跑，不能替代新界面回归。
- 未验证减少动态效果和电源模式切换、省电降级时流光停止、GPU 功耗与长时播放稳定性；统计页在真实大库的查询延迟、最近添加顺序和展示正确性也未实测。

## 未发布 · 系统媒体控件与半模态面板

以下为本轮最终工作区实际取得的主机结果，不代表设备已验证新行为。

| 验证项 | 结果与边界 |
| --- | --- |
| Hypium | `entry/.test/default/intermediates/test/coverage_data/test_result.txt` 记录 `Tests run: 35, Failure: 0, Error: 0, Pass: 35, Ignore: 0`。新增 `SystemMedia` 两项：`lrcTextUsesCentisecondsAndOffset` 验证标准 LRC 文本、翻译行、偏移扣除与负时间钳制；`lyricTextAtFollowsOffset` 验证系统当前行随偏移与位置变化。其余 33 项沿用既有用例。 |
| assembleHap | `entry:assembleHap` 成功，0 构建错误。最终主包 unsigned 为 1,186,271 字节，自动签名开发包为 1,230,923 字节；仅本地验证使用，未发布。`pack.info` 为 `com.aetherwish.starlight` 0.5.0（code 5），`compatible 22 / target 26`，phone/tablet，Stage entry。 |
| ArkTS 告警 | 最终主包构建日志有 123 条 `ArkTS:WARN File` 文件级告警（上一轮 127 条），涉及异常处理、系统能力和只读元数据读取；新增 `CoverLoader`/`SystemPlayback` 的告警属于函数可能抛异常提示，相关调用方已有 `catch` 或 `limited` 降级。不将告警数等同于零告警或设备已验证。 |

### 本轮尚未验证

- 未在真机或模拟器安装本轮新包。通知页/控制中心在上一首、下一首、暂停/恢复、seek 下是否始终保留控件、标题/艺术家/专辑/封面是否即时同步，以及 `singleLyricText` 是否被目标系统控制中心渲染、刷新频率是否合适，均需在支持 AVSession 的设备上复测；无封面、无歌词、标签读取失败与切换不同编码文件的降级也未实测。
- 未验证 `AVMetadata.mediaImage` 接收 512 像素 `PixelMap` 在目标系统上的显示效果、内存释放时机与长时间播放后的泄漏情况；封面提取与播放并发时的实际耗时未测量。
- 未验证半模态面板（歌曲操作、队列、曲目详情、歌单操作）的弹出/拖动关闭/返回键/遮罩点击、`onDisappear` 状态复位、关闭后歌词缓存恢复，以及迷你播放条与播放页入口的队列面板交互；未在暗色、1.3 倍或更大字体、英文、六组窗口尺寸下重新截图核对。
- 未验证播放页上一首/播放暂停/下一首等按钮在真机上的像素对齐与不同圆角/DPI 渲染；新增 `ic_public_more_list.svg` 为按“三点”描述补充的资源，未与官方图标逐像素比对，也未在暗色与放大字体下核对可读性。
- 未运行设备端 `ViewportSmoke.ps1` / `PlaybackSmoke.ps1`；旧脚本未包含本轮半模态面板与系统媒体元数据断言，不能替代真机验收。

## 未发布 · 原生组件与沉浸光感

以下为本轮最终工作区实际取得的主机结果，不代表设备已验证新界面与材质表现。

| 验证项 | 结果与边界 |
| --- | --- |
| Hypium | `entry/.test/default/intermediates/test/coverage_data/test_result.txt` 记录 `Tests run: 36, Failure: 0, Error: 0, Pass: 36, Ignore: 0`。新增 `AdaptiveWindows.immersiveMaterialSupport`：API 22/25、设备能力不支持、减少动态效果、省电均返回 false，API 26/27 且能力支持、未降级时返回 true。其余 35 项沿用既有用例。 |
| assembleHap | `entry:assembleHap` 成功，0 构建错误。最终主包 unsigned 为 1,264,933 字节，自动签名开发包为 1,313,506 字节；仅本地验证使用，未发布。`pack.info` 为 `com.aetherwish.starlight` 0.5.0（code 5），`compatible 22 / target 26`，phone/tablet，Stage entry。 |
| ArkTS 告警 | 最终主包构建日志有 159 条 `ArkTS:WARN File` 文件级告警（上一节 123 条）。新增部分为 API 26 材质的版本提示：`systemMaterial` 19 条、`uiMaterial` 4 条、`ImmersiveStyle` 3 条，`ImmersiveMaterial`/`materialColor`/`lightEffect`/`THIN`/`THICK`/`REGULAR` 各 1 条，均在 `glassEnabled` 运行时门控后调用；另有 4 条 if/else 玻璃分支复用同一 `.id()` 的重复组件 ID 告警（`sort`、`closeLists`、`miniPlayer`、`libraryPane`），属提示性告警，未删除测试依赖的 ID。不将告警数等同于零告警或设备已验证。 |
| Node 24 SQLite | `node tests/schema.mjs` 五档规模通过（5000/10000/30000 等），本轮未改数据库，沿用既有结果；属于主机测试。 |
| 对比度 | `node tests/contrast.mjs` 通过，浅色 8.74、深色 9.72（按既有 sRGB 模型计算封面着色下 ink 主文字对比度）。不覆盖沉浸材质内部、半透明 `glass_*` 表面上的次要文字或禁用控件。 |

### 本轮尚未验证

- 未在真机或模拟器安装本轮新包。HarmonyOS 7+（API 26）真实设备上的沉浸材质模糊、光照反馈、交互按压效果、半透明着色下的文字/图标可读性，以及深色、英文、1.3 倍或更大字体下的表现均未实测；仅确认构建通过、运行时分支由 API 版本与 `isImmersiveMaterialSupported()` 门控。
- 未在 API 22–25 真机或模拟器验证材质关闭后的实色回退外观与 `uiMaterial` 导入的运行期行为；未验证低版本、减少动态效果、省电模式之间切换时界面即时回到实色分支且不打断播放。
- 未验证曲库 `Search` 输入/清除/键盘提交行为与原筛选状态、滚动锚点的配合；未验证统计页 `Progress` 在各占比与长列表下的渲染；未验证播放页 `SymbolGlyph` 符号在六组窗口尺寸、DPI 与字体放大下的居中、基线与无障碍朗读。旧设备脚本未覆盖本轮改动，不能替代真机回归。
- 未验证大量玻璃节点（歌曲行、歌单行、设置行）在长列表滚动时的 GPU 开销、功耗与发热，也未测量半模态面板叠加材质时的性能；4 条重复 ID 告警对运行无影响，但未在 DevEco 预览/真机上逐页确认无额外副作用。

## 未发布 · 曲库分组和折叠导航

- 主机运行 README 中的 Hvigor test 和 assembleHap，Hypium 实际 37/37 通过，失败、错误、忽略均为 0。分别记录 111 和 160 条 ArkTS 文件告警，HAP 包含 4 条重复 ID 告警，还有可选系统能力、异常处理及高版本 API 提示。pack.info 为 compatible 22、target 26、Release。
- node tests/schema.mjs 在 100、1000、5000、10000、30000 首规模通过，覆盖分组分页、未知专辑、同名专辑、移出曲库、集合搜索与队列一致性。node tests/contrast.mjs 浅色 11.03、深色 11.35，仅验证 canvas 和 ink 的既有模型。
- 测试脚本在复制工程时排除个人签名。运行 tests/BuildViewportProbe.ps1，检查独立包 com.aetherwish.starlight.viewportprobe，使用 48 首应用私有合成音频。只在本地模拟器卸载并重装该独立包。测试机 Pura 90 Pro，使用 UI 树定位，未操作主包和 USB 设备。
- tests/ViewportSmoke.ps1 -Maintenance 通过。编辑后首轮更新 1、跳过 47，第二轮跳过 48，备份、取消收藏、确认恢复及元数据复核通过。该次测试包先于最终的扫描摘要分支合并和面板默认档位调整。
- 浅色下 374×827 → 440×744 → 440×707 → 326×326 → 711×798 → 939×664 → 740×359 → 374×827，首个可见项保持第 8 首，播放时间从 0:03 前进至 0:23。滚动折叠、点击展开、打开与关闭队列通过。脚本已按当前导航移除旧侧栏控件断言。
- 最终独立包使用 -DarkLarge（深色、1.3 倍字体）。原先进入双栏时首项恢复为第 1 首，增加 initialIndex 后，同一组窗口复测均保持第 8 首，进度 0:03 → 0:23。艺人和未知专辑进入集合、返回、新建歌单取消、折叠展开及队列入口通过。另在测试包中新建歌单并保存，经操作面板进入编辑确认名称，修改简介后从详情编辑入口核实回填。
- 未验证 API 22–25 实机、真实握持回调和左右手切换、英文设备、超过 1.3 倍字体、材质支持差异、省电及减少动态效果的实机表现、动画帧率、真实大曲库性能、目录选择和后台中断。窗口断言基于缩放容器和 UI 树，未逐像素核验截断、颜色和动效。未在主包或个人曲库执行覆盖恢复。

## 未发布 · 告警清理回归

- 使用 README 的两条 Hvigor 命令加 --rerun。UnitTestArkTS 和 CompileArkTS 均实际执行，两个主工程日志均为 0 WARN、0 ERROR，Hypium 37 通过、0 失败、0 错误、0 忽略。pack.info 仍为 0.5.0（5），compatible 22、target 26、Release。未关闭检查。独立测试包按设计不带签名，单独构建时有 No signingConfig 提示。
- schema.mjs 五档全部通过，contrast.mjs 浅色 11.03、深色 11.35。Node 24 的 SQLite 和类型擦除实验特性提示不属于 Hvigor 告警。
- 直接引用原生媒体模块 default 的中间方案曾在模拟器出现提取和播放失败，已改用公共模块转出系统 Kit。重新安装干净的 viewportprobe 后，ViewportSmoke.ps1 -Maintenance 两次扫描结果为 0/1/47/0、0/0/48/0，元数据、备份与收藏恢复通过。
- 默认样式 ViewportSmoke.ps1 通过。维护后 Sample 01 已变更艺人，默认艺人分组改断言仍属该组的 Sample 02。专辑、歌单新建取消、内嵌封面、滚动收展、队列和七个窗口尺寸通过，首项保持第 8 首，播放从 0:03 至 0:23。告警清理后未重测深色大字体、API 22–25 实机、耳机拔出、来电、后台长时播放及异常注入。

## 未发布 · 播放体验、更多面板与列表修正

### 本轮已执行的主机验证

- `hvigorw --mode module -p module=entry@default -p product=default test --no-daemon`（内置 API 26 SDK）：BUILD SUCCESSFUL in 6 s 843 ms，`test_final.log` 无 WARN；`entry/.test/default/intermediates/test/coverage_data/test_result.txt` 为 `Tests run: 49, Failure: 0, Error: 0, Pass: 49, Ignore: 0`。新增用例：列表的滑动文字状态（3 项：滑下一首／上一首阈值和位移限幅、方向与边界、两侧进出位置）、`Tuning`（4 项：频段和增益裁剪、频段预设与副本独立、平均折算与序列化往返／异常串回退、显示格式）、`TimerInput`（2 项：非负整数边界、小数／符号／空串拒绝）；`DockScroll` 既有方向用例已随翻转更新。详情 HTML 位于 `entry/.test/default/outputs/test/reports/index.html`。
- `tests/schema.mjs`：PASS 100、1000、5000、10000、30000 五档。覆盖 V1→V7 迁移、解除关联标记插入／重复主键报错／删除、原有队列选择和编辑语义。未连接个人曲库。
- `hvigorw --mode module -p module=entry@default -p product=default assembleHap --no-daemon`：BUILD SUCCESSFUL in 8 s 704 ms，最终编译日志 0 ERROR / 0 WARN。产物为 `entry/build/default/outputs/default/entry-default-signed.hap` 和未签名包；`entry/build/default/outputs/default/pack.info` 仍为 `version.name 0.5.0`、`version.code 5`、compatible 22、target 26、phone/tablet、Release。

以上只证明 TypeScript/ArkTS 编译、单元策略与迁移脚本。系统投播、音量增益实际输出、软键盘避让、半模态实际档位、手势方向及视觉动效均未由主机测试验证。

### 待设备验证（本轮未执行）

- F1：在底部播放条左右划动，检查标题／艺人是否跟手平移、越过阈值滑出并在新快照到达后从另一侧滑入；封面、进度和按钮保持不动；切歌失败或超时复位；快速连划、点击按钮切歌（不应触发滑动动画）、减少动态效果／省电模式和 DarkLarge 仍可辨认。
- F2：「更多」三点入口打开半屏，四项系统图标清晰、歌曲信息仍只读有效；均衡预设／五段滑块／重置及增益 −12..+12 dB／0.5 步进可操作，重启后保留；用真实设备确认 `setLoudnessGain` 是否成功、实际响度是否随增益变化，以及折算均衡是否只是近似（不是独立频段滤波）。在支持投播与不支持的设备分别检查 `AVCastPicker` 面板是否出现、系统音频会话是否正确、选择设备后状态与 `canIUse` 回退文案。横屏、1.3 倍字体、六组窗口尺寸、浅／深色、API 22 与 26 均需复测。
- F3：预设和自定义 1／1440 分钟及非法输入；倒计时显示与归零；开启「播完当前歌曲」时归零不暂停、自然播完不自动下一首、手动下一首／关闭开关／关闭定时／替换队列后清除待完成状态；关闭选项时归零暂停；暂停后恢复、后台冻结后误差和进程结束不恢复。主机单测未驱动真实定时回调。
- F4：逐项打开队列、歌曲操作、更多、定时、歌单编辑，确认真机高度固定半屏且不能再上拉全屏；重命名／删除短菜单按 FIT_CONTENT 显示；查看键盘弹出时保存／取消是否始终可见、长文本／1.3 倍字体时表单中间可否滚动；系统键盘不同高度，以及分屏、横屏和小窗下均需复测。
- B1：对已选手动 LRC、内嵌歌词及授权目录同名 LRC 分别执行解除，确认当前页清空、重启后不自动匹配、曲库内嵌文本未被删除；重新选择 LRC 后恢复并可调偏移／对齐；其他歌曲与备份快照不受影响。需在真实 RDB 上确认 v7 升级与回退。
- B2：本轮主机回归未执行；后续 API 26 模拟器实拍确认手指下滑收起、上滑展开、折叠后显示玻璃质感迷你条与圆形导航按钮（详见下文实拍补充）。触感、其它页面、深色与 CI 以及减少动态效果／省电回退仍未验证。
- B3：后续模拟器实拍确认正常播放页由居中的对称柔光晕取代异常斜楔；双栏、超小窗、深色、1.3 倍字体、减少动态效果与省电静态回退仍未验证。
- B4：进入播放页、切歌（含无间隙自动下一首）、显示／隐藏歌词时，用有封面的歌曲观察封面是否直接出现／保留上一张或短暂纯色占位，绝不应闪应用图标；真实无封面的歌曲只在加载确认后才显示图标；快速连续切歌需确认旧封面不会覆盖新曲，释放 PixelMap 无崩溃。
- B5：后续模拟器实拍确认新建表单点击名称并弹出系统输入法时，底部「取消／新建」完整位于键盘上方；切换多行简介、编辑已有歌单的重命名／简介保存、1.3 倍字体、深色和不同窗口高度仍未验证。

### 后续实机外补充：API 26 Pura 90 Pro 模拟器独立探针（本轮追加）

收到“开虚拟机截图”后，使用本机 DevEco API 26 Pura 90 Pro 无窗口模拟器（TCP 127.0.0.1:5555），安装独立包 `com.aetherwish.starlight.viewportprobe`。仅使用 48 首合成素材的测试库，未启动也未操作主包或个人曲库。HAP 构建和模拟器只用于界面与交互复核，不改变最低 API 22 的兼容声明。

- 播放与增益：修正前新包进入播放页会长时间停在「正在载入」；独立探针副本的临时日志定位到 `setLoudnessGain(0)` 在 `prepared` 状态不返回，导致 `engine.play()` 未执行。根工程加入 `Engine.setGain` 超时并让增益调用不阻塞 `Playback.transition` 后重装，合成曲立即进入播放（暂停图标、进度从 0:03 前进至 1:30，并在 2:00 后自动推进下一首）。增益面板仍显示「此音源不支持响度增益，设置已保存。」，这是模拟器限制被正确提示；真实响度输出、实际设备增益成功路径与无妥协的均衡听感未验证。
- F2 更多：播放中显示三点图标（本地 `ic_public_more_list` SVG）；打开半屏更多面板，四个条目均显示图标（歌曲信息、均衡器、增益调整、投播）；点低音增强后五段滑块值为 +6／+4／0／−1／−2 dB；增益面板显示 0 dB、−12..+12 刻度、说明与受限提示。未逐一点击全部预设、重置、拖动增益滑块或重启核对偏好。
- 投播：点系统投播条目实际打开 Huawei 系统「投播至」面板，列出当前合成曲和「本机 (emulator)」。没有真实接收端，连接、路由与双端同步未验证。
- F3 定时：半屏定时面板可见预设、自定义分钟输入、结束开关；输入 25 并打开「倒计时结束播完当前歌曲」后开始，主播放页显示 24:59 并随进度变为 24:58，随后打开面板关闭定时成功。未等待 25 分钟或整首自然播完，归零后不暂停且不自动下一首的真实时序仍未验证；主机策略单测只作补充。
- B1：歌词空态与「歌词关联」菜单可见；无歌词时「解除关联」置灰、「更换 LRC」可用。合成探针曲目没有可用 LRC，未实际绑定再解除／重新绑定，也未覆盖内嵌和目录同名来源；因此前后端逻辑仍以主机测试与代码审查为主，待有歌词可用素材的设备复测。
- B2：在曲库中手指上滑（内容前进）只滚动列表，底部栏保持展开；手指下滑（内容回落）后收起为圆角迷你条加独立圆形 `expandNav`，按钮显示返回曲库图标，点它重新展开。新的折叠方向与 README 一致（下滑收起、上滑展开）；触感反馈、其它页、深色、减少动态效果或省电以及 API 22 未验证。
- B3／B4：修复后正常播放页实拍显示封面对称柔光与阴影，早先右侧旋转斜楔已消失，播放和切歌时没有看到应用图标占位。截图只能确认静态瞬间，不能证明快速切歌、隐藏/显示歌词或异常无封面歌曲时绝无单帧闪烁；多尺寸、深色、减弱动效与性能影响未复测。
- B5：`RESIZE_ONLY` 验证通过界面截图：歌单新建面板点名称弹出 OSD 键盘后，面板上移／压缩至键盘上方，底部「取消／新建」完整可见，输入内容可读；此前 `TRANSLATE_AND_RESIZE` 的截图确实遮住底部按钮。多行简介输入时是否遮挡当前光标、编辑已有歌单的重命名／修改简介保存、1.3 倍字体、深色、横屏和小窗仍未完整验证。
- F1 与 F4 其它面板：未对迷你播放条切歌的文字平移做逐帧或触控验收；队列与歌曲操作面板的浅色竖屏外观此前由代码与静态审阅支持，本轮未逐一打开截图复核。深色、1.3 倍字体、英文、六组窗口尺寸、分屏和 API 22 真机均未在本轮模拟器重跑。
- 最终主机复核：`hvigorw --mode module -p module=entry@default -p product=default test --no-daemon` 9 s 8 ms 成功，Hypium 49 通过／0 失败／0 错误／0 忽略；`tests/schema.mjs` 五档 PASS；`assembleHap --no-daemon` 8 s 699 ms 成功，0 ERROR／0 WARN，最终 HAP 为 1.5 MB。`pack.info` 复核仍为 0.5.0（5）、compatible 22、target 26、phone/tablet。

## 未发布 · 播放、检索与统计复核

主工程运行 README 的 test 和 assembleHap，均成功，最终两份 Hvigor 日志无 WARN、ERROR。Hypium 报告 53 项通过，失败、错误、忽略均为 0。pack.info 为 0.5.0（5），compatible 22，target 26，Release，phone/tablet。tests/schema.mjs 在 100、1000、5000、10000、30000 首全部通过，新增跨页定位、歌单名搜索、随机相邻条目检查。Node 提示 sqlite 与类型剥离为实验功能。contrast.mjs 输出 base 11.03、dark 11.35，未覆盖所有封面衍生色。

只操作 API 26 Pura 90 Pro 本地模拟器的 com.aetherwish.starlight.viewportprobe，使用 48 首应用私有合成歌曲。BuildViewportProbe.ps1 及 -DarkLarge 构建成功。独立包未签名，暗色测试注入的 EntryAbility 字体设置有异常处理告警，OHPM 创建跟踪目录有 EPERM 提示。未安装主包，未操作 USB 设备。

- 干净普通包运行 ViewportSmoke.ps1 -Maintenance。编辑后两次增量扫描分别为 0/1/47/0 和 0/0/48/0，备份、移除收藏、确认恢复及编辑标签检查通过。
- 初次窗口脚本在导航已展开时仍要求 expandNav，检查 UI 树后改为按实际状态判断。第 9 首为可见首项时出现定位按钮，点击后第 1 首可见且按钮消失。
- 常规和暗色 1.3 倍字体分别通过 ViewportSmoke.ps1。在 374×827、440×744、440×707、326×326、711×798、939×664、740×359 和回到 374×827 的过程中滚动锚点保持第 9 首，播放从 0:03 推进到 0:22。分组进出、歌单表单、迷你条和队列打开关闭通过。这是控件树与行为检查，未做逐像素视觉验收。
- 暗色测试包强停重启后 Sample 01 在 0:22 暂停，队列第二项存在，迷你条无 miniNext，今日统计为 1，右上角搜索按钮打开 query 输入框。

### 尚待验收（按需求编号）

1. 华为分享实际交付、控制中心及实况窗双向命令，API 22–25 降级。
2. 真机各容器解码、封面、标签及 TTML 实时高亮。当前支持常见平级时间标签。
3. 预载失败回退、定时结束、淡入淡出实听与间隔波形测量。未验证采样级 gapless。
4. 真机授权目录侧载歌词、失权、增量新增歌词和坏文件保护。
5. 大曲库快速滚动时的缩略图内存峰值和缺图回退。
6. 跨午夜、星期、年界的统计及多歌单成员变动。
7. 不同封面取色、默认回退及各场景对比度。
8. 真机高解析音源数值准确性和 Hi-Res 标签显示。
9–10. 滑动方向、边界、嵌套歌词滚动和封面平移动画实机手感。
11. 开启自动续播、断权及旧队列升级。
12. 队列手柄排序、删除、随机切换与不中断播放。
13–16. 分栏横滑冲突、收藏跨页、关于面板和异形封面视觉复核。
17. 歌单、收藏、艺人和专辑详情跨页定位、短暂高亮与平滑滚动。
18–20. 空态错误提示、歌单搜索交互、深分页返回位置及不同设备光感材质。

## 未发布 · 第二轮逐项验收

最新结论以 [20 项验收表](FEATURE_CHECK.md) 为准。此前「尚待验收」是第一轮快照。主工程 Hypium 55 通过，0 失败、0 错误、0 忽略。schema.mjs 五档通过，contrast.mjs 为 11.03 / 11.35。主包 assembleHap 与 test 均无 WARN、ERROR。独立包按设计无签名，OHPM 在沙箱内有跟踪目录 EPERM 提示，暗色注入代码有异常处理提示。

### 本地模拟器复现

1. 用 README 的环境变量，在项目根目录运行 ./tests/BuildViewportProbe.ps1。仅在本地模拟器清理并安装 entry/build/viewport-probe/entry/build/default/outputs/default 下的独立包，先核对 pack.info 为 com.aetherwish.starlight.viewportprobe。启动 EntryAbility，使用默认中文界面。不得在主包运行恢复。
2. 普通包使用 48 首合成音频。执行 ./tests/ViewportSmoke.ps1 -Maintenance，重新启动独立包后执行 ./tests/ViewportSmoke.ps1。
3. 用 ./tests/BuildViewportProbe.ps1 -Features -DarkLarge 构建 64 首测试库，需要 FFmpeg 支持 FLAC、Vorbis、Opus、AAC、AMR-NB 编码。重新安装干净独立包后运行 ./tests/FeatureSmoke.ps1 -Screens。测试覆盖 24 bit FLAC、TTML、队列、短窗和 AMR。截图仅存本地 entry/build/screens，不加入发布包。测试宿主顶部尺寸按钮和外围黑边不属于应用。
4. 单独构建 ./tests/BuildViewportProbe.ps1 -Features -SessionProbe，安装干净独立包，播放 Sample 01，等待 4 秒。注入代码只调用该测试会话自己的 controller，发出单曲循环和红心命令，再读取 AVPlaybackState。此模式会改变测试队列播放模式，不和普通脚本混用。
5. 额外检查同名歌词、无图、分享面板、设置开关、前后周期、16 组汇总、跨页定位、睡眠计时、退出后重启。只操作 UI 树中可唯一定位的测试控件，不选择真实接收方。
