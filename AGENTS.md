# Starlight 维护约定

- 先读 README 和 docs，检查本地 SDK 的 ets/api、ets/kits 以及 PermissionDefinitions.json。使用 ArkTS、ArkUI 和 Stage，保持 API 22 下限。API 22–25 仅提供文件导入，API 26+ 通过能力检查后开放目录。新增高版本调用须有版本判定、低版本路径和测试。
- 页面只订阅播放快照。禁止在布局切换、列表项或页面生命周期创建 AVPlayer。保持命令串行，旧回调不得操作新音源。播放器释放后关闭文件。
- 默认离线，只读用户授权的文件。禁止在日志中记录 URI、文件名或个人曲库。不提交证书、密钥、签名配置和构建产物。新增依赖先核对许可证。
- 简中与英文文案同时更新。验证暗色、字体放大、六组窗口尺寸。扫描交给 TaskPool 或 Worker，查询分页，封面限额。
- 按 README 执行 Hypium 和 HAP 构建，查看实际用例计数、告警和 pack.info。设备行为参照 docs/TEST_PLAN.md。更新 CHANGELOG 和涉及的文档，逐项说明未验证内容。
- RDB 新迁移追加到 Schema.ets 和 Store.ets，更新 tests/schema.mjs。不要在写入事务里依赖 querySql 立即读取刚写入的行。队列快照与曲库浏览使用同一排序。
- 模拟器文件选择只操作可唯一识别的测试素材。检查窗口内容，勿按历史坐标盲点。测试文件与用户文件分离。
- 搜索与队列使用 Schema.selection 生成同一排序。队列条目 ID 和曲目 ID 不可互换。编辑队列不得重建当前播放器。歌词只读用户授权范围，不记录歌词原文。保留用户提供的 SVG 资源。

- Phase 4 的元数据仅写入曲库。保留 edited、excluded_files 语义与用户确认恢复流程。使用干净的独立测试包运行 tests/ViewportSmoke.ps1 -Maintenance，禁止在个人曲库上验证覆盖恢复。
