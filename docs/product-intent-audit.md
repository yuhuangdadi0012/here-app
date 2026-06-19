# Here 产品意图与实现核对

更新时间：2026-06-19

本文件使用 `pm-ai-shipping:intended-vs-implemented` 方法维护。产品策划书、已确认首发决策和历次反馈是意图来源；只有代码、数据库和实际测试可以作为实现证据。

## 不可偏离的产品核心

Here 不是普通短视频 App。核心闭环是：

`记录此刻或过去的回忆 -> 绑定真实时间与地点 -> 进入地图与内容流 -> 因地点和人产生互动 -> 回到地图再次查看`

每次新增功能必须回答三个问题：

1. 是否强化“此刻与回忆”，而不只是增加通用社交功能？
2. 是否让地点更有价值，而不是把地图当背景？
3. 是否在服务端保护位置、内容和关系隐私？

## 历次沟通覆盖

| 沟通意图 | 当前状态 | 实现证据 |
| --- | --- | --- |
| 产品名 Here、中国首发、Apple 优先、私有仓库 | 已完成 | `docs/launch-decisions.md:5-18`；GitHub 仓库实际为 Private |
| 首页固定“推荐 / 附近 / 关注” | 已完成 | `apps/ios/Sources/FeedView.swift:28-35` |
| 推荐像短视频一样整屏连续下刷 | 已完成 | `apps/ios/Sources/FeedView.swift:99-127` |
| 附近支持地图与内容流切换 | 已完成 | `apps/ios/Sources/FeedView.swift:81-86`、`132-155` |
| 关注支持内容流与更新列表切换 | 已完成 | `apps/ios/Sources/FeedView.swift:87-94`、`132-155` |
| 点赞、评论、分享和头像可点击 | 已完成 | `apps/ios/Sources/FeedView.swift:304-350` |
| 内容必须展示时间，突出此刻与回忆 | 已完成 | `apps/ios/Sources/FeedView.swift:316-325` |
| 我的主页是全屏人生地图，不拆分人生地图和回忆 | 已完成 | `apps/ios/Sources/ProfileView.swift:29-83`、`109-124` |
| 头像资料悬浮且不随地图缩放 | 已完成 | `apps/ios/Sources/ProfileView.swift:34-51`、`688-733` |
| 粉丝、关注、互关、获赞可以进入 | 已完成 | `apps/ios/Sources/ProfileView.swift:68-70`、`404-497` |
| 顶部增加朋友、访客、搜索、设置 | 已完成；访客为隐私占位 | `apps/ios/Sources/ProfileView.swift:35-45`、`499-621` |
| 全国省级测试内容、多账户与互相分享 | 已完成 | `docs/test-data.md:5-25` |
| 消息包含私信和帖子分享 | 已完成 | `apps/api/src/modules/messages/messages.service.ts:24-138` |
| 发布页以地图为底、支持精确地点与拍摄时间 | 照片链路已完成 | `apps/ios/Sources/PublishView.swift:138-167`、`175-220` |
| 公开内容先审核，私密内容不进入公开流 | 已完成 | `apps/api/src/modules/posts/posts.service.ts:41-62`、`84-95` |

## 上线阻断差距

### P0：隐私与安全边界

1. **敏感地点字段存在，但发布时没有强制处理。**
   - 意图：家庭、宿舍、医院等地点默认模糊，不进入附近公开流。
   - 现实：地点有 `isSensitive` 字段（`apps/api/prisma/schema.prisma:161-189`），发布逻辑仍直接复制精确经纬度（`apps/api/src/modules/posts/posts.service.ts:30-62`）。
   - 风险：发布者可能把精确敏感位置暴露给陌生浏览者。
   - 修复：服务端发布时识别敏感地点，默认降级到区县级坐标并阻止附近分发。

2. **举报、拉黑、删除账号和内容自助删除尚未实现。**
   - 意图：用户可举报、屏蔽、删除内容与账号。
   - 现实：当前 schema 到 `Message` 为止，没有 Report、Block、DeletionRequest 模型（`apps/api/prisma/schema.prisma:192-270`）。
   - 风险：被骚扰用户无法阻止对方继续访问或私信，平台也无法形成治理闭环。
   - 修复：先增加 Block/Report 与服务端统一过滤，再补删除和数据导出任务。

3. **陌生人私信限制尚未执行。**
   - 意图：陌生人不可无限私信，可配置仅好友私信。
   - 现实：任意已登录用户都可创建双人会话（`apps/api/src/modules/messages/messages.service.ts:60-78`）。
   - 风险：普通用户可能被批量骚扰。
   - 修复：增加关系检查、会话请求箱、频率限制和拉黑过滤。

### P0：真实发布能力

1. **用户只能发布照片，不能真正选择和上传视频。**
   - 意图：照片和视频都是首版核心媒体。
   - 现实：客户端选择器限定 `.images`（`apps/ios/Sources/PublishView.swift:124-136`），API 固定写入 `MediaType.image`（`apps/api/src/modules/posts/posts.service.ts:56-62`）。
   - 影响：测试视频可以播放，但用户无法产生视频内容。
   - 修复：增加视频选择、时长限制、封面抽帧、MP4 上传和异步转码状态。

2. **生产媒体基础设施仍是本地磁盘。**
   - 意图：R2 直传、压缩、转码、CDN、EXIF 清理。
   - 现实：API 直接把文件写入本机 `uploads`（`apps/api/src/modules/posts/posts.service.ts:33-38`）。
   - 影响：无法水平扩容，视频成本与稳定性不可控。
   - 修复：完成 R2 临时上传凭证、媒体任务队列、图片派生尺寸和 HLS 转码。

### P1：产品闭环

1. **其他用户主页仍是普通资料和图片网格，不是公开人生地图。**
   - 证据：`apps/ios/Sources/FeedView.swift:593-629`。
   - 修复：复用个人地图聚合组件，仅请求公开且非敏感地点。

2. **通知入口有测试内容，但没有真实通知表和事件生产链路。**
   - 证据：通知文案写在客户端数组中（`apps/ios/Sources/InboxView.swift:103-118`）。
   - 修复：点赞、评论、关注、审核和地点更新写入 Notification，支持已读与推送。

3. **设置开关只保存在当前界面状态。**
   - 证据：`apps/ios/Sources/ProfileView.swift:623-686`。
   - 修复：增加用户偏好 API，并让附近、消息和发布服务端真正执行这些规则。

4. **附近内容缺少时间、距离和地点粒度筛选。**
   - 证据：客户端目前固定请求 `1800km`（`apps/ios/Sources/FeedView.swift:164-191`）。
   - 修复：提供“此刻 / 今天 / 本周 / 回忆全部”和 1km / 10km / 同城筛选；帖子附近查询迁移到 PostGIS。

5. **推荐只有热度规则，没有曝光、停留、完播和已看去重。**
   - 证据：当前按互动和发布时间排序（`apps/api/src/modules/posts/posts.service.ts:84-95`）。
   - 修复：先建立 FeedImpression 与 InteractionEvent，再做规则重排，不提前上复杂模型。

6. **私信不是实时通信。**
   - 证据：当前为 REST 拉取和发送（`apps/api/src/modules/messages/messages.service.ts:81-129`）。
   - 修复：增加 WebSocket 网关、送达/已读状态和离线推送。

## 下一阶段执行顺序

1. 敏感地点服务端保护、举报拉黑、账号与内容删除。
2. 真实视频发布、R2 直传、媒体处理队列。
3. 其他用户公开人生地图与地点详情时间轴。
4. 真实通知、消息权限和 WebSocket。
5. 附近筛选、推荐埋点和已看去重。
6. Apple/手机号登录、生产配置、TestFlight 内测与合规材料。

任何页面完成不等于功能完成。只有服务端规则、真实数据、错误路径、隐私边界和模拟器验收同时通过，才可以把对应条目标记为“已完成”。
