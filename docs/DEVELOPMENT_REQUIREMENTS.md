# Sisi · 城市寻色

2026-12-15 交付记录。用户选定「城市寻色」，要求在当前项目开发新包，内购待配置。当前交付含英文 iPhone 客户端源码、原创美术、Supabase 后端与 Cloudflare Pages 站点。原仓库无可迁移的应用、账号、商品、媒体或签名配置。

## Product

面向喜欢散步和街拍的人。**社交优先**是 Sisi 后续功能、导航和视觉设计的共同方向。用同一种颜色认识不同城市的摄影者，把沿路三个细节收进色卡，再约朋友一起拍、听歌或聊作品。房间与通话为后续的实时社交保留入口。

- **Today** 直接显示当天的目标色、十六进制值和街头线索。按本机日历轮换 21 题，2026-12-15 是 Tangerine，目标色为 #FF702C。可在市场找橘色塑料筐，在路口找单车反光片，再找咖啡店的雨篷。没有定位或指定城市限制。
- **Add a photo** 可拍照或从系统照片选择器选一张。点按照片取色，也可以请应用在 14 × 14 个候选点中推荐近似色。按照片实际显示区域换算坐标，读取最多 7 × 7 个像素的平均 sRGB 值，用 OKLab 距离给出提示。用户能保留偏色，重复的相同照片不能占两格。
- **My book** 保存照片副本、相对坐标、实取色值、日期和可选手填城市。三张收齐自动进入色卡，可复制三个色号、查看单图、移除或补拍。没走完的旧题可在色册继续。游客和不同账号分目录存放，登录不会迁移游客作品。删除本地照片和撤回已发布内容是独立操作。
- **City wall** 取同色或全部作品。完成的账号色卡可主动投稿，附文字及可选 20 秒内视频。通过审核才面向其他成员展示。投稿页在同一次编辑中用固定 ID 和对象路径重试并核对回执，退出编辑后不保证恢复未提交的附件。无自动投稿、预置社交内容或虚假粉丝。

### Explore & play

首页的 Explore & play 随时可用，无需登录。My book 也能打开图鉴和调色板。街头地图、摇杆、即拍相机、集章册四张原创插画区分各个入口。色块显示实际颜色数据，配有文字或色号和辅助功能标签。

- **自由寻色**　可以输入三位或六位 HEX、从图鉴选色、从照片或游戏取色，或用 Pick a color for me 优先抽未收集的颜色。每种颜色优先继续未完路线，完成后可重开。同日可开多条路线，按独立 ID 保存，每日挑战单独计数。旧色册缺少自由路线标识时视为每日路线。保存第一张才建立色册记录。
- **城市接力**　已通过审核的 City wall 作品下，点任一色值就能开始自己的寻色。只把目标色带入本地路线，不会把原作者照片或账号资料复制进色册。自己的作品仍须明确选择并提交审核。
- **Color passport**　可点开 21 个颜色查看线索和历史照片，回到原卡片或继续拍。图鉴依据色册中每个取色点的实际颜色，找 OKLab 距离小于 0.14 的最近目标色。取色页使用同一规则预告结果。全色册按保存后 JPEG 的 SHA-256 摘要去重，同一照片多次取色只算最接近的一次。汇总手填城市数和完成卡片数。
- **Street bingo**　市集日、雨后和黄金时刻各有一块九宫格。根据图鉴进度计算横、竖、斜方向共八条线，支持随机抽一个空格。先前保存的每日照片也能点亮格子，删除照片会重新计算进度。例子是选择 Market day，依次让邮筒、绿瓷砖、银杏叶匹配 Tomato、Jade、Ginkgo，填满首行。
- **Palette studio**　拍照、选图或从已有照片点 Extract palette。在设备上缩采样到 48 × 48，用 OKLab 聚类，取最多五个接近各组中心的样本色。可保存、改名、复制整组 HEX、删调色板或挑单色出发。只保留调色板标识、名称和颜色。删除照片与删除调色板彼此独立。
- **Color arcade**　Odd one out 找九格中不同的一格，Color memory 先记色再从四格中选，Light ladder 将五档明度由暗到亮排序，支持撤回。每局五轮，色差逐渐减小。题色取自街头色题或私人色册，提供逐题答案、本机最佳成绩、游玩与满分次数、重玩及用末轮色出发。无倒计时。
- **存储和适配**　调色板与成绩保存在当前游客或用户目录的 play.json，原子写入，启用完整文件保护，不同步到线上。删除当前账号会清除该设备上对应目录。新页沿用 WalkPage 的安全区、键盘、滚动与折叠避让。当前局的题目、选择、分数、当前棋盘与输入由控制器持有，布局变化不会主动重新出题。中途退出游戏不保存当前题。

### Community

**代表路径**　假设作者主动提交了成都的橘色雨篷三联照，审核通过后可在同色墙或作者主页看到。照片和视频共用这条作品的 ID。点 Like 可取消，Comments 进入该作品的讨论和输入框。Watch walk 进入全屏视频，可直接点赞或进入同一讨论。点作者名进入头像、昵称、作品和关注关系，再点 Chat。任一方未关注时保留草稿且不能发送。任一方拉黑后隐藏内容、解除关注并禁止发送，解除拉黑后不自动关注。服务端写入消息时再次检查关系。

审核账号待提供。普通入口为首页 Inbox 或 Account → Messages → 对方昵称 → Message → Send。应由获准的两个演示账号正常互关，走上述投稿和私信流程。示例消息 “What time did you catch that orange light on the café awning?” 仅作准备说明，尚未写入任何会话。

## 社交优先和房间

[三屏设计稿](../assets/brand/social.png) 展示社交首页、声音房间与视频等待页的构图方向。它是概念稿，实际页面使用 UIKit 动态排版，尚无运行截图。[早期人物封面](../assets/brand/stations.png) 已归档。当前房间使用 Supabase 上的节目照片，会员头像继续取自私有存储。[六个操作图](../assets/brand/call-buttons.png) 用在语音、视频、麦克风、声音输出、挂断和房间入口。

- **首页**　启动、普通登录和退出后回到 City wall。游客从私信或邀请去登录时，登录后进入收件箱并保留所选节目或目标色。顶部保留 Inbox、个人入口、今日色题和两张轮换的节目封面。下方默认展示全部色题，可切换成今日同色。游客可使用房间、音乐、寻色和游戏。查看成员作品、关注及私信需要登录。
- **房间**　Rooms → See all 进入 [房间列表](../Sisi/Rooms/Stations.swift)，按视频、语音或收藏筛选。在 [房间页](../Sisi/Rooms/StationPage.swift) 可保存节目、邀请朋友、以节目色出发。登录后还会从 City wall 同色的最近一页已审核作品中选择至多三位不同的作者，点开主页、作品及评论。没有作品时显示征集提示。作者与听众身份分开。收藏写入本机当前游客或账号的 play.json，旧文件缺少 savedRooms 时按空处理。
- **好友与同色邀请**　从房间、每日挑战、色卡或游戏结算选邀请，进入已有会话列表。在对方主页打开新对话也能用 Invite to a room or walk 选择节目或今日色。新邀请填入空草稿，有原文时由用户选择追加。只有点 Send 才走原有的互关、拉黑和服务端校验。消息结尾的已知节目名或六位 HEX 生成可点卡片，其他文字仍是普通消息。色题邀请只含目标色，不附照片、位置、私人文件或身份凭证。点色题后开始或恢复自由寻色。
- **声音房间**　Vinyl Club 播放 HoliznaCC0 双曲连播，Rain Letters 提供两版《The Rainy Day》。点 Play 或 Listen together 才加载声音。切换朗读者会停掉旧音轨并保留静音偏好。可暂停、静音、重播，加载失败可重试。Listen together 用设备时间对曲长取余定位播放位置，播完重新对时。双方需在同一节目分别选择同一版本，时钟、缓冲和网络会造成偏差。它不查询其他听众或远程控制对方播放器。按时钟收听时，进入邀请和该私信可继续听，能手动停止。切到通话、退出房间链路或应用失活时暂停。没有实时收音、语音上麦或在线人数。
- **通话和加入房间**　用户明确要求加入未接通阶段的界面。作者主页和私信中的 Voice call 与 Video call 会先复查互关和拉黑。房间中的 Join by voice 和 Join by video 可直接打开 [等待页](../Sisi/Rooms/CallPage.swift)。页面显示 Waiting to connect…，可以挂断或调整接通后的麦克风、音频输出和视频偏好。等待 25 秒后显示 Couldn’t connect，可以重试或退出，好友通话还可回到私信。等待页不申请权限、不采集、不发送信令、推送或未接来电，也不会宣称对方已收到呼叫。清单 calls_enabled 为 false，核对的是实时能力。
- **视频房间**　Blue Hour 和 Market Light 均已接入含环境声和配乐的竖片。用 Play episode 进入 [节目播放器](../Sisi/Community/ClipPage.swift)，可以暂停、静音和跳转。两部正片标注 Replay，七段无声竖片使用 Silent short 并隐藏静音控件。实际直播需独立的推流、接收、状态及内容治理能力。未启用之前不展示虚构的直播、观众或实时互动数据。

### 2026-12-15 节目上线

[素材目录](../assets/programs) 内有 30 个媒体文件和 1 个发布索引。按场景和拍摄系列挑选，排除了以名人或网红为卖点的内容。未单独核验出镜者在各社交平台的身份。全部媒体已上传 [Sisi 的公开节目桶](https://supabase.com/dashboard/project/pwkzbusigaucjgygybro/storage/files/buckets/sisi-programs)，由 App 按需获取。照片中的人物不映射为会员、通话对象或在场主播。原始页面、摄影者、音频作者、文件规格和来源对应关系见 [媒体记录](media-deployment.json)。

| 房间 | 成片或音轨 | 内容 |
| --- | --- | --- |
| Blue Hour | [夜街短片](../assets/programs/Episodes/blue-hour.mp4) · 00:32 | 蓝光下的回望和雨后街道交替出现。保留街道声音，配 HoliznaCC0 的 [Ease into Night](https://freemusicarchive.org/music/holiznacc0/public-domain-lofi/ease-into-night-lofi-relax-chill/)。 |
| Market Light | [市集短片](../assets/programs/Episodes/market-light.mp4) · 00:44 | 四个选水果的镜头，配 [市集环境录音](https://commons.wikimedia.org/wiki/File:Market_recorded_audio.ogg) 和 [Peaceful Drift](https://freemusicarchive.org/music/holiznacc0/public-domain-lofi/peaceful-drift-lofi-nostalgic-calm/)。 |
| Vinyl Club | [双曲连播](../assets/programs/Radio/vinyl-club.m4a) · 04:37 | HoliznaCC0 两首完整的 Lo-fi 器乐曲，曲间交叉淡化。 |
| Rain Letters | [Drew Johnson 版](../assets/programs/Radio/rain-letters.m4a) · 01:17 和 [Deena Rhoads 版](../assets/programs/Radio/rain-letters-alternate.m4a) · 01:13 | [The Rainy Day](https://librivox.org/the-rainy-day-by-henry-wadsworth-longfellow/) 的两次英文朗读，分别混入 [窗边雨声](https://commons.wikimedia.org/wiki/File:Rain_against_the_window.ogg)。朗读者与节目照片中的人物无对应关系。 |

[人物照片](../assets/programs/Portraits) 每个房间两张，一张用于首页、列表、收藏、邀请和房间等待页，另一张用于详情。四张入口封面分别是 [霓虹街拍](../assets/programs/Portraits/neon-camera.jpg)、[橘子摊](../assets/programs/Portraits/orange-stall.jpg)、[唱片店](../assets/programs/Portraits/record-crates.jpg) 和 [暖灯录音室](../assets/programs/Portraits/late-night-mic.jpg)。[七段无声素材](../assets/programs/Clips) 由各房间的 Silent shorts 进入。Blue Hour 收录居家挥手，Market Light 收录咖啡馆，Vinyl Club 收录唱机和两段吉他，Rain Letters 收录录音室与暖灯客厅。全部视频在 [Frames](../assets/programs/Frames) 内有同名首帧。窗边吉他的开场是窗帘，第 14 秒画面另用于 Vinyl Club 的窗边光影照片。两个视频房间的短片都有配乐和环境声，未将后配声音标为现场对话。

如补充 Instagram 原声竖片，优先找能看到说话人、带连续同期声、无平台界面和字幕遮挡的 45–90 秒片段。建议搜索 `night street photography walk and talk`、`farmers market vlog original audio`、`coffee chat front camera no cuts`、`one take acoustic guitar vocals`、`late night radio monologue`。现有朗读和器乐已可直接试听。

### 素材交接

人物选择已获使用许可的成年出镜者，推荐每个节目一张 2:3 竖幅半身照，眼睛和手持物尽量靠近画面中心，保留上下裁切空间。优先提供无贴字、无水印、无其他平台界面的原片。视频建议 9:16、1080 × 1920、H.264 与 AAC 封装为 MP4，有环境声或同期讲述。音乐和声音节目可用 AAC 编码的 M4A，附曲名、出镜或声音授权和使用范围。先收齐每组的一张封面和一段内容即可替换。

| 节目和色题 | 搜索关键词 | 素材文件 |
| --- | --- | --- |
| Blue Hour · Cobalt | 蓝调时刻、相机街拍、雨后霓虹、摄影师边走边聊、blue hour street photography vlog | neon-camera.jpg 与 blue-hour.mp4 |
| Market Light · Tangerine | 露天市集、橘子摊、暖阳手持跟拍、citrus market walk and talk | orange-stall.jpg 与 market-light.mp4 |
| Vinyl Club · Guava | 黑胶唱片店、耳机人像、暖光选碟、vinyl listening bar、instrumental groove | record-crates.jpg 与 vinyl-club.m4a |
| Rain Letters · Jade | 雨夜窗边、麦克风电台、深夜独白、late night radio host、rain ambience | late-night-mic.jpg 与 rain-letters.m4a |

[线上目录](https://pwkzbusigaucjgygybro.supabase.co/storage/v1/object/public/sisi-programs/programs-v1.json) 将 [逻辑文件名](../assets/programs/programs-v1.json) 映射到带 12 位 SHA-256 前缀的版本文件名。[ProgramMedia](../Sisi/Rooms/ProgramMedia.swift) 从 CloudHost 指定的 HTTPS 项目取当前目录，仅接受同一节目桶下与请求同名、同扩展名的版本文件。同屏请求共享目录，相同照片与尺寸共享下载。节目图使用独立的临时网络会话和 32 MiB 内存 HTTP 缓存，不写磁盘。图片失败可在房间主图重载，回到前台会重试缺图。音视频由 AVPlayer 按需播放。

替换时保留逻辑名称，上传新版本的媒体和同名首帧，核对完整回读和分段响应后再更新目录。保留旧版本供缓存过渡或回退。若改变标题、时长、朗读者或新增节目，需要同步更新 [Station](../Sisi/Rooms/Stations.swift) 和来源记录。旧版随包封面、音轨及空配置保存在 [归档目录](../assets/brand/archive)，不随包分发。

## 页面设计与导航

[探索、路线、游戏厅设计稿](../assets/brand/edition.png) 用于说明构图。画面由图像工具生成，字体、文字换行、按钮色与屏幕可见范围以实际运行效果为准。稿件不作为运行截图使用。所有页面仍由 UIKit 布局，标题、操作、色值和进度都由应用提供。

- **今日封面**　从城市墙进入，点左上角返回城市墙。当天的色值铺满上半页，未取色时是相机鸽子，保存第一张后切换成这次散步的照片。账户在右上角，拍摄入口下方可邀请好友或进入 Explore & play、My book 和 Rooms。
- **探索与路线**　浅黄色探索页会根据当天颜色推荐宾果路线。点 Street bingo 进入选路线页，市集、雨后、黄昏分别用暖黄、青蓝和粉色衬托。每幅街景下方有该路线的实际进度。图鉴保留所有颜色及只看未收集两种视图。
- **游戏和成绩**　深靛蓝游戏厅中，放大镜、成对纸牌和台阶分别代表三款游戏。答题区保留原始题色。My scores 独立汇总已游玩次数、最佳分数、满分次数，可点游戏重玩。未开始的项目不展示模拟分数。
- **摄影集**　My book 能筛选所有、未完成和已完成路线。Photos 由系统选择器提供。首张保存后，Photo roll 用原始照片和实际取色作为图注底色，可左右滑动或点按翻页、回到原卡及再次寻色。Cities 进入城市索引，按手填城市名忽略大小写归组，空名保留在 No city yet。按城市浏览沿用画廊，返回时用照片 ID 恢复位置，移除当前照片后选择相邻项。无需定位，未改动色册结构。
- **社区和账号**　城市墙空态用晾晒照片的街景，实际投稿仍由服务端返回。邮箱的登录与注册在表单上方切换，协议入口紧邻同意按钮。收件箱按已读状态区分，整行可点按。聊天正文和发送状态保留文字说明。
- **交互**　[页面组件](../Sisi/App/Edition.swift) 使用可缩放的圆体和衬线体区分操作与摄影标题，分区背景随深浅模式调整。缩放反馈仅改变按钮内容，触控区保持不变。减弱动态效果时关闭按压缩放与局部位移。窄容器和超大字号会让主要入口变为单列，插图限高。翻页手势让位于边缘返回，另有显式上一张及下一张按钮。
- **原创图源**　[六幅街景](../assets/brand/streets.png) 与 [九张贴纸](../assets/brand/stickers.png) 均基于 Sisi 相机鸽子创作。运行资源仅包含各自裁出的图片。新增的场景图、画廊、成绩和筛选均使用本地资源或现有数据。这轮未变更线上后端、网页和内购配置。

## Implementation and polish

- 工程为 `Sisi.xcodeproj`，同名 target 和 scheme，源配置为 `project.yml`。Swift 5 语言模式、UIKit、iOS 17 起。使用原生导航、相机、照片选择器、图像处理和播放器以保持取色位置与实际照片一致。使用系统原生授权流程。工程未引入客户端第三方框架。
- Claude Design、ui-taste、Impeccable 与 design-mobile-apps 用于确立街头摄影杂志的层级。封面颜色每天变，配原创挎相机的鸽子。色册让照片占主要空间，取色页和播放器使用深底。文字、色号和取色标记随背景亮度变化。Garden / GPT Image 2 原创图源、裁切引用和交互位置见 [素材记录](../assets/brand/original-asset-plan.json)。[三屏概念稿](../assets/brand/board.png) 仅供视觉参考。站点用 web-design-engineer 和 design-taste-frontend 调整标题、窄屏阅读和减弱动态效果。
- ui-design-reference、iOS 27 Design、UIKit Max、AVKit 与 Duo 用于核对原生布局。背景和成员视频铺至四边，房间视频等比完整显示，文字与操作区根据容器和非对称安全区定位。窄屏及大字号时多列操作转为纵向，滚动区随键盘调整。取色点使用相对位置。视频可暂停和前后跳转，有声内容支持静音，离开页面或失活时暂停。权限被拒可选照片，索引读取失败阻止覆盖，协议加载失败可重试。
- 已对照 [Apple 的 iPhone Duo 指引](https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo) 和本机 SDK 27.2 声明。SDK 27.1、27.2 配置启用保留区域分支，运行时按可用性避让竖向分隔及顶部遮挡，横向折叠区域增加滚动余量。其他 SDK 沿用安全区布局，升级 SDK 时需复核条件。未验证内外屏切换、键盘与折叠重叠、滚动及草稿连续性、系统选图和拍摄中断、横屏播放、弱网或辅助功能实际效果。
- **内购待配置**。按用户指示，原始及新增 ID、SKU 前缀、价格、币种和数量方案均留空或标注待配置，未接购买、发币或扣费入口，也未创建商店商品。现有功能不收费。上架前按实际商品方案同步配置与协议。

## Online delivery

### Supabase

在用户确认的 Thingtill Org（Pro）下新建 [Sisi](https://supabase.com/dashboard/project/pwkzbusigaucjgygybro)。控制台显示 Healthy，区域为新加坡，Micro 计算资源按小时计费，闲置也计费，预计增加约 10 美元/月，计算费用不可退还。参考 [Supabase 计算费用说明](https://supabase.com/docs/guides/platform/manage-your-usage/compute)。没有暂停、迁移或改动其他项目。

客户端的 [工程配置](../Config/Project.xcconfig) 已写入该项目主机、可公开的 publishable key 和站点主机。服务密钥仅由 Supabase 云函数从服务环境读取。此机默认 Supabase CLI 登录的是另一个组织，本次在已登录 Thingtill Org 的控制台执行。两份 SQL 事务已按顺序在 SQL Editor 提交，控制台报告成功。它们不是可重复执行的初始化脚本，未来切换 CLI 前需先核对项目 ref 并对齐远端迁移历史。内部清单 social_backend 为 connected，未做双账号实测。

**实际回读**

- [业务迁移](../supabase/migrations/202612150001_color_wall.sql) 和 [清理迁移](../supabase/migrations/202612150002_media_retention.sql) 共建 10 张私有表，10 张都启用了 RLS。业务表未给 authenticated 直接查询权限。匿名角色不可执行 color_wall，登录角色可执行。walks 为私有桶，已核对三条存储策略。权限配置参照 [Supabase Storage](https://supabase.com/docs/guides/storage/security/access-control)。
- [账号删除](../supabase/functions/remove-account/index.ts) 与 [媒体清理](../supabase/functions/sweep-media/index.ts) 已部署。当前项目使用 ES256 签名。两函数不依赖旧版共享密钥网关检查，前者要求 Bearer 会话并通过 Auth 的 getUser 验证身份，后者只接受数据库签发的两分钟单次任务凭证。清理 RPC 只授权 service_role，已回读确认 anon 和 authenticated 均无执行权限。请求方不能传入删除目标路径或其他账号 ID。
- 定时任务 sisi-media-retention 已启用，每小时第 9、39 分钟处理失效对象。旧头像与已删除作品附件进入队列，未关联的上传须满 48 小时才入队。后台复查引用后批量删除，失败后租约过期重试。未人为触发清理或删号。发生异常时可先暂停该命名任务并保留队列排查。
- 默认 Auth Site URL 为官网。按用户要求关闭 Confirm email，并保存、刷新控制台后回读 Sisi 的公开 Auth 设置。email 和 mailer_autoconfirm 为 true，disable_signup、anonymous_users 与 apple 为 false。本地 supabase/config.toml 同步关闭 enable_confirmations。注册时用邮箱和至少八位密码，服务端返回有效会话后保存到 Keychain，直接进入首页。已有账号使用密码登录接口，错误不会触发注册或覆盖密码。无需收取注册验证邮件。按 [Supabase 的配置说明](https://supabase.com/docs/guides/auth/general-configuration)，自动确认无法证明注册者控制邮箱，存在他人抢注或填错邮箱的风险。邮箱不作为身份核验依据。支持邮箱仅用于联系。未创建真实账号或实测登录。
- 原生 Apple 入口按 Supabase 的授权服务设置显示，使用 AuthenticationServices 和 nonce，凭据保存到 Keychain。启用前须确认正式 Bundle ID、签名、Apple 登录服务和 Apple 令牌撤销安排。参照 [Apple 账号删除指引](https://developer.apple.com/support/offering-account-deletion-in-your-app/)。
- 聊天草稿受设备文件保护。会话页前台每 6 秒请求一次最新可见 ID、已读信息和缺失的消息，最多展示 100 条。墙按每页 10 条请求，个人主页显示最近 10 条。已加发帖、评论与消息频率限制。未实测跨账号互关、私信、读回、弱网恢复、点赞评论、拉黑或内容处置。
- [媒体记录](media-deployment.json) 中 30 份节目素材与 1 份目录均从公开地址无凭据完整读取，核对 MIME 类型、字节数、SHA-256 和索引关系。9 个 MP4 与 3 个 M4A 另对首尾各 1,024 字节发起分段请求，24 次均为 HTTP 206，范围与内容相符。节目桶仅允许指定类型，单对象上限 50 MB，未添加面向客户端的写入策略。
- 私有 walks 桶与权限不变。会员投稿照片最长边 2048 像素，JPEG 质量参数 0.92。视频使用 720p 导出预设和分享元数据过滤，上传限制小于 25 MB。私有图片不设公共磁盘缓存，视频按需申请短期签名地址。

**内容审核**

在受信任的后台以管理员身份查看 sisi.posts 待审记录、sisi.members 的 pending_avatar、sisi.reports 中 resolved 为空的举报。核对私有媒体和正文后，使用 sisi.review_card 的作品 ID 与 revision 或 sisi.review_portrait 的成员 ID 与待审对象路径作出决定。内容已变化时旧版本审核会拒绝。sisi.resolve_report 按类别与目标处理举报，需明确是否移除违规内容。普通成员不能审批。仍需安排实际值守人员和举报响应，未模拟人工审批。

### Cloudflare Pages

已发布 [官网](https://sisi-colorwalk.pages.dev/)、[用户协议](https://sisi-colorwalk.pages.dev/terms/) 和 [隐私政策](https://sisi-colorwalk.pages.dev/privacy/)。只部署 site 目录，主分支 main，生产版本 53ccc42d-3194-4ca0-bb81-e524c95c5441。官网展示街头宾果、图鉴和小游戏。协议及隐私说明已同步免验证注册与本地记录规则。三页和八项静态资源的 HTTPS 回读均为 200，响应内容与本地一致。已逐页核对最终 URL、标题、正文、导航和公开邮箱 Sisihelpumore2026@gmail.com，未发信验证收件。已核对 CSP、权限策略和来源策略。内部清单 public_pages 为 verified。App 通过 WKWebView 加载同站页面，明确点按该邮箱可唤起邮件应用，无法打开时提供复制。App 内渲染未实测。

## Size

本轮从网上选入的 27 份源素材共 364,271,508 字节。9 个视频 96,082,091 字节，3 条音轨 8,842,723 字节，18 张照片及截帧 2,424,272 字节。共计 107,349,086 字节，约 102.38 MiB，较原始文件合计减少 70.5%。另有 1,745 字节的节目目录。媒体和目录均在打包范围外。已做媒体解码、首中尾抽帧、帧数及音量核对，没有实际听审或在 App 内播放。

`Sisi/Resources` 包含 79 个源文件，合计 5,965,980 字节，约 5.69 MiB。移出四套旧封面、两条旧音轨与空播放配置后，减少 1,872,383 字节。较大项为 1024 像素图标 1,260,938 字节、封面鸽子 692,150 字节。已查看原图与裁切，图标保留不透明底。仅引用适配尺寸的运行资源。概念稿、生成原件、站点、后端和内部记录均排除在 App 资源之外。新项目无旧包可比。私人照片占用取决于用户保存量，预览内存缓存的成本上限设为 32 MiB。没有 .app 或 IPA，无法确认最终体积是否达到 50 MB 目标。

## Handoff

2026-12-15 对照 [Apple App 审核指南](https://developer.apple.com/app-store/review/guidelines/) 的 1.2、2.1、2.3、2.5.14、2.5.19、4.2、4.3、4.8、5.1.1、5.6。城市实拍取色和连续色册是独立主功能。拍照时请求相机，录制投稿视频时才请求麦克风，系统选择器仅读取选中项，无位置请求。通话只含等待和退出流程，无录音、录像或广告跟踪。公开发布前应接通实时能力或收起无法完成连接的操作，并结合实际发布版本复核隐私清单、商店数据披露、权限提示、社区治理、账号删除、真实截图与审核说明。

临时标识 `app.sisi.colorwalk` 尚未确认，签名团队和 Apple 能力待配置。公开支持邮箱已按用户指示发布。审核人员与演示账号、商店经营主体信息及内购方案待落实。

交付检查 `audit_app_repo.py` 在清单阶段退出，原因是内购前缀、商品列表、原始 ID 和新增 ID 依用户要求留空。该脚本的后续检查未执行。另行核对工程的 27 个 Swift 文件、资源目录、隐私清单和新增文件清单。仓库在工作期间出现提交 53e2bea，保留原提交，未执行提交、推送或回退。`git diff --check` 不覆盖未跟踪文件，需另查新增文本。未编译、测试、运行分析器、启动模拟器或真机、验证签名、沙盒交易、音视频播放、折叠状态切换或双账号业务路径。当前版本尚未具备送审条件。
