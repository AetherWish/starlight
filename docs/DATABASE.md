# 本地音乐库 · RDB v19

## 当前手账

沿用 v19。手账本只读取 kind=0。旧标签和跨曲关联保留在库中，应用不再提供其操作入口。删除时刻会同步清理对应成员与历史关联。删除手账本仅删除该本及其成员关系。

## v19 标注

向 moments 追加 has_color（0 或 1，默认 1）与 mood（0 至 8，默认 0）。旧记录保留 color，包括索引 0。界面以 -1 表示无颜色，写入时用 has_color=0 和 color=0 满足原约束。mood=0 表示无表情，1 至 8 按固定顺序表示开心、喜爱、感动、放松、大哭、大笑、惊讶、低落。新增选项时不得重排已有编号。

## v18 关联时刻

moment_links(a,b) 要求 a < b，双向索引。写入仅匹配不同曲目。删除标记同时清理关联与分类成员。

## v17 分类

journal_groups 以 kind 区分手账本与标签，分类内名称唯一。moment_groups 联合主键去重。快照替换整库，所有引用沿用快照 ID，旧版迁移为空手账。恢复后清空编辑状态与选择。

## v16 星标时刻

moments 关联 tracks.id，毫秒起点及可空终点，标题、笔记、颜色与创建／修改时间。按曲目、位置、ID 建索引。移出曲库保留引用和笔记。

## v15 合作曲目专辑归属

tracks.inferred_credit 默认为 0。只有缺少专辑艺人、有专辑名且拆分后至少两位艺人的新读入曲目才标为 1。导入时先以首位艺人建专辑，每批按专辑名去重后执行 RESOLVE_ALBUM，按同名专辑下是否有该艺人单独署名的在库曲目、再按署名顺序决定 album_id。单独署名的曲目后导入也能匹配。编辑时清除推断标记。歌曲署名、队列条目和音频文件不变。

v14 未区分原始与推断标签。升级时仅对未编辑、在库、所属专辑艺人等于整串署名且存在合作署名或尚未建好分组索引的记录清空 mtime，待增量扫描重读。授权失效时保留原归属。

## v14 播放来源

playback_queue 新增 origin_kind、origin_name、origin_album、origin_folder 和 playlist_id。新队列保存创建时的来源，手动插入的条目没有歌单归属。旧队列仅沿用断点中的来源显示，不根据名称反推歌单 ID。播放开始时 RECORD_PLAY 通过队列条目 ID 和曲目 ID 共同匹配来源，写入 play_history.playlist_id。旧历史保持 NULL。删除歌单时清空相关来源 ID，保留曲目播放记录。

整单逆序在写事务前读取最大位置，事务内先将位置取负，再加最大位置加一，覆盖全部分页并保留成员 ID。

## v13 自定义歌单封面

playlists 增加可空 cover BLOB 与 cover_revision INTEGER NOT NULL DEFAULT 0。未设置或重置时 cover 为 NULL。保存或清除封面时在名称与简介的同一事务中递增版本。列表查询只返回版本，图片按歌单 ID 单独读取。备份和删除随歌单一起处理。

歌单查询额外投影 playlist_tracks.id 为 member_id。拖动只重排当前页的成员，先在事务内把位置置为负成员 ID，再按新顺序分配原来可见的位置。未显示、已隐藏的成员保留位置。移除按歌单 ID 和成员 ID 双重限定，重复曲目可独立操作。

## v12 歌单显示顺序

在 playlists 追加 display_order INTEGER NOT NULL DEFAULT 0。按 display_order 升序、id 降序读取。旧歌单默认保持新建在前，移动时按界面顺序在一个事务中写入从 1 开始的序号。新建仍置顶。批量删除在同一事务内逐个删除成员关系及歌单，不改 tracks、playlist_tracks 的其他歌单或 playback_queue。

library.db 采用 SecurityLevel.S2。建表、索引和查询常量见 [Schema.ets](../entry/src/main/ets/database/Schema.ets)。数据库内部主键与源文件路径分离。Preferences 的 local/last 仅服务于快速试听。

## v11 分组索引

新增 artists.sort_key 和 tracks.album_key，沿用 titleKey。打开旧库及恢复旧快照时，按主键每批最多 256 条读取 album_key 为空值的记录，重建 track_artists 后在同一事务内写入专辑键。空专辑键用空字符串表示，未完成的批次可重试。导入、更新和编辑复用 indexGroups，保留 tracks.artist、edited 和 excluded_files 的原有含义。合作曲目按姓名去重后写入关联表并保留原顺序。艺人明细和队列使用同一成员关联。

文件夹分组在 sources.root_uri 等于 tracks.uri 时用空字符串表示「手动导入」，其余来源仍须通过目录前缀检查。虚拟分组不授予目录访问权限，也不移动音频。

## v4 变更

顺序新增收藏、艺术家、添加时间、时长、歌单成员和歌词关联索引。新增 lyric_files，以音频 URI 为键，缓存手动选取的 LRC 文本和每首歌曲的用户偏移。只改偏移时内容可为空，此时继续尝试内嵌文本或同名文件。嵌入标签由导入器写入 lyrics，重新导入时仅替换 embedded 类型。

playlist_tracks 以歌单 ID 和位置唯一，添加时检查成员避免重复。手动调序先暂存位置 0，再交换两行。删除歌单在事务内删除其成员关联和歌单本身，保留曲库和队列。队列允许重复曲目，以独立条目 ID 保存检查点。插入和删除时先将受影响区间映射到负位置，再恢复连续正位置，避免唯一键冲突。提交后重新读取当前条目。

## 版本和事务

Store 按 RdbStore.version 顺序迁移。每版在事务中执行 DDL、回填及版本更新，出错回滚并关闭连接，拒绝打开更高版本。v1 建立 14 张表。v2 修复早期测试库中可按 URI 匹配的零值来源，补充临时授权计数与任务状态索引。v3 增加 in_library 和曲库分页复合索引。v4–v6 依次增加收藏与歌单索引、编辑标记与排除表、歌单简介。v7 增加歌词解除关联表。v8 为播放队列和播放状态增加下一首标记及播放来源列。v9 清空在库曲目修改时间，使增量扫描补读 `disc_no`／`track_no`。

| 表 | 数据与用途 |
| --- | --- |
| sources | root_uri 唯一，persistent 表示最近保存的授权能力，实际访问以重新激活和只读打开为准 |
| tracks | 自增 id、唯一 uri、来源、标题、艺术家显示名、专辑、碟号和轨号、时长、大小、修改时间、添加时间、收藏和曲库可见性 |
| albums、artists、album_artists、track_artists | 专辑标题和 Album Artist 组合去重，关联表预留多人及顺序。当前整段艺术家标签按一个名字存储，不擅自拆分 |
| playlists、playlist_tracks | 歌单含 id、name、description、created_at；有序成员允许同曲多次出现 |
| lyrics、play_history | 预留歌词类型、语言、正文或 URI、偏移及播放历史 |
| playback_queue、playback_state | 有序条目、曲目外键、随机序号、`next_mark` 下一首待播标记；单行状态记录 entry_id、毫秒断点及播放来源 `origin_kind`／`origin_name` |
| scan_tasks、scan_errors | 开始时间、状态和已处理、重复、失败、临时授权计数，错误项保存 URI 与失败分类 |

## 查询和更新

- 按可见性、收藏或歌单过滤。按所选排序字段与 id 组成升序或降序游标。每次最多 51 行，显示 50 行。标题、艺术家与专辑使用绑定的 instr/lower 子串搜索，百分号和下划线按字面处理。SQLite 默认大小写折叠主要覆盖 ASCII。没有拼音分词，子串搜索可能扫描当前范围。
- 写入使用绑定参数和 URI 冲突更新，保留曲目 ID、添加时间与收藏。相同内容的不同 URI 尚不合并。元数据提取在事务外进行，事务内用 SQL 子查询关联来源、专辑和艺术家。
- 队列使用 INSERT SELECT 和 ROW_NUMBER 按同一顺序生成。提交后才读取所选条目，换曲按位置查一行。保存队列只涉及 ID 和位置。重新点歌会重建队列，成本与曲库大小相关。
- 从曲库移除时，当前队列或个人数据仍引用的行保留并隐藏；无引用曲目和其艺术家关联被删除。源文件不写入、不移动。来源、授权和未引用的专辑与艺术家可能保留，完整清理策略待实现。
- 大规模验证目前仅覆盖主机 SQLite 的分页、队列、唯一约束、回滚和外键一致性。设备 RDB 时延、内存、首次全量导入与增量扫描仍需单独测量。

## v5 迁移

新增 tracks.edited，默认 0。编辑时在同一事务更新曲目、专辑、艺术家和关联行，保持 track ID、URI、收藏和队列引用。edited=1 的曲目仅刷新音频属性、来源和内嵌歌词。excluded_files 记录主动移除的 URI，迁移时纳入 v4 仍保留的隐藏行，显式重新导入后清除。v4 已物理删除的记录无法回填。

## v6 迁移

V6 仅执行 `ALTER TABLE playlists ADD COLUMN description TEXT NOT NULL DEFAULT ''`。旧歌单的简介默认为空串，原有 ID、成员关系和排序不变。新建或编辑歌单时在业务写事务中更新 `name` 与 `description`；界面限制简介最多 240 个字符、名称 80 个字符，并要求名称非空。歌单列表查询同时取简介、可见成员数、总时长和首曲信息；统计页只读 `playlists` 数量。M3U8 导入仅使用现有表，按 URI 分批查找曲库歌曲后，在事务里使用新歌单的插入 ID 写入成员，保留顺序与重复项。导出歌单只读当前歌单中 `in_library=1`、按成员位置排列的歌曲，不写数据库。

## v8 迁移

`V8` 为 `playback_queue` 增加 `next_mark INTEGER NOT NULL DEFAULT 0`，为 `playback_state` 增加 `origin_kind INTEGER NOT NULL DEFAULT 0` 与 `origin_name TEXT NOT NULL DEFAULT ''`。旧库升级时所有已有队列条目默认未标记下一首，已有断点来源回退为全部歌曲，不需要回填业务数据。曲库内嵌歌词、目录 LRC、解除标记与歌单数据不变；旧版应用内快照仍依次经过 v1–v8 的同一 `MIGRATIONS` 序列。

- `next_mark`：通过「下一首播放」插入条目时，先清除旧标记，再在活动条目后插入并置 1；加至队尾不标记。播放器读取队列条目、实际加载／自动交接或点击跳转到该条目时消费本条目标记，再次指定下一首则重新标记。随机模式命中带标记条目时按原序下一条播放，其余流程沿用随机序。队列行模型 `QueueRow.nextQueued` 与条目模型 `QueueItem.nextQueued` 来自该列；这是持久化队列状态，不表示已播放历史。
- `origin_kind`／`origin_name`：与当前队列快照一起写入检查点，恢复或切歌时继续显示来源；来源枚举为全部歌曲、艺人、专辑、歌单、我的收藏、文件夹。它只用于展示，不改变过滤和播放规则。
- 队列顺序：`position` 唯一且保持 1..N 连续；随机顺序单独存于 `shuffle_rank`，缺省时读取补齐。重排只改位置，批量删除在事务前读取当前条目序、删除后位置取负再按保留顺序回写正数，避免唯一键冲突。无论拖动或批量删除都不改写 `shuffle_rank` 与 `next_mark`；「打乱顺序」只更新所有条目的随机序号。`tests/schema.mjs` 对重排与批量删除后的位置连续性、随机序和下一首标记不变性有覆盖。
- 快照与恢复：备份包含 v8 的下一首标记和来源列。恢复时拒绝高于当前迁移上限的快照；旧快照迁移至 v8 后做完整性与外键检查，失败尝试回滚。设备端真实 RDB 升级、撤销授权、存储不足和中断恢复仍需真机／模拟器验证。

### 队列清空、移除当前项与背景偏好（本轮无新迁移）

- `Repository.clear()` 删除全部 `playback_queue` 行并清空 `playback_state`；`Playback.clearQueue()` 在此之前取消定时等待、停止并 checkpoint，随后释放引擎与系统媒体会话并广播 idle 快照。`Repository.edit(KeepCurrent)` 仍保留仅当前条目路径，用于「仅保留当前」。
- `Repository.removeMany(entries, current)` 在一次事务中删除所选条目（包括当前条目 ID），若包含当前则同时删除 `playback_state` 并返回 `undefined`；剩余条目按「取负再按保留顺序回写 1..N」压实 `position`，避免事务中触发 `UNIQUE(position)`。后继切换由 `Playback.queueRemove` 负责：先 `successorAfterRemoval` 从随机 `neighbor` 或原顺序后续、再前驱中跳过同批移除项选后继并保留来源字段；删除后用 `byId(successor)` 读取新当前项并 `load()` 切歌；若无候选则取消定时并 `resetToIdle(true)`。移除当前项因此是「批量移除事务 + 播放器后继切换」，新当前项的 checkpoint 由 `load()` 重新写入，来源字段从后继条目读取。
- 节点文档只说明持久化字段，不新增 RDB 结构；`backdropArt`、歌词字号与译文开关属于界面／偏好：本轮的 `backdropArt` 存在 `appearance` 位的 Preferences，字号与译文开关是 PlayerPage 会话状态，不进入数据库。`tests/schema.mjs` 五档继续覆盖 `position` 压实、当前项保护与随机序/标记不变量；本轮清空与切后继真实 RDB 行为仍需设备／模拟器验收。

## v7 迁移

V7 仅新增 `lyric_unlinked(audio TEXT PRIMARY KEY)`，用音频 URI 记录用户明确解除歌词关联的曲目。迁移不删除 `lyrics`、`lyric_files` 或音频文件。`LyricsStore.detach(uri)` 在一个业务操作中删除该 URI 的手动 LRC 缓存行并写入解除标记；`load(uri)` 先检查标记，存在时直接返回空歌词，不再回退内嵌歌词或目录同名 LRC。再次手动选择 LRC 时写入缓存并删除解除标记。旧快照经同一 `MIGRATIONS` 顺序升至 v7，`tests/schema.mjs` 覆盖迁移、主键冲突与解除标记删除；设备 RDB 上的解除／重绑与备份恢复仍需实机验证。

## v9 迁移（专辑编号补读）

`V9` 仅执行 `UPDATE tracks SET mtime=NULL WHERE in_library=1 AND mtime IS NOT NULL`，不新增表或列。`tracks.disc_no` 与 `tracks.track_no` 自 v1 已存在，但旧版导入未写入；清空在库曲目的修改时间后，下一次增量扫描会把它们视为待核对文件重新只读提取元数据并写回编号，随后恢复真实 `mtime`。从未扫描过的旧库仍保持 `NULL` 或 0，界面按无编号处理。

- 读取来源：`Reader.extract` 合并系统 `AVMetadataExtractor` 的 `customInfo` 与音频原生标签。归一化键 `tracknumber`／`trackno`／`track`／`trck`／`tpos` 等映射至曲目号与碟号；FLAC 读取 Vorbis Comment 的 `TRACKNUMBER`／`DISCNUMBER` 等，MP3 在文件头窗口内解析 ID3v2.2 `TRK`／TPOS、v2.3／v2.4 `TRCK`／`TPOS`，支持 `n/总数`，非正数或越界值忽略。原生标签结果优先于系统自定义字段。
- 写入语义：新曲目 `INSERT … ON CONFLICT(uri) DO UPDATE` 同时写 `disc_no`、`track_no`；`edited=1` 的曲目仍只刷新时长、大小、修改时间、来源和这两个编号，保留用户编辑的标题、艺术家、专辑与专辑艺术家。扫描不会修改队列或偏好。
- 排序：`selection` 的 `sort=5` 键为 `coalesce(nullif(disc_no,0),1) * 1000000 + coalesce(nullif(track_no,0),999999)`，按碟号优先，缺失碟号视为第 1 碟，缺失轨号排在同碟有效轨号之后；同值按 `id` 稳定排序。专辑详情固定使用该键升序且界面不提供任何排序控件。分页游标与队列 `fill` 使用同一排序，保证列表与队列一致。
- 查询结果：分页 SELECT 在原有 `t.uri` 后追加 `coalesce(t.added_at,0)`、`coalesce(t.track_no,0)`、`coalesce(t.disc_no,0)`；`Repository.page` 按列索引 9、10、11 读取形成 `Track.addedAt/trackNo/discNo`。专辑／文件夹分组查询追加 `SUM(duration_ms)` 与轨号统计，用于专辑总时长与数据层。
- 标题索引 `titleIndex(filter)` 与分页共用 `source(filter)`、标题键与排序方向，用窗口函数按 `substr(title_key,1,1)` 分桶：小写 a–z 映射 A–Z，其余归 `#`，返回每桶最小全局行号；中文标题的拼音转写在 v10 `title_key` 中实现。添加时间月份标题仅由界面按 `addedAt` 本地年月计算，不存表。
- 边界：v9 升级后首次增量扫描需重新读取全部在库曲目，首次耗时与内存峰值待真机／模拟器测量；系统提取器对不同容器编号标签的实际支持、真实 RDB 升级与快照恢复尚待验证。主机 `tests/schema.mjs` 五档覆盖新查询列、编号排序、标题分桶与迁移后不变量。

## v10 迁移（标题转写键）

`V10` 为 `tracks` 增加 `title_key TEXT NOT NULL DEFAULT ''` 及索引 `library_title_key(in_library,title_key,id)`。原始 `title` 不被改写，用户编辑仍以 `edited` 语义为准。迁移仅加列与索引；旧行与旧快照由 `Store.backfillTitleKeys()` 在服务任何读取前按 `id` 游标分页回填（每批 256），每批在独立事务中只更新 `title_key`，可重复执行。

- 生成：`titleKey()` 对含汉字的标题调用系统 `Transliterator`（优先 `Han-Latin`，其次 `Any-Latin`；异常、空串或不含拉丁字母时保留原标题），再 NFD 去组合变音、转小写、去空白；纯拉丁、数字标点标题仅做折叠。如设备无可用转写引擎，中文保留为 `#` 桶键，其余排序与分页仍可用；系统具体转写结果由 ICU 版本决定，不保证多音字符合阅读习惯。
- 写入：普通导入／重扫 `upsert` 写新 `title_key`，`edited=1` 只更新时长、大小、修改时间、来源和编号，不覆盖原 `title`／`title_key`；`editTags` 在保存标签时同一 SQL 写入规范化 `title` 与 `titleKey(title)`。旧版应用内或外部恢复的 v1–v9 快照升到 v10 后同样回填；回填不触发扫描或网络。
- 排序与分页：`keys[0] = 't.title_key COLLATE NOCASE'`，ASC／DESC 与 `t.id` 二级键用于分页 keyset、`fill` 队列快照与 `titleIndex`。`titleIndex` 用 `substr(title_key,1,1)` 取桶，`a`–`z` 映射大写，其余 `#`；`title_key` 非空时每个标题都有桶，不再将未转写的汉字整块归入附加尾桶。
- 兼容与限制：`title_key` 仅用于排序／分桶，不用于搜索或显示；搜索继续对原始标题／艺人／专辑做字面子串匹配。宿主单元测试运行时无 ICU 转换器，使用 NFKC／NFD 与小写折叠路径的单测；拼音转换在 API 26 模拟器用中文标题实测归入 T 桶，其他语言与字体的转写边界、迁移大库的首启耗时未覆盖。`tests/schema.mjs` 五档通过 v10 加列、索引存在、lower(title) 模拟键、双向分页、`titleIndex` 键与编辑键同步断言。

## 备份与恢复边界

快照使用应用私有目录中两个轮换的 `snapshot*.db`，Preferences `snapshots/latest` 时间戳最低位选择文件；先备份，成功写入并刷新新时间戳后才发布新快照，避免失败事务覆盖可用备份。快照覆盖数据库中的曲库、歌单及简介、歌词文本与偏移、v7 歌词解除标记、队列（含 v8 下一首标记）与断点来源，不含音频、文件授权、外观、均衡器／增益设置或其他 Preferences，不能直接迁移到另一设备。

恢复前要求传入时间戳等于当前最新快照，并先把当前数据库备份到 `rollback.db`。恢复到所选快照后，拒绝版本小于 1 或高于当前迁移上限的备份；版本 1–9 的旧应用内快照会通过同一 `MIGRATIONS` 顺序升级至 v10（v9 清空快照内曲目的修改时间，恢复后的首次增量扫描会补读编号；v10 加 `title_key` 后立即回填），再检查 `PRAGMA quick_check` 为 `ok` 且 `PRAGMA foreign_key_check` 无记录。迁移、完整性或外键检查失败时尝试从 `rollback.db` 回滚并抛出错误。需要为主库、两个快照和回滚副本预留空间；旧版快照升级与回滚在设备上的掉电、空间不足和并发中断情形仍待实机验证。

## 分组浏览

无表结构变更。scope -2 按 tracks.artist 原文聚合，-3 按 album_id 聚合，缺失专辑用 0 查询。分组只统计 in_library=1 的匹配曲目，避免展示孤立的标签记录。按名称、专辑艺人及 ID 稳定排序，每次取 51 项显示 50 项。集合内沿用 selection 的游标和队列排序。

## 文件夹分栏与下拉刷新（未发布，无表结构变更）

文件夹分栏使用 scope `-4`：仅查询 `in_library=1`、来源为授权目录且 URI 位于目录根之内（非单个顶层文件）的曲目，按音频所在直接父目录分组；分组键为已解码的父目录 URI，界面只显示末段目录名，避免暴露完整路径。嵌套目录按各自直接父目录归类，不把子目录递归归并到顶层文件夹。同一过滤进入 `selection()` 和播放队列，避免文件夹视图播放范围与列表不一致；API 22–25 或目录能力不满足时不发送该 scope。`Repository.groups` 仍沿用分页与稳定排序，无需新增表或迁移。

曲库下拉刷新调用已有增量目录扫描，不新建来源、不重置队列或播放；扫描沿用大小／非零 mtime 跳过规则，发现变更或新增、移除时沿用既有曲目更新和缺失核对，补 LRC 的既有条件写入不变。文件夹名称与 ReplayGain 信息不落库，前者随来源 URI 查询计算，后者随标签／曲目信息读取展示。

## 未发布 · 播放和检索

自 v14 起，play_history 每次曲库曲目进入新一轮 playing 时写入 track_id、played_at（本地系统毫秒时间戳）和初始 position_ms=0。暂停续播去重，单文件试听不计数。歌单按历史事件的 playlist_id 汇总，一次播放至多计入一个歌单。曲库备份包含历史。

playback_queue.shuffle_rank 使用 SQLite random()，旧队列首次读取时补齐空值，同分按队列条目 id 排序。原顺序仍用 position。定位使用 selection 同一过滤与排序的 ROW_NUMBER，跨页跳转从目标页偏移读取，后续继续用游标。歌单名搜索通过 EXISTS 避免成员重复。

目录中有效同名 LRC 在无内嵌歌词时写入 lyrics 的 sidecar 类型，最大 128 KiB。已有歌词不因匹配失败被覆盖。手动绑定优先，解除标志阻止自动显示。预载、自动续播、淡入淡出和配色存入 Preferences。

增量目录扫描对音频指纹未变的条目仍检查同名歌词。有效文本通过条件 INSERT SELECT 补入，只接受仍在库内、有授权目录来源的扫描结果，同时避让已有歌词、手动关联及解除记录。不会为此重写曲目标签或重新创建队列。历史周期使用本地时间 [起始午夜, 下一周期午夜)；歌曲、艺人、专辑、歌单分别按曲目 ID、完整艺人标签、专辑 ID、歌单 ID 汇总。
