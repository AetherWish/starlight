# 架构与所有权（0.7.0）

## 列表操作与输出设备

SelectionBrush 在勾选框按下时记录起点和目标状态，滚动容器接管纵向滑动，按经过的索引区间更新选择。靠近上下边缘时定时滚动，松手、取消或组件消失时停止。手账根据实际行位置计算命中，其他列表使用 Scroller.getItemIndex。队列选择使用条目 ID，创建歌单时才取曲目 ID。

CreatePlaylistRow 由歌曲操作和队列共用。Collections.write 在同一事务内使用新歌单返回的 ID 按顺序批量写入去重后的曲目。

SystemPlayback 读取 AVSession 输出信息及音乐路由。活动播放器的设备变化经串行命令更新输出名称，预加载及旧播放器回调不能覆盖当前输出。页面只读取播放快照，设备名不写入日志和数据库。

## 星光手账

Services 注入共用的 Store，PlayerViewModel 将播放快照转给 JournalViewModel。只有曲目或时长改变、标记写入或删除才更新进度点。搜索与分组查询用请求序号丢弃迟到结果，每页读取 51 项，展示 50 项。编辑器仅保存当前编辑目标和输入。关闭或切换目标后清空输入。写入时从目标取曲目 ID、原始毫秒时间和可选终点。

手账标签页与本曲面板共享 JournalViewModel。showTrack 暂存主页页码和滚动位置，本曲查询固定使用当前曲目和空筛选，关闭时恢复主页。切歌递增 epoch 并收起提示，异步写入只为相同播放代次展示提示。写入返回的自增 ID 决定快捷编辑和撤销目标。同一毫秒可以有多条记录。MomentNotice 在播放页音质行替换显示信息，通知超时或切歌后不再提供撤销。切歌关闭本曲面板并清空本曲选择。

Index 在各窗口尺寸统一用半屏面板编辑时刻。底部避让空间放在滚动内容末尾。「时刻」和「手账本」共用标题、分栏与多选工具栏。切换分栏时清空选择。选择项按当前对象类型存储 ID，手账本 ID 和时刻 ID 不混用。全选和时刻列表共用 MOMENT_FILTER，全选每次查询最多 500 个 ID。批量变更在单次事务中每组最多处理 300 个 ID。本曲删除及收录在 SQL 中再次限定 track_id。

时刻搜索按字面量匹配曲名、标题与笔记。本曲限定 track_id，按播放位置排序。主页按创建时间倒序排列。颜色 -2 表示全部，-1 表示无颜色，0 起为具体色。心情 -1 表示全部，0 表示无心情，1 起为具体表情。两个筛选取交集。末页按偏移和行数计算总数，其余页复用筛选条件查询总数，过期请求不更新界面。手账本列表和全选通过 BOOK_FILTER 共同匹配名称。选择目标手账本时单独使用 bookQuery，不覆盖时刻搜索。

Playback.playMoment 在已有串行命令里执行。同曲播放或暂停时直接定位，加载中更新待定位位置，完成或错误状态重新打开。跨曲通过 Repository.momentEntry 确认在库、尝试激活授权并只读开关文件。队列按当前条目、后方第一项、队首方向第一项的优先级复用；无匹配时事务插入当前项之后，提交后读取条目。保留原顺序、下一首标志和播放模式。已进入事务的插入不会因后续点击回滚。

load 设置一次性目标，prepared 时优先于断点并限制在实际时长内。引擎直接接收 seekDone，避免等待同一个串行队列。2.5 秒超时走播放错误清理路径。旧播放器回调检查实例，回听同时检查请求代次和曲目。跨曲命令返回只表示已受理，后续解码失败由播放快照报告。文件预检无法保证解码成功。

LibraryViewModel 的 BrowseCache 对全部歌曲、艺人、专辑、文件夹、收藏各保留最近一页，分组详情与自建歌单详情共享一个槽位。按 Filter 和页码匹配，复用每页最多 50 项、总数、索引与翻页游标。歌单摘要单独记录加载状态，空结果也有效。关闭歌单详情不读取全部歌曲。写操作、扫描和恢复会使分页缓存失效。封面沿用 CoverLoader 的限额与独立副本，扫描和恢复时清理，过期解码不能回填。

单 entry、Stage、MVVM + Repository。application/EntryAbility 创建 Services，生命周期内只有一个 Playback。AppStorage 提供组合根引用与窗口避让尺寸。组件销毁解除订阅，窗口变动只改变布局。退出时先取消导入、等待事务和播放器清理，再关闭 RDB。

| 层 | 已实现边界 |
| --- | --- |
| View | pages/Index 为应用壳，组合 feature_library、feature_playlist、feature_stats、feature_settings 与 feature_player 页面。列表用 IDataSource 和 LazyForEach |
| ViewModel | LibraryViewModel 管理游标、忙碌、导入、导出和统计状态；PlayerViewModel 订阅 Snapshot、维护歌词/队列/详情请求并转发命令 |
| 领域服务 | Importer 协调授权、扫描、写批次。Playback 串行调度引擎、系统会话、队列与断点 |
| 仓储 | Repository 实现 IMusicRepository 和 IPlaybackQueue。Store 串行化库操作，防止播放检查点插入导入事务。Settings 实现 ISettingsRepository |
| 平台适配 | LocalFile 实现 IMediaSource，Reader 实现 IMetadataReader，Engine 实现 IAudioEngine，SystemPlayback 封装 AVSession 与持续任务 |

## 从选择到入库

选择器返回的 URI 是授权边界。单目录按显式栈遍历，每次由 TaskPool 处理一个目录，忽略符号链接。文件元数据也通过 TaskPool 读取，按顺序释放提取器和描述符。队列中的待扫描路径数取决于目录宽度。读取标题、艺术家、专辑、专辑艺术家、时长、内嵌歌词和可用的 ReplayGain 标签；标签经 `metadata/ExtraTags.ets` 与 `metadata/Tags.ets` 归一化，不解码封面。标题缺失回退到文件名。

每 16 项或末批执行一次事务。有效候选在提交前按根申请只读持久授权，失败时记为临时。正在刷新的批次会完成，取消后丢弃尚未刷新的批次。错误记录原因代码，UI 展示计数。进程中断的扫描下次打开库时标记 interrupted。用户可重新选择同一来源恢复访问。

## 播放生命周期

1. 曲库点歌创建数据库队列快照，试听以单文件运行，不覆盖上次曲库断点。两条路径共用服务和系统会话；切源只调用 `releaseEngine` 释放旧引擎，不关闭系统会话。
2. 用只读 fdSrc 初始化。initialized → prepare，prepared 后恢复可用断点、连接会话、play。`SystemPlayback.connect` 幂等：已有 AVSession 时只复用，不重复注册回调或重建控件。以引擎实例隔离旧回调。出现错误、恢复曲库和销毁时才调用 `release` 关闭引擎与系统会话，并在 finally 关闭文件。
3. timeUpdate 推进进度并更新当前歌词行。约每 5 秒以及暂停、跳转、切歌和正常销毁时保存曲库检查点。重启不自动发声。距结尾不足一秒时从头开始。完成后顺序推进，队尾保留重播。
4. 系统命令复用同一串行入口，回调动态分派到当前引擎，不捕获旧引擎；停止按暂停处理，输出移除和中断采取保守暂停。系统集成失败提示受限。`SystemPlayback.update` 在切歌加载阶段即推送新标题、艺术家、专辑、时长与播放状态，后台任务在 playing/loading/completed 期间保持，暂停/空闲才停止。`Playback.sync` 在加载、状态变化、跳转、变速和标签编辑后同步系统媒体信息。封面由 `media_session/CoverLoader` 只读提取（最大边 512 像素），以票据丢弃过期结果并在替换或关闭时释放 PixelMap。歌词由 `Playback` 通过共享 `LyricsStore` 读取，`Lrc.lrcText` 生成标准 LRC 文本，`applyLyric` 仅在当前行变化时推送 `singleLyricText`；手动选择 LRC 或调整偏移后 `PlayerViewModel` 调用 `Playback.refreshLyrics`。`AVMetadata.lyric`/`singleLyricText` 分别为 API 10/17，低于本项目 API 22 下限，无需版本分支；未启用 API 23 的桌面歌词接口。

## Phase 2 扩展

- LibraryViewModel 持有当前 Filter 和分页游标。feature_playlist/Collections 封装歌单和收藏写操作，PlaylistPage 只发送意图。普通查询和队列共用数据库层 selection()，排序取有限列集合，用户输入只作绑定参数。选定歌单的手动移动操作切回歌单顺序。
- Playback 继续串行处理编辑、点选、切换和检查点。队列页每次读取 40 个条目，按队列 ID 操作，保留正在播放的条目。Policy 负责边界、优先播放下一首、单曲循环和随机选择。随机避免连续重复，保留最近 256 个位置供上一首返回。队列编辑后清空随机历史。模式存于 Preferences。
- 定时器属于 Playback，单实例，用截止时间计算剩余秒数，支持预设分钟、1–1440 的自定义整数分钟和「倒计时结束播完当前曲」。到期后默认暂停；开启该选项且正在播放／加载时只记录 `waitingFinish`，等当前曲自然 `completed` 时清除标记并阻止自动下一首。关闭开关、取消定时、手动切歌、清空队列和销毁均清除待完成状态。切换歌曲和页面保留倒计时；后台进程若被系统冻结，回调可能延迟。没有为定时额外申请常驻能力。
- LyricsStore 通过 TaskPool 读取受限大小的文本。Lrc 实现 ILyricsParser，解析多标签、文件偏移和同时间译文，预留罗马音和逐字字段。PlayerViewModel 以请求序号和音源 URI 丢弃过期结果，通过二分查找定位歌词。曲库与歌词共用 Rows 和 LazyForEach。

## 界面分层与导航（未发布）

`feature_library` 管理曲库查询、试听和筛选；`feature_playlist` 管理歌单与收藏；`feature_stats` 只读展示统计；`feature_settings` 收纳本地试听、导入与管理曲库、扫描、备份恢复和外观/动态效果；`feature_player` 提供迷你播放条和完整播放页。具体页面与 Button、列表条目只渲染可观察状态和发送命令，不创建 AVPlayer，不持有或写入媒体文件。导入、目录选择和维护的入口在设置页，曲库页保留点歌、试听、搜索和筛选。

`pages/Index` 持有 Services 和界面状态：底部保留曲库、歌单、统计、设置四页，除完整播放页和独立关于页外，底部显示迷你播放条。播放条左侧滑下一首、右侧滑上一首，只调用 Playback 队列命令；滑动期间专辑图、标题与艺人作为同一组跟手平移，越过阈值后整体滑出，新快照到达后从另一侧滑入，只有播放／队列按钮不位移。减少动态效果或省电时直接切歌。完整播放页覆盖底栏。宽窗曲库页可同时显示完整播放页，切换标签或展开播放时同步更新分栏状态；窗口尺寸只改变布局。`aboutToDisappear` 清定时器并解除播放订阅，服务生命周期仍由应用层管理。

半模态面板：`pages/Index` 根节点以 `bindSheet` 绑定歌曲操作面板（`library.manager` → `SongManager`），内容区绑定队列面板（`player.panel === 'queue'` → `QueueSheet`）；`PlayerPage` 的外层根 `Stack` 绑定「更多」面板（`showInfo`），内层满尺寸 `Stack` 单独绑定定时面板（`showTimer`），避免同一组件多个 `bindSheet` 冲突，`PlaylistPage` 歌单卡片绑定重命名/删除操作面板（`manageId`）。队列面板的 `onWillDismiss` 和 `onDisappear` 都调用幂等的 `player.dismissQueue()`：只有处于队列状态时才关闭并安排延迟恢复歌词，避免点击遮罩时状态竞争导致二次弹出。迷你播放条和播放页的队列按钮调用 `player.showQueue(1)`，由 `Index` 弹出面板。歌词保留为播放页内的完整内容视图（含宽屏双栏），不改用半模态。歌曲旁操作入口使用 `ic_public_more_list` SVG 资源，经 `Image.fillColor` 跟随主题着色；圆形图标按钮显式 `padding(0)`，图标在固定尺寸的居中 `Stack` 内绘制。

封面主色由当前曲目只读 Artwork 提供。`tint`（封面配色）、`flow`（封面流光背景）和 `reduced`（减少动态效果）保存于 Preferences 的 `appearance` 位掩码；电源模式采样由 Index 每 15 秒进行一次，读不到时按省电保守处理，只影响视觉降级，不打断音频。设置可输入六位 HEX 自定义色，写入 Preferences 的 `themeHex`，以调色板索引 ≥16 传入 `common/Palette.ets`；`accent` 返回自定义背景／控件色，`soft` 生成 0x24 透明底，`onAccent` 按相对亮度决定黑白前景，`accentText` 在自定义色场景返回主题 `ink` 以避免过亮强调色作为文字不可读。柔和光晕仅由 PlayerPage 的 UI 装饰层以两层居中的模糊色块实现（不再旋转），启用条件为有主色、允许流光且未减少动态效果或省电；播放器、歌词和统计查询不随动画帧运行，实际 GPU 负载待设备测量。

## 歌单、歌词、详情与统计（未发布）

- `feature_playlist/Collections` 维护 v6 的 `playlists.description`。编辑名称和描述、增删成员、排序通过既有仓库写队列提交；删除歌单不删除曲库。歌单详情与编辑使用同一可观察模型，当前曲目、收藏和进行中的播放不会因编辑选择而重建。导出按成员位置分页读取，LocalFile 将 UTF-8 文件写入独立临时目录，关闭后将应用文件 URI 交给系统分享。导入只打开用户选择的 M3U8，按 URI 分批匹配现有曲库，在同一事务中写入歌单和成员。详细格式和兼容性见 [API 兼容清单](API_COMPATIBILITY.md)。
- `PlayerViewModel` 按音源 URI、请求序号与操作代次丢弃过期的歌词、队列页和元数据结果，关闭详情或切歌后旧回调不能覆盖当前状态。歌词仍只读用户授权文件。播放页「更多」以半模态面板展示，调用 `TrackDetails`：只读打开描述符，用 AVMetadataExtractor 提取字段，按 SDK 版本条件读取编码器标签，失败显示占位；随后在 finally 释放提取器并关闭描述符，不写媒体文件。
- `LibraryStats.readStats` 用只读 SQL 按 `in_library = 1` 统计曲目、收藏、去重总时长、艺术家、专辑、歌单及最近添加，艺术家按曲目数降序取前五；不写库、不计播放次数。歌单成员查询排除已移出曲库的曲目。`StatsPage` 以 `libraryTab` 分出「播放统计」「曲库统计」两栏：前者读取 `Periods` 与 History 聚合，支持历史周期；后者读取 `LibraryStats`，二者互不覆盖数据。

## 窗口和页面生命周期

EntryAbility 监听窗口和避让区域变化，解绑后释放窗口引用。Insets 按边取最大像素值。Index 在内容区测量 vp，使用 Layout.ets 的 layoutFor 分派布局。小窗优先 SquareMini，至少 900 × 560 为 Desktop，其余宽度达到 660 或宽度达到 620 且宽高比超过 1.25 时为 DualPane。桌面曲库占 44% 且不超过 620 vp，双栏各占一半。其余按宽度和比例使用 WideCompact 或 Standard。

Services 持有 ViewportMemory，记录歌曲和队列索引、队列页码、播放及歌单滚动偏移、搜索与编辑草稿。响应式界面通过条件渲染或可见性切换适配单栏和并排布局；Index 只更新尺寸与布局状态，播放服务不随布局切换重建。窗口重建时按有效范围恢复锚点。该内存仅在 Services 存活期间有效，进程重启仍走原有播放恢复路径。

## Phase 4 维护操作

LibraryViewModel 协调 Repository、Importer、Playback 和 Store。手工编辑提交后向 Playback 发送标题变化，更新快照和系统媒体信息。增量扫描按源 ID 每页 64 项，文件读取和目录枚举走 TaskPool。比较同一 URI 的大小和非零 mtime，二者一致才跳过提取。扫描按 16 项提交，取消保留已提交批次。每个目录源只保留已访问的数值 ID 集合，完整遍历后每页 128 项核对缺失记录，失败或取消不据此移除歌曲。

备份使用 Store 串行队列。恢复先进入 Playback 命令队列，取消定时、保存断点并释放旧引擎，清理当前条目和随机历史，再进入 Store。完成后重新查询恢复的播放断点，不自动开始播放。

## 播放页视觉层（Phase 4 基线）

Layout.ets 负责尺寸分派、封面预算和 Rhythm 参数。Index 按安全区内的 vp 排列页面。Artwork 独立打开只读描述符，串行提取当前封面，切歌以代次丢弃旧结果，长边缩至最多 1024 像素后保留一张。背景为主色透明度 40/255 到透明的渐变，文字沿用浅深色 ink。无逐帧模糊。PlaybackKeys 用 ArkUI Path 绘制控制符并提供无障碍文案。队列查询附带艺术家，编辑时同步快照。布局不持有播放引擎。

当前未发布界面在此基础上扩展为：曲库、歌单和统计复用响应式内容区；完整播放页把封面主区与播放控件、曲目信息卡、歌词/队列视图分栏重排；设置和备份恢复共用窄/宽布局。封面着色仍由可观察主色驱动，流光、阴影和过渡在减少动态效果或省电模式下停止，装饰动画不持有或创建音源。播放页上一首、播放/暂停、下一首改用 `SymbolGlyph` 系统符号（`backward_end_fill`、`pause_fill`/`play_fill`、`forward_end_fill`），仍保持 `padding(0)` 与固定尺寸居中容器；`PlaybackKeys` 为未接入主界面的旧实验组件。

## 未发布 · 原生组件与沉浸光感

- `common/Immersive.ets` 是唯一的材质入口。`glassEnabled(reduced, saving)` 先经 `Layout.ets` 的 `allowGlass(api, reduced, saving)`（API ≥ 26 且未减少动态效果、非省电），再要求 `deviceGlassSupported()`：`deviceInfo.sdkApiVersion >= 26` 后在 try/catch 内调用 `uiMaterial.isImmersiveMaterialSupported()`。任何一步不满足都返回 false，界面走原有实色分支。纯策略 `glassSurfaceEnabled` 位于 `Layout.ets`，便于主机单测。
- `glassMaterial(depth, interactive, tintColor)` 仅在启用时构造 `uiMaterial.ImmersiveMaterial`：`GlassDepth.Thin/Regular/Thick` 映射到 `ImmersiveStyle.THIN/REGULAR/THICK`，可带半透明 `materialColor`；交互控件设置 `interactive: true` 与 `lightEffect`。`applySheetMaterial(options, reduced, saving, fallback)` 只为 `SheetOptions` 添加 `systemMaterial`，否则写回 `backgroundColor`。
- 页面通过 if/else 生成两个结构相同但表面属性不同的分支，避免在同一节点混用 `systemMaterial` 与 `backgroundColor`/`border`/`shadow`。曲库搜索框、歌曲行、歌单卡片/头部/歌曲行、统计卡片/榜单、设置卡片/操作行、底部导航、迷你播放条与半模态面板均已接入；队列与歌曲操作面板内的列表行使用半透明 `glass_tint`/`glass_accent` 填充以透出面板材质。状态与数据仍由原有 ViewModel 驱动，材质不改变播放或查询逻辑。
- 作用域：通用容器的沉浸材质只在 `Navigation`/`NavDestination` 标题栏或底部 `TabBar` 内有效。`pages/Index.ets` 以 `Navigation(this.host)` 的 `title` builder 承载整个 `workspace()`（`barStyle: STACK`、`height: '100%'`、隐藏返回键），内容区为空；主题开关 `ohos.arkui.UIMaterial.state=enable`。因此 `workspace` 内的 `GlassModifier` 均在允许作用域，不再因越界静默失效。该宿主只负责材质作用域；歌单详情等二级状态由 `workspace` 根 Stack 的 `playlistOverlay` 承担，不走原生 path 栈，避免标题栏宿主被下层页面挂起。返回后只清理详情标记、复位筛选并保留播放器与材质节点。
- 底部胶囊把 `GlassModifier` 施加在实际接收触摸的根节点：迷你播放条和底部导航分别用 `RectShape` 裁成 32／34 vp 圆角，折叠导航按钮用 `CircleShape` 裁成圆形；内部按钮和手势事件由材质宿主承接，因此 `interactive: true` 与 `lightEffect.color = Color.White` 能触发 API 26 系统材质的光随指动。两条底部表面继续使用无 `materialColor` 的透明 Regular 材质。迷你播放条存在面向全屏播放页的共享封面 `geometryTransition`，`Index.playerTransitioning` 在进出播放页的 320 ms 内让 `playerSharedTransition` 暂时取消外框裁切，避免截断飞行封面；普通滑动仍保留既有裁剪。低版本、减少动态效果、省电或运行时不支持沉浸材质时不创建材质节点。
- `workspace()` 改用底部对齐的 `Stack`：`contentArea` 占满安全区内的全部高度，迷你播放条与导航作为后续兄弟节点覆盖其上，并排布局左侧曲库也以同样结构叠放 `dock()`。因此系统材质采样的是真实列表行；`bottomChromeClearance()` 按普通／紧凑、展开／折叠、详情单迷你条、并排导航及全屏播放器给出尾部滚动余量，经 `bottomClearance` 传给曲库、歌单、统计、设置和成员管理列表及悬浮定位按钮，保证最后一项可滚到控件上方。

## 未发布 · 详情往返共享转场

- 进入专辑或自建歌单详情时，`Index.startFlight()` 复制被点封面并在 310 ms 内把副本与标题从卡片位置移到详情目标；详情封面和标题在飞行期间隐藏，落位后用 80 ms 淡入真实节点。返回时 `startReturnFlight()` 从详情节点重建同一类临时画面，再由 `DetailBounds` 读取父列表恢复后的目标位置逆向往返。
- 歌单／收藏的父列表一直在详情覆盖层下方，返回时将覆盖层透明度与共享元素位置同步动画；专辑详情会改变 `LibraryViewModel.filter`，返回时直接复用缓存封面副本并调用 `leaveGroup()` 恢复父列表，跳过同步截图和淡出等待，随后以 300 ms 将副本送回原专辑行。`LibraryPage.groupRow()` 与 `PlaylistPage` 的父项都按 `hiddenDetail` 隐藏落点，80 ms 交叉淡入后释放 `PixelMap`。
- 详情层不注册左缘滑动手势。顶部返回、系统返回键与取消进入共用同一套幂等 guard。尺寸变化、播放器切换、页面销毁或提前触摸会按 `flightTicket` 废弃过期回调并释放快照；`reduced || saving` 不创建临时画面，直接恢复父页。

## 0.6.1 · 索引与设置卡片

- `LibraryPage.railHeight()` 从结果区高度扣除 `bottomClearance` 后计算 `#`／A–Z 条目高度；底部余量变化通过 `@Watch` 重算。索引条以负 Y 位移上移半个底部余量，因此位于可见内容区中心而不是延伸到播放条／导航后方。
- `SettingsPage.choiceCard()` 将显示模式、握持与界面旋转合并在同一表面。显示模式与旋转均为“标签＋当前值胶囊 Button＋`bindMenu`”；玻璃分支在带强调色细边框与柔光的外层 `Stack` 中放置透明 Regular 材质内容层，低版本和降级分支继续使用实色卡片与普通细边框。

## 0.6.2 · 主题色输入与卡片顺序

- `choiceCard()` 的玻璃分支恢复与其他设置卡片相同的透明 Regular 材质和普通边界，不再叠加 `glass_accent_strong` 描边与同色柔光；卡片内顺序为显示模式、界面旋转、智感握姿。
- “使用封面配色”开关移到 `themeCard()` 的主题预设和自定义输入下方。`SettingsPage` 的 `showHex` 仅控制是否显示输入区；选择 0–2 预设或开启封面配色时隐藏并清理校验态，点击预设右侧 `customPalette` 按钮后显示，应用合法六位 HEX 后 `showHex=true`、`tint=false`，`player.palette` 保存带 16 偏移的颜色并驱动全局强调色；已保存的自定义颜色重新进入设置页时直接展示输入区。

## 曲库分组与底栏

LibraryViewModel 持有分组或歌曲页。分组列表不能直接启动队列。进入集合后使用同一 Filter 分页和填充队列。Snapshot.trackId 用于曲库、歌单高亮和按 ID 获取当前歌曲，entry 仅识别队列条目。
Index 在四页接收纵向滚动距离。`onDidScroll` 在内容向上移动（手指上划）时为正、向下移动（手指下划）时为负；DockScroll 未折叠时累计正向偏移超过 40 vp 收起导航，折叠后累计负向偏移超过 16 vp 展开，反向输入重置累计。折叠后常规窗口的迷你播放条与当前页圆形导航按钮均为 52 vp（紧凑窗口 48 vp），两者使用同一沉浸表面回退；仅改变导航布局。握持事件随页面订阅和释放，不落盘。播放页采用独立深色渐变与封面着色，控制区直接叠加在背景上。歌单操作面板消失后再打开编辑面板，避免两个面板争用焦点。

## 内联歌词与同名 LRC（未发布）

- 歌词不是独立路由或半模态。`PlayerViewModel.read(false)` 进入 `panel='lyrics'` 后，`PlayerPage` 用 `lyricsOpen` 在同一页切换紧凑标题栏与歌词区：顶部居中显示小号歌名与艺人，歌名超长循环滚动（减少动态效果时可静态省略），艺人超长单行省略；大封面、大标题及艺人隐藏，进度／切歌／功能控件整体上移，下半部显示歌词，右下角提供偏移与对齐按钮。再次点歌词通过过渡动画还原。歌词对齐与偏移是界面或既有 RDB 状态，不创建播放器。
- `LyricsStore.load(uri)`：已存文本（手动选择优先，其次内嵌）→ 若来源记录表明音频位于已授权目录，则 TaskPool `readFolderSidecar` 只读列出该目录并以 `matchSidecarName` 匹配大小写不敏感的同一主文件名 `.lrc`/`.LRC`，再读至多 512 KiB 的 UTF-8；兼容直连音频的同名邻居回退。路径不跨目录、不写歌名、不落日志，单文件授权不枚举目录。`LyricsMatch.ets` 维持纯函数测试；没有新增 RDB 列或依赖。
- 二级歌单详情：`PlaylistPage` 发出 `onOpenList`，`Index.openPlaylistDetail()` 设置 `showPlaylistDetail` 并在 `workspace()` 根 `Stack` 渲染避开安全区的全屏 `playlistOverlay`；进入／退出由 `animateTo` 与 `TransitionEffect.move+OPACITY` 驱动。系统返回与顶部按钮共用 `closePlaylistDetail()`；底栏和迷你播放条由详情层真实遮盖而非销毁，返回后材质继续显示。返回复位筛选 scope `0`（全部歌曲）。

## 未发布 · 播放体验、更多面板与列表修正

- 迷你播放条的 `PanGesture` 在 `onActionUpdate` 中用 `SwipeMotion.slideResistance` 把水平偏移限制到 ±56 vp；`onActionEnd` 达到 ±36 vp 才调用一次 `player.move(dir)`。动画状态机在切歌命令发出后让包含 `Artwork` 与歌名／艺人文字的 `Row` 整体滑出，由 `Index` 传入的 `trackRevision`（来自播放快照 revision）触发 `trackArrived`，新专辑图与标题／艺人从另一侧整体滑入；被拒绝或超时（滑出时长 + 900 ms）恢复原位。`onActionCancel` 和 `aboutToDisappear` 清理状态与定时器。相关纯函数在 `feature_player/SwipeMotion.ets`，不依赖 UI 或播放器。
- 播放页功能栏的「更多」使用系统符号 `sys.symbol.more` 打开 MEDIUM 半模态，顶栏和前三个子页使用圆形图标返回／关闭；这些图标按钮统一为主题 `plate` 实色圆形按钮和普通系统按压态，不叠加交互式系统材质，避免蓝色水波纹。`PlayerPage.morePage` 可切换 `info`（只读歌曲信息）、`eq`（均衡器）、`gain`（增益调整）、`edit`（`SongManager` 的歌曲信息编辑）、`lists`（添加至歌单）、`counts`（同半屏四格播放次数卡片）并可返回列表；列表顺序为投播、歌曲信息、均衡器、增益调整、歌曲信息编辑、添加至歌单、播放次数、分享原音频。歌曲信息由 `PlayerViewModel.inspect()` 通过 `TrackDetails` 异步读取，按 URI/请求号丢弃过期结果；播放次数由 `PlayerViewModel.totals()` 读取四个日历时段并在切歌时按曲目 ID 重新请求。投播以 `AVCastPicker`（audio session、`STYLE_PANEL`、颜色模式 AUTO）作为自定义操作项，`canIUse` 不满足时显示不可用文案，不自行枚举设备。分享继续使用 `SystemShare`，仅文案调整为「分享原音频」。
- 播放来源：`playback_service/Origin.originFor(filter, playlistName)` 根据同一创建队列的 Filter 生成 `PlayOrigin`（全部歌曲、艺人、专辑、歌单、我的收藏、文件夹）及名称；`Playback.start` 接受来源并写入各 `QueueItem`、`Snapshot` 和检查点，`PlayerViewModel` 原样订阅。播放页常态顶栏显示来源（艺人和专辑优先分组名、歌单用保存的名称、文件夹解码末段、我的收藏显示本地化名称），歌词顶栏仍显示歌名／艺人。`QueueItem.album` 由 `tracks→albums` 只读查询随快照传播，供标题长按菜单复制；标题区 `Text` 统一 `maxLines(1)`、`TextOverflow.MARQUEE`，`bindContextMenu` 仅渲染非空的歌名／艺人／专辑复制项，使用 `pasteboard` 写入剪贴板并显示失败安全的短提示。加载态不渲染额外标题。
- 迷你播放条与队列：迷你播放按钮使用 `accent`／`onAccent`，无艺术家但有当前 URI 时显示未知艺术家。`QueueSheet` 通过 `LibraryViewModel.loadLists`／`addTracksToPlaylist` 与 `Collections.addMany` 在同一事务中批量加入歌单（重名曲目跳过）；`PlayerViewModel.queueRemove` → `Playback.queueRemove` → `Repository.removeMany` 批量移除非当前条目并重新压实 `position`。原顺序列表使用 ForEach.onMove，以队列条目 ID 和目标行的全局位置提交重排。侧滑提供跨页指定位置。所有位置调整只改 `position`，`shuffle_rank` 与 `next_mark` 保持条目级不变。随机模式「打乱顺序」调用 `Playback.queueShuffle` 重写全部随机序号；「随机播放顺序／原队列顺序」仍是视图开关。`QueueRow.nextQueued` 来自 `playback_queue.next_mark`，`Repository.marked()` 在自动切歌／预载时选出待播位置，`consumeNext()` 在加载和目标交接后清除本条目标记；`forceNext` 瞬时状态已由持久标记取代。
- `audio_engine/Tuning.ets` 保存增益（UI 步进 0.5 dB、范围 -12..+12 dB）和五段频段（60/230/910/3600/14000 Hz，±6 dB，四套预设及自定义）。`Settings` 把它的紧凑字符串存入 Preferences `tuning`，不写曲库。`Playback` 串行处理设置并经 `applyTuning` 调用 `Engine.setGain`，最终调用 `AVPlayer.setLoudnessGain`；传入值是用户增益加频段平均值（总限幅到系统允许范围）。`Engine.setGain` 用 1.2 秒 `Promise.race` 超时保护，`Playback` 在 `prepared` 中不等待增益调用即启动 `play()`，系统 Promise 不返回时也不会卡住加载或命令队列；超时标记 `gainLimited`。本 SDK 没有面向 AVPlayer 的通用逐频段均衡器，因此界面明确说明频段只折算为平均响度增益；失败标记 `gainLimited`，不假装已改变频响。
- `Playback.timer(seconds, finishCurrent)` 负责倒计时与到期策略；`PlayerPage` 的定时器半屏包含大号居中倒计时（空闲为零态 `00:00`；等待播完显示本地化「等待播完」）、预设、自定义整数分钟、结束开关，右上角用图标关闭，不显示空闲说明。倒计时归零且正在播放／加载时，`waitingFinish` 保持引擎播放，`finishing` 驱动状态文案；自然完成时清除状态且不执行原有自动下一首。`transition` 的其他状态与原有串行播放路径不变。`finishCurrent` 本身也会持久化到本地设置。
- `LyricsStore` 在手动 LRC 缓存之外增加 `lyric_unlinked` 标记（Schema v7）。`detach(uri)` 在同一个 `db.run` 中删除 `lyric_files` 行并写入标记；`load` 首先检查标记，命中返回空集，因而同时屏蔽手动、内嵌和同名目录 LRC，但不删除曲库内嵌内容。`choose` 保存新 LRC 的同一事务删除标记。`PlayerViewModel.detachLyric` 在 URI 与请求号仍有效时清空行、偏移、错误和当前高亮，并通知系统歌词刷新；歌词工具条的 `lyricLink` 菜单提供「解除关联」和「更换 LRC」。
- 半模态：队列、歌曲操作、播放页「更多」、定时器和歌单编辑使用 MEDIUM，`applySheetMaterial` 对 MEDIUM 固定 `[SheetSize.MEDIUM]`，且默认配置不提供全屏档位；`FIT_CONTENT` 保留给重命名/删除等短菜单。歌曲操作与定时输入显式设置 `SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE`；歌单表单改用 `SheetKeyboardAvoidMode.RESIZE_ONLY`，键盘弹出时面板压缩至键盘上方，头部与底部取消／保存按钮留在中间 `Scroll` 之外，滚动区承载输入和 1.3 倍字体溢出。API 26 模拟器实测标题输入时取消／新建按钮完整可见。
- `Index.compactNav` 折叠时显示的导航菜单按钮通过 `new GlassModifier(GlassDepth.Regular, true, undefined, this.glass())` 使用沉浸光感，透明背景和无边框也由同一开关决定；不满足 API/设备能力、减少动态效果或省电时保留原实色表面与细边框。`DockScroll.update` 按 `onDidScroll` 的滚动偏移计算：未折叠时正向（手指上划、列表内容上移）累计超过 40 vp 收起，折叠后负向累计超过 16 vp 展开，反向输入重置累计；详见布局单测。
- 播放页 `coverBlock` 由两层居中的圆形柔光作为封面背后装饰（略带模糊，不旋转、不响应触摸）；圆角、缩放与阴影只施加于内层封面 `Stack`。`Artwork` 在曲目 URI 变化或同组件刷新时保留上一张位图直到新封面就绪，首次挂载加载期间显示纯色占位，不显示应用图标；读取结束且确实无封面才显示应用图标。歌词形态沿用条件布局，隐藏歌词时封面节点会重新挂载，此时加载中仍是纯色占位而非应用图标。模拟器实拍确认正常播放页为对称柔光、无异常斜楔；快速切歌/歌词切换的逐帧闪烁与深色、小窗仍需真机复核。

## 媒体能力与资源释放

common/Multimedia 统一导出 MediaKit 和 AudioKit。引擎仅在媒体核心和 AVPlayer 能力可用时打开音源，初始化失败时先释放播放器再关闭文件。音频事件按能力订阅，保留播放器实例校验。扫描、详情、封面都经 metadata/Extractor 创建提取器。UI 和媒体会话通过 loadCover 读取限额封面，调用方负责释放过期的 PixelMap。偏好读取失败时使用对应默认值，数据库和扫描写入失败继续向上抛出，避免静默提交。

## 未发布 · 预载和播放历史

Playback 独占活动引擎及至多一个预载引擎。仅在开启预载且进入最后 8 秒时尝试准备下一条目。模式、队列、音源变更时释放备用实例。完成回调检查定时停止条件后交接，失败走常规加载。回调通过实例身份区分活动、备用与过期引擎。进入 playing 后写本地历史，暂停续播不重复记录。列表封面通过串行缩略图任务读取，与大图和系统封面分离。

## 未发布 · 界面复核

Index 根据当前封面色和偏好向 AppStorage 的 activePalette 发布色板编号，资源按浅色和暗色分别定义。Artwork 优先用 ColorPicker，失败时读取中心像素。全图按原比例显示，模糊背景填满余白。缩略图保持裁切。高度不足 430 vp 时封面标题改为横排；歌词列表保留顶栏收起入口。双栏在曲库一侧保留导航。

Periods.ets 用本地日历建立左闭右开时间范围。统计每页取 21 项，显示 20 项并据第 21 项决定是否可继续，排序使用次数、名称和分组键。切换维度或日期会使过期异步请求失效。

## 未发布 · 功能迭代（统计、歌词、主题与横屏）

- `LibraryPage` 的非歌单歌曲区由原生 `Refresh` 包裹；`onRefreshing` 调用 `pull()`，仅当 `!model.busy && !playlistMode` 时调用 `model.pick(false, true)` 并等待 `model.importComplete()`，完成后对 `rescanned` 状态提示「曲库已刷新」，最后必复位 `refreshing`。扫描仍走既有 TaskPool、授权与增量跳过路径，不创建播放器。
- 曲库 scope `-4` 仅在 `supportsFolders() && !pickerLimited() && !folderUnavailable` 时显示；分组查询仅纳入授权目录来源中位于根目录下的音频（`root_uri <> uri` 且 URI 前缀匹配），以直接父目录分组，`Repository.groups` 解码并仅展示末段目录名，播放与队列仍使用同一 `selection()`。API 22–25 与文件导入保持隐藏。
- `PlayerPage.landscape()` 仅针对非侧栏直板机横屏：`!side && widthVp >= 540 && widthVp > heightVp && heightVp < 600`。该分支以左侧专辑图、标题与右侧歌词、操作按钮、进度条重排，沿用 `PlayerPage` 的播放入口与安全区避让；并排双栏和超小方屏分支不变。
- `metadata/ExtraTags.ets` 为 FLAC 读取原生 Vorbis Comment，其他格式沿用系统 `customInfo`，`Tags.tagValues` 统一归一化并提取曲目／专辑 ReplayGain 与内嵌歌词；`metadata/Reader.ets` 改用同一 `tagValues`，因此导入曲库与实时播放对 `SYNCEDLYRICS`、`LYRICS`、`USLT`、`©LYR`、`TXXX:` 等标签的识别与 128 KiB 上限一致。`LyricsStore` 的优先级仍为手动／已绑定文本优先于已导入内嵌歌词，其次才查已授权目录同名 LRC；ReplayGain 仅显示，不进入 `Engine.setGain`／均衡计算。
- 外观设置新增 HEX 输入与主题色应用；切换预设或自定义色在 `reduced`／`saving` 时使用 0 ms 过渡，其余 180 ms。统计的两栏与周期选择也使用同一过渡时长；所有强调色都经 `common/Palette.ets` 取得，过亮自定义色作为前景时由 `accentText` 切换为主题墨色。

## 未发布 · 队列滚动、播放背景与歌词工具

- 队列操作栏：`QueueSheet.orderActions()` 在非多选时横向撑满显示 `modeButton()`；随机模式 `Row` 内依次为模式、`shuffleAgain`、`queueOrder` 三个 `layoutWeight(1)` 按钮。模式循环由 `Playback.cycleMode()` 串行调用系统既有 `changeMode` 路径；`shuffleAgain()` 经 `PlayerViewModel.queueShuffle → Playback.queueShuffle` 先 `resetStandby()` 再 `Repository.shuffle()` 重写 `shuffle_rank`，避免旧预载覆盖新随机序。
- 队列精确移动（替代手写拖放）：手写拖动在真机上受 List 滚动竞争与手势边界影响，现已移除相关手势状态机、自动滚动定时器和预览重排。`QueueSheet` 三横线保留单击 `bindMenu` 上移／下移并追加“移动到指定位置…”，长按 320ms 触发 `startMove(row)` 打开 `movePicker`；面板以 1..count 的 Slider、当前“第 N 位 · 共 M 首”、置顶／置底与取消／确认供选择。确认经 `PlayerViewModel.queueMove → Playback.queueMove → Repository.reorder` 只改 `position`，不动 `shuffle_rank` 和 `next_mark`，随后按目标位置 `ceil(position/40)` 切到所在页，因此支持跨分页。
- 清空与移除：确认弹窗由系统 `showAlertDialog` 提供取消／仅保留当前（KeepCurrent，停止并保留当前）／清空所有队列条目（`Playback.clearQueue`）。`clearQueue` 先取消定时、保存断点并清空 `playback_queue` 与 `playback_state`，再调用 `resetToIdle(true)` 释放引擎与系统会话并发布 idle 快照，UI 延迟至弹窗消失后关闭队列。逐行 × 或批量移出通过 `PlayerViewModel.queueRemove → Playback.queueRemove → Repository.removeMany`；`removeMany` 删除所选（包括当前条目 ID），若包含当前则同时删除 playback_state 并重压实剩余位置，再返回 `undefined`。当前项被移除时由 `Playback.queueRemove` 处理：先取 `successorAfterRemoval`（随机按 `neighbor` 逐项查找，顺序模式先下一首后上一首，跳过同批移除项），删除后用 `byId` 读取后继并 `load()`，保留缓存的来源字段；无后继等价清空并 `resetToIdle(true)`。批量移出若包含当前项也走同一逻辑，多选 `selectedCount` 不再排除当前项。
- 播放背景：`SettingsPage.backdropCard()` 保存布尔偏好 `backdropArt` 到 `appearance` 位掩码第 4 位（与 tint/reduced/flow 同组 Preferences）；`Index` 读取并作为 `coverArtBackground` 传入 `PlayerPage`。`PlayerBackdrop` 组件（`feature_player/PlayerBackdrop.ets`）接收封面 URI、尺寸、模糊与遮罩参数，异步加载指定尺寸 PixelMap，generation 防止旧请求覆盖，销毁释放；无法加载时透明露出主题渐变。纯函数 `Backdrop.playerBackdropStops(wash, theme)` 对可用封面取色生成三档渐变，无封面用主题色并在亮色时压暗；`PlayerPage` 背景层在当前封面取色与原图两种模式间切换，不创建播放器。
- 歌词：`Lrc.lineTimestamp(ms)` 生成 `mm:ss.cc`；`PlayerPage.marqueeTitle` 等现有结构保持。歌词 `List` 监听 `onScrollStart` 与 `onScrollIndex`：`beginManualScroll()` 约 380ms 自动滚动保护后置 `manualLyric=true`，显示横中线；根据列表可视高度与首尾歌词实际高度设置可滚动留白，使用 onScrollIndex 返回的中心索引更新 `lyricFocus` 并给该行框选描边，右侧用 `lineTimestamp(line.time)` 显示首时间；点击行 `seek()` 并恢复自动跟随。自动播放行改用字号、字重和透明度突出，不再使用边框框选。`Lrc.parse` 将同时间戳相邻文本合并为 `text` 与 `translation`；`hasTranslation()` 决定右下角译文按钮显隐，按钮切换 `showTranslation`（会话状态）。五级字号通过大 A／小 A 菜单（子项 `selected`）设置 `lyricSize`（会话状态）。偏移图标使用 arrow_up_down.svg，其余工具为 `Image($r('app.media.ic_lyric_*'))` 或系统符号 icon；偏移菜单显示 `offset_earlier_half`／`offset_later_half`（含 0.5 秒）并调用既有 `adjust()` 按歌曲保存；对齐、关联菜单沿用既有逻辑。新增 SVG 图标保持当前色着色，位于 `entry/src/main/resources/base/media/ic_lyric_*.svg`。
- 播放模式菜单：`PlayerPage.modeMenu` 的每个 `MenuItem` 使用 `symbolStartIcon`（`SymbolGlyphModifier` 来自 `@kit.ArkUI`），图标顺序与模式顺序一一对应，当前模式项使用强调色/选中标记；菜单点击调用 `player.changeMode(index)`，与队列模式按钮保持同一状态源。


## 未发布 · 最终按钮去蓝、歌词与流体背景

- `PlayerBackdrop` 为纯装饰绘制层：根据当前封面像素图或主题色生成多组重叠的线性／径向渐变丝带（封面模糊纹理 + 对角高光 + 暗角），无独立圆形光斑，不读取音频或创建播放器。`PlayerPage.coverBlock` 固定高度预算，移除独立光晕装饰，因此切换 `flow` 不会让封面和控件上下跳动。`SettingsPage` 通过 `backdropArt`、`backdropBlur` 与 `flow` 驱动原图／取色和流动效果；无封面时取主题色且亮色压暗。
- 圆形图标按钮（`PlayerPage.circleButton`、`QueueSheet.iconButton`）统一非交互样式，消除交互式系统材质在深色底上的蓝色按钮外观；普通按钮的按压反馈仍保留。
- 内嵌歌词链路：`ExtraTags.extraTags` 对 FLAC 始终经 TaskPool 原生解析 Vorbis Comment，并以原生结果优先合并到 `tagValues`；`LyricsStore` 经同一结果读取歌词。`Lrc.parse` 先去除 UTF-8 BOM，再按 `<tt>`（大小写、命名空间不敏感）或 `<p begin>` 片段分流到 `timedText`，标准 LRC 由 `timedText/lrc` 分支处理；enhanced LRC 行内逐字时间合并为 `text + words`，播放页按词的 `time` 渲染逐字 Span，并给 `ForEach` 显式键。


## 未发布 · 取色光影与歌词交互收尾

- `feature_player/Backdrop.ets` 的 `backdropLights(wash, theme)` 将封面取色转换为五级光色：主光（提亮）、副光（色相 +38° 类似色）、反光（色相 -24° 冷调）、高光（低饱和暖白）、阴影；纯函数可单测。`PlayerBackdrop` 取色模式不调用 `loadCover`，复用 Artwork 已解码的封面，取四块至多 16×16 的区域均值，叠加四个渐隐径向光晕，每 7600 ms 切换移动方向；减少动态效果或省电时 `syncFlow` 不启动计时器，仅保留静态光。原图模式才加载并模糊封面，`PlayerPage.coverBlock` 不再绘制独立圆形光晕。
- 逐字歌词：`PlayerPage` 的 40 ms `karaokeTick` 用本地预测时钟对齐播放位置（大偏差／seek 时回到真实位置），`wordProgress` 给每个字分配至少 220 ms 的扫光时间，`wordColor` 透明度由 0.36 线性到 1.0；Span key 带整数进度，ForEach 仅重建正在扫过的字。暂停／`reduced`／`saving` 时直接对齐真实进度。
- 中线锁定：`manualLyric` 为 true 时 `activeChanged` 只更新 `activeIndex`，不调用 `lyricScroller.scrollToIndex`；5 s `lyricIdleTimer` 到期才解除并平滑回到当前行。点击歌词行会清除中线锁并 seek。
- 歌词来源：`Lrc.detectLyricFormat` 内容嗅探 LRC／TTML；`LyricsStore` 为 manual/live-embedded/imported-embedded/sidecar/choose 均填充 `info.source`（external/embedded）与 `info.format`（lrc/ttml/none），`relinkEmbedded` 清除 `lyric_unlinked` 并恢复内嵌；`PlayerViewModel` 保存 `lyricSource/lyricFormat/hasEmbeddedLyric`，关联菜单显示四态本地化文案并处理解除／重新关联。

## 未发布 · 曲库导航与歌曲操作

- `LibraryPage` 的分栏复用 `StatsPage` 的胶囊样式；`switchScope(scope)` 在 180 ms `EaseOut` `animateTo` 中更新选中态，减少动态效果或省电时瞬时；列表区横滑分栏与标题索引条互斥。歌曲行不渲染时长。搜索与排序按钮位于带间距的 `Row`。
- 标题键：`music_library/TitleKey.ets` 的 `titleKey(title)` 对含汉字的标题调用 `i18n.Transliterator`（`Han-Latin` → `Any-Latin`），转写为空、异常或不含拉丁字母时保留原文；随后 NFD 去组合音标、小写、去空白。`V10` 增加 `tracks.title_key NOT NULL DEFAULT ''` 与 `library_title_key(in_library,title_key,id)`；`Store.open()` 与 `Store.restore()` 在迁移后调用 `backfillTitleKeys()`，只取 `title_key=''` 的旧行（每批 256）分事务回填，不改 `edited` 或原始标签。`Repository.upsert` 写入新键（已编辑曲保留旧标题与旧键直到用户保存编辑）；`Repository.editTags` 经 `UPDATE_TAGS` 同步更新键。`selection` 的标题键与分页、`fill` 队列排序以及 `titleIndex` 分桶都只读 `title_key`，不会出现列表与队列顺序不一致。
- `titleIndex(filter)` 复用 `source(filter)`，以 `substr(title_key,1,1)` 分桶：小写 a–z 映射大写 A–Z，其余归 `#`，返回桶名与全局起始行号。`LibraryViewModel` 在标题升序的歌曲、艺人和专辑列表读取 `indexes`；`LibraryPage` 固定渲染 `#`、A–Z 纵条，有歌桶高亮，支持点按与滑动，跨页查询期间只保留最新有效目标、无歌桶禁用；`jumpTo()` 调 `model.jumpIndex(key)`，`jumpTicket` 作废旧请求；异步刷新记录期望的滚动复位（`pendingTop`）。索引条由 `Index.rightHand`（仅 `HoldingHandStatus.RIGHT_HAND_HELD`）决定在右侧或左侧，列表对应侧增加留白；搜索态、分组详情、文件夹和其他排序不显示索引。按添加时间排序（`sort=2`）时 `monthKey`／`showMonthHeader` 在本地年月变化处插入「xxxx年xx月」标题，`addedAt<=0` 显示未知月份；跨页按相邻行判断。`selection` 分页尾列读取 `added_at`、`track_no`、`disc_no`。
- 专辑详情（`filter.scope === -3 && filter.group`）的 `albumHero()` 显示大封面、`group_total`、`clockText(duration)`、满宽 `playAlbum` 与圆形 `shuffleAlbum`，不提供排序或升降序控件。`selection` 的 `sort=5` 键为 `coalesce(nullif(disc_no,0),1) * 1000000 + coalesce(nullif(track_no,0),999999)` 后加 `id`，缺失碟号视为第 1 碟、缺失轨号排同碟末尾；专辑页固定使用升序且 `sortMenu()` 不出现于专辑页；`openGroup(album)` 固定设置 `sort=5, reverse=false`，列表与队列使用同一选择。`Repository.groups()` 仍汇总 `SUM(duration_ms)`／`numbered` 供数据层使用。专辑内 `songRowContent` 首列改为 `trackLabel(song)`：仅轨号 `12`，碟号大于 1 时 `2-12`，缺失时 `—`；不渲染封面，不再有单独排序控件。
- 定位按钮改为流内尾部小行：`locator()` 仅当 `offscreen()` 为真渲染 `Row{Blank(); Button('◎',Circle) 40vp}`；不使用 Stack 悬浮覆盖，也不在 List 底部预留定位按钮空间，底部只保留普通呼吸边距。定位仍经 `reveal()` 调 `browse()` 翻页并 `scrollToIndex(..., CENTER)`，票号／曲目比对后高亮；显示后列表高度可能因这一普通行变化，歌曲行始终可点。
- `SongManager` 的 `page` 由 `section` 初始化：`full` 保留播放、收藏、下一首、队尾及歌单内排序；歌曲信息编辑与添加至歌单只作为 `entryRow()` 菜单项，点击设置 `page` 复用播放页的 `edit`／`lists` 行为与模型方法；右上角统一为 × 关闭。`Reader.extract`→`Candidate`→`Repository.upsert` 写入 `disc_no/track_no` 及 v9 补读仍保留，详细见 `docs/DATABASE.md`。

## 曲库尾部和设置

曲库仅在标题升序时显示 # 与 A–Z 索引，可点按或沿索引滑动跳转。定位按钮悬浮在列表右下角。歌曲、艺人、专辑和文件夹列表末尾居中显示当前筛选结果总数，预留 96 vp。设置的「外观与动效」新增自动切换（默认跟随系统）、浅色模式和深色模式，选择保存在本机。「关于」位于设置末尾，点开进入二级页。 多页结果用 resultCount 复用 source 过滤，按与 selection 相同的字段分组。应用通过 ApplicationContext.setColorMode（API 11）切换资源。

## 分组浏览

艺人和专辑列表可按标题或歌曲数量升降序排列，仅标题升序显示可滑动的 # / A–Z 索引。进入详情再返回保留分组排序。艺人详情移除按艺术家排序。合作曲目分别计入每位艺人，曲库用「 / 」分隔，原始标签保留。文件夹页的「手动导入」汇总单文件来源。定位按钮采用用户提供的 locate-o.svg。 Schema.groupRows 聚合过滤后的曲目，分页与首字母索引共用分组键。歌曲数量排序仅用于分组层，数量相同时按标题、原名、专辑艺人和 ID 排序。

### 歌单展示与编辑

FavoriteCard 在可见时抽取最多 12 条已收藏且仍在曲库中的记录，交替持有两张不超过 512 像素的封面，失效回调释放图片。playlistTiles 随外观设置保存。PlaylistCover 使用系统图片选择器，按长边 1536 像素解码，在本地裁剪并压缩。MemberEditor 在无搜索且按歌单顺序展示时使用成员 ID 与分页位置重新分配顺序。自定义歌单封面、成员和排序仅在 Collections 经 Store 的写队列提交，不触发播放重建。

## 曲库多选

LibraryViewModel 用曲目 ID 和当前分页中的全局位置保存选择。切换筛选条件或退出多选时清空，翻页和跳转时保留。SongManager 打开时固定本次操作的有序 ID 列表。立即播放用独立 Filter.selectedIds 限定 Schema.selection 的曲目范围，沿用搜索和浏览排序。下一首播放与加到队尾以一个串行播放命令提交，在同一事务中一次移动后续位置并连续插入，下一首播放逐项设置 next_mark。保留当前队列条目和播放器。批量加入歌单复用 Collections.addMany 去重。确认移除后在一个事务内标记 excluded_files，保留队列及有关联的记录。
