# Sisi · 城市寻色

2026-12-17 更新。用户选定「城市寻色」，要求在当前项目开发新包，并指定消耗型金币内购。当前交付含英文 iPhone 客户端源码、原创美术、Supabase 后端与 Cloudflare Pages 站点。原仓库无可迁移的应用、账号、商品、媒体或签名配置。

实机走查可参照[产品验收路线](PRODUCT_ACCEPTANCE.md)。清单中的预期结果尚待实际操作核实。

## Product

面向喜欢散步和街拍的人。**社交优先**是 Sisi 后续功能、导航和视觉设计的共同方向。用同一种颜色认识不同城市的摄影者，把沿路三个细节收进色卡，再约朋友一起拍、听歌或聊作品。房间与通话为后续的实时社交保留入口。

- **Today** 直接显示当天的目标色、十六进制值和街头线索。按本机日历轮换 21 题，2026-12-15 是 Tangerine，目标色为 #FF702C。可在市场找橘色塑料筐，在路口找单车反光片，再找咖啡店的雨篷。没有定位或指定城市限制。
- **Camera / Photos** 今日任务直接展示拍照和选图入口。重复选择同一张照片时在取色前提示重选。点按照片取色，也可以请应用在 14 × 14 个候选点中推荐近似色。按照片实际显示区域换算坐标，读取最多 7 × 7 个像素的平均 sRGB 值，用 OKLab 距离给出提示。用户能保留偏色，重复的相同照片不能占两格。
- **My book** 保存照片副本、相对坐标、实取色值、日期和可选手填城市。三张收齐自动进入色卡，照片、下方色号和复制顺序一致，可查看单图、移除或补拍。没走完的旧题可在色册继续。游客和不同账号分目录存放，登录不会迁移游客作品。删除本地照片和撤回已发布内容是独立操作。
- **City wall** 提供最新、今日同色和已关注作品，个人页另有点赞记录。完成的账号色卡可主动投稿，附文字及可选 20 秒内视频。已填写城市的卡片在每次新投稿时默认选 Hide city，只有选 Show city 才提交城市字段的实际值。选项不改变私人色册、照片内容或手写说明。通过审核才面向其他成员展示。投稿页在同一次编辑中用固定 ID 和对象路径重试并核对回执。按文件显示进度，上传期间可停止，恢复时跳过已确认的文件。发送审核请求后停止按钮移除，返回回执后可直接查看状态。带文案或视频的草稿退出前询问是否丢弃，上传时返回会先停传。发送审核请求前，原卡保存待核对 ID。收不到回执时 Check submission 只查结果，Check later 可返回原卡再查。重新打开原卡先查询待核对 ID，确认收到后更新最近投稿 ID，确认未收到时保留之前的投稿链接。服务端未确认时不新建另一条投稿。只保存标识，不保存远端素材或审核结果。旧色卡不自动匹配历史投稿，过往作品从个人主页查看。退出编辑后不保证恢复未提交的附件。无自动投稿、预置社交内容或虚假粉丝。

### Explore & play

登录后从底部 Play 进入寻色与游戏。My book 也能打开图鉴和调色板。街头地图、摇杆、即拍相机、集章册四张原创插画区分各个入口。色块显示实际颜色数据，配有文字或色号和辅助功能标签。

- **自由寻色**　可以输入三位或六位 HEX、从图鉴选色、从照片或游戏取色，或用 Pick a color for me 优先抽未收集的颜色。每种颜色优先继续未完路线，完成后可重开。同日可开多条路线，按独立 ID 保存，每日挑战单独计数。旧色册缺少自由路线标识时视为每日路线。保存第一张才建立色册记录。
- **城市接力**　已通过审核的 City wall 作品下，点任一色值就能开始自己的寻色。照片详情支持滑动切图和单张重试，选择色号只把目标色带入本地路线，不会把原作者照片或账号资料复制进色册。自己的作品仍须明确选择并提交审核。
- **Color passport**　可点开 21 个颜色查看线索和历史照片，回到原卡片或继续拍。图鉴依据色册中每个取色点的实际颜色，找 OKLab 距离小于 0.14 的最近目标色。取色页使用同一规则预告结果。全色册按保存后 JPEG 的 SHA-256 摘要去重，同一照片多次取色只算最接近的一次。汇总手填城市数和完成卡片数。
- **Street bingo**　市集日、雨后和黄金时刻各有一块九宫格。根据图鉴进度计算横、竖、斜方向共八条线，支持随机抽一个空格。先前保存的每日照片也能点亮格子，删除照片会重新计算进度。例子是选择 Market day，依次让邮筒、绿瓷砖、银杏叶匹配 Tomato、Jade、Ginkgo，填满首行。
- **Palette studio**　拍照、选图或从已有照片点 Extract palette。在设备上缩采样到 48 × 48，用 OKLab 聚类，取最多五个接近各组中心的样本色。可保存、改名、复制整组 HEX、删调色板或挑单色出发。只保留调色板标识、名称和颜色。删除照片与删除调色板彼此独立。
- **Color arcade**　Odd one out 找九格中不同的一格，Color memory 先记色再从四格中选，Light ladder 将五档明度由暗到亮排序，支持撤回。每局五轮，色差逐渐减小。题色取自街头色题或私人色册，提供逐题答案、本机最佳成绩、游玩与满分次数、重玩及用末轮色出发。无倒计时。
- **存储和适配**　调色板与成绩保存在当前游客或用户目录的 play.json，原子写入，启用完整文件保护，不同步到线上。删除当前账号会清除该设备上对应目录。新页沿用 WalkPage 的安全区、键盘、滚动与折叠避让。当前局的题目、选择、分数、当前棋盘与输入由控制器持有，布局变化不会主动重新出题。中途退出游戏不保存当前题。

### Community

**代表路径**　假设作者主动提交了成都的橘色雨篷三联照，审核通过后可在同色墙或作者主页看到。照片和视频共用这条作品的 ID。点 Like 可取消，Comments 进入该作品的讨论和输入框。Watch clip 进入等比播放器。已审核的帖子可直接点赞或进入同一讨论。会员视频重试时重新获取短期签名链接，房间节目重新请求在线目录。点作者名进入头像、昵称、作品和关注关系，互关后可点 Message。任一方未关注时保留草稿且不能发送。任一方拉黑后隐藏内容、解除关注并禁止发送，解除拉黑后不自动关注。服务端写入消息时再次检查关系。

收件箱在前台打开时每 12 秒自动刷新，也可手动刷新。Unread 统计未读会话数，每个会话内标出未读消息条数，邀请选人页保留所有可见会话。私信每页 60 条，以服务端时间和消息 ID 翻页，最新页每 6 秒、历史页每 18 秒核对可见 ID 和增量。失败后退避至最多 90 秒。网络短暂中断时保留当前屏幕已加载的内容。服务端拒绝访问时清空对应内容。历史页提供返回最新消息的入口。页面在前台且无遮挡时，间隔 400 毫秒复核气泡可见范围，只发送两次均达标的对方消息 ID。邀请与文字合计不超过 1,000 个 Unicode 标量，邀请超长时保留原文，消息发送后只清除对应草稿。私信和评论的请求回执丢失时按消息 ID、作者和正文核对最近 100 条，同一份未改动草稿重试复用原 ID。评论限 350 个 Unicode 标量，离开前询问是否丢弃未发送的评论。

审核账号待提供。普通入口为 Inbox → New chat → 互关好友 → 输入消息 → Send。应由获准的两个演示账号正常互关，走上述投稿和私信流程。示例消息 “What time did you catch that orange light on the café awning?” 仅作准备说明，尚未写入任何会话。

## 社交优先和房间

[三屏设计稿](../assets/brand/social.png) 展示社交首页、声音房间与视频等待页的构图方向。它是概念稿，实际页面使用 UIKit 动态排版，尚无运行截图。[早期人物封面](../assets/brand/stations.png) 已归档。当前房间使用 Supabase 上的节目照片，会员头像继续取自私有存储。[六个操作图](../assets/brand/call-buttons.png) 用在语音、视频、麦克风、声音输出、挂断和房间入口。

- **首页**　没有已保存会话时，启动、退出和删号后均显示独立[登录页](../Sisi/Community/AccountPage.swift)。恢复已有会话或成功登录后进入 City wall。未登录时只提供一键登录和协议勾选、查阅。登录后底部提供 City、Rooms、Play、Inbox 和 Me，详情页按原路返回。首页显示 Find friends、今日色题和已完成张数，城市墙按最新、今日同色或关注筛选。点三联照打开作品，点评论直接到讨论区，点 More 可按作者身份管理或举报。Me 提供私人色册、点赞作品、好友、关注与粉丝列表。
- **房间**　Rooms 进入 [房间列表](../Sisi/Rooms/Stations.swift)，按视频、语音或收藏筛选。在 [房间页](../Sisi/Rooms/StationPage.swift) 可保存节目、邀请朋友、以节目色出发。Films、Colors、People 分开显示节目、色题和作者。打开 People 后从 City wall 同色的最近一页已审核作品中选择至多三位不同的作者，点开主页、作品及评论。没有作品时显示征集提示。作者与听众身份分开。收藏经 Supabase 保存到当前账号。首次打开房间或 Saved 列表时，只合并旧 play.json 中已知的房间标识，服务端保留已取消状态，回执成功且身份一致后才移除旧标识。私人色册、调色板、成绩、未发草稿和旧游客数据不参加迁移。
- **好友与同色邀请**　Find friends 默认显示首批粉丝中至多 3 位可回关的人，以及可见的最新一页作品中至多 5 位不重复的其他作者。已选邀请可随找人、回关进入会话草稿。支持按至少两个字符的完整昵称或 12 位好友码查找，好友码来自公开成员 ID 的前 12 位十六进制字符，仅用于查找。从房间、每日挑战、色卡或游戏结算选邀请，可以从最近会话或互关好友列表中选人。在对方主页打开新对话也能用 Invite to a room or walk 选择节目或今日色。空草稿直接附上邀请，有原文时由用户选择添加。邀请可单独移除，更换时需确认。正文与邀请分开编辑，存草稿和发送时拼回原有文本协议。只有点 Send 才走原有的互关、拉黑和服务端校验。消息末尾的已知房间邀请或六位 HEX 邀请生成可点卡片。声音房间发出的邀请还带曲名和版本，打开后预选同一条音轨。旧邀请仍可进入对应房间。用户输入的外部链接或文件路径不能指定节目。色题邀请只含目标色，不附照片、位置、私人文件或身份凭证。点色题后开始或恢复自由寻色。
- **举报和拉黑**　选择举报原因后显示影响，再点 Send report 才提交。举报个人资料会让双方互不可见，解除拉黑不撤销举报。单独拉黑会移除双方关注关系，解除后不恢复互关。只有服务端确认后才反馈成功。
- **声音房间**　Vinyl Club 默认选中 Closing Time，Rain Letters 默认选中 Ocean Noise。点 Play 或 Listen together 才加载声音。切换曲目会停掉旧音轨并保留静音偏好。可暂停、静音、重播或前后跳转 15 秒，加载失败可重试。Listen together 用设备时间对曲长取余定位播放位置，播完重新对时。双方需要对同一版本各自点 Listen together，时钟、缓冲和网络会造成偏差。它不查询其他听众或远程控制对方播放器。按时钟收听时，进入邀请和该私信可继续听，能手动停止。切到通话、退出房间链路或应用失活时暂停。没有实时收音、语音上麦或在线人数。
- **通话和加入房间**　用户明确要求加入未接通阶段的界面。作者主页和私信中的 Voice call 与 Video call 会先复查互关和拉黑。房间中的 Join voice 和 Join video 可直接打开 [等待页](../Sisi/Rooms/CallPage.swift)。页面显示 Waiting to connect…，可以挂断或调整接通后的麦克风、音频输出和视频偏好。等待 25 秒后显示 Couldn’t connect，可以重试或退出，好友通话还可回到私信。等待页不申请权限、不采集、不发送信令、推送或未接来电，也不会宣称对方已收到呼叫。清单 calls_enabled 为 false，核对的是实时能力。
- **视频房间**　Blue Hour 和 Market Light 均已接入含环境声和配乐的竖片。用 Play episode 进入 [节目播放器](../Sisi/Community/ClipPage.swift)，可以暂停、静音和跳转。10 部有声节目标注 Replay。播放器按画幅等比显示，保留独立操作区。35 段无声短片使用 Silent short 并隐藏静音控件。实际直播需独立的推流、接收、状态及内容治理能力。未启用之前不展示虚构的直播、观众或实时互动数据。

### 房间节目

[线上节目索引](https://supabase.com/dashboard/project/pwkzbusigaucjgygybro/storage/files/buckets/sisi-programs) 关联 154 份媒体，包含 45 段视频、102 张图片及 7 条音轨。按场景和拍摄系列挑选，排除了以名人或网红为卖点的内容。未独立核验每位出镜者的社交平台身份和个人肖像授权文件。全部媒体已上传 [Sisi 的私有节目桶](https://supabase.com/dashboard/project/pwkzbusigaucjgygybro/storage/files/buckets/sisi-programs)，由 App 按需获取。照片中的人物不映射为会员、通话对象或在场主播。原始页面、摄影者、音频作者、文件规格和来源对应关系见 [媒体记录](media-deployment.json)。

| 房间 | 成片或音轨 | 内容 |
| --- | --- | --- |
| Blue Hour | [夜街短片](../assets/programs/Episodes/blue-hour.mp4) · 00:32 | 蓝光下的回望和雨后街道交替出现。保留街道声音，配 HoliznaCC0 的 [Ease into Night](https://freemusicarchive.org/music/holiznacc0/public-domain-lofi/ease-into-night-lofi-relax-chill/)。 |
| Market Light | [市集短片](../assets/programs/Episodes/market-light.mp4) · 00:44 | 四个选水果的镜头，配 [市集环境录音](https://commons.wikimedia.org/wiki/File:Market_recorded_audio.ogg) 和 [Peaceful Drift](https://freemusicarchive.org/music/holiznacc0/public-domain-lofi/peaceful-drift-lofi-nostalgic-calm/)。 |
| Vinyl Club | [双曲连播](../assets/programs/Radio/vinyl-club.m4a) · 04:37 | HoliznaCC0 两首完整的 Lo-fi 器乐曲，曲间交叉淡化。 |
| Rain Letters | [Drew Johnson 版](../assets/programs/Radio/rain-letters.m4a) · 01:17 和 [Deena Rhoads 版](../assets/programs/Radio/rain-letters-alternate.m4a) · 01:13 | [The Rainy Day](https://librivox.org/the-rainy-day-by-henry-wadsworth-longfellow/) 的两次英文朗读，分别混入 [窗边雨声](https://commons.wikimedia.org/wiki/File:Rain_against_the_window.ogg)。朗读者与节目照片中的人物无对应关系。 |

[人物照片](../assets/programs/Portraits) 中每个房间有两张主图，一张用于列表、收藏、邀请和房间等待页，另一张用于详情。四张入口封面分别是 [霓虹街拍](../assets/programs/Portraits/neon-camera.jpg)、[橘子摊](../assets/programs/Portraits/orange-stall.jpg)、[唱片店](../assets/programs/Portraits/record-crates.jpg) 和 [暖灯录音室](../assets/programs/Portraits/late-night-mic.jpg)。[最早的七段无声短片](../assets/programs/Clips) 由各房间的 Films 进入。Blue Hour 收录居家挥手，Market Light 收录咖啡馆，Vinyl Club 收录唱机和两段吉他，Rain Letters 收录录音室与暖灯客厅。初始视频的同名首帧见 [Frames](../assets/programs/Frames)。窗边吉他的开场是窗帘，第 14 秒画面另用于 Vinyl Club 的窗边光影照片。两个视频房间的短片都有配乐和环境声，未将后配声音标为现场对话。

### 第二批节目

这批共有 4 部有声横片、4 张对应首帧、4 条音轨和 8 张照片。每个房间新增两张寻色照片，卡片显示摄影者和实取色号。点照片开始或恢复该颜色的寻色，点 Invite a friend 只邀请对方寻找这个颜色。四部横片可从 Films 打开。播放器列出原作来源及适用的许可链接。

| 房间 | 新增节目 | 照片色题 |
| --- | --- | --- |
| Blue Hour | [City lights, set to music](../assets/programs/Episodes/night-notes.mp4) 2:45。旧金山夜景接入窗灯谱曲实验。开场的无声航拍配 Ease into Night。 | [Window glow](../assets/programs/Portraits/neon-glass.jpg) · [Fairy lights](../assets/programs/Portraits/blue-bokeh.jpg) |
| Market Light | [Keng’s market garden](../assets/programs/Episodes/market-greens.mp4) 2:51 和 [Sunday in Nairobi](../assets/programs/Episodes/market-beads.mp4) 0:32，保留采访和逛市集原声。 | [Citrus peel](../assets/programs/Portraits/winter-citrus.jpg) · [Market stall](../assets/programs/Portraits/orange-counter.jpg) |
| Vinyl Club | [Karliku 合奏](../assets/programs/Episodes/evening-chorus.mp4) 2:33、[Closing Time 弹唱](../assets/programs/Radio/closing-time.m4a) 2:21、[Frog in the Well 吉他独奏](../assets/programs/Radio/well-strings.m4a) 1:19。 | [Stage lights](../assets/programs/Portraits/stage-rose.jpg) · [Honey wood](../assets/programs/Portraits/honey-guitar.jpg) |
| Rain Letters | [Ocean Noise 双人访谈](../assets/programs/Radio/tidal-voices.m4a) 8:10、[Rain in Kelowna 街头雨声](../assets/programs/Radio/kelowna-rain.m4a) 30:00。 | [Wet lawns](../assets/programs/Portraits/rain-arcade.jpg) · [Wool hat](../assets/programs/Portraits/rain-cup.jpg) |

### 第三批节目

2026-12-17 从 [Pexels](https://www.pexels.com/license/) 选取 32 段短片和 40 张照片。每个房间新增 8 段短片、8 张对应首帧、10 张寻色照片。Blue Hour 聚焦霓虹灯和车流，Market Light 包括花摊和果蔬市集，Vinyl Club 包括唱针、调音台和钢琴，Rain Letters 包括雨伞、街灯和咖啡。保留 4 段有声短片的声音，另外 28 段标注为无声。每张新照片按卡片裁切比例缩至 132 × 140 后取一个 sRGB 样点，坐标及色号记录在媒体清单中。

Films 每页最多 3 部，Colors 每页最多 4 张，每间房共有 12 张色题。页码按栏目分别保存至离开房间，翻页不打断音轨。播放页展示新短片作者和原始链接，寻色照片下方显示摄影者。新增媒体只从线上读取，工作区仅新增发布记录、文件名映射和展示信息。

### 素材交接

第二批 17 份来源原件保留在本机 `assets/programs-source/2026-12-17`，不进入版本库或 App。云端只发布处理后的节目文件和目录。没有采集 Instagram 账号或将出镜者作为可联系用户。新内容均沿用同一房间入口，没有按人群切换的展示路径，没有新增付费、评分或通话权限。

[线上目录](https://supabase.com/dashboard/project/pwkzbusigaucjgygybro/storage/files/buckets/sisi-programs) 将 [逻辑文件名](../assets/programs/programs-v3.json) 映射到带 12 位 SHA-256 前缀的版本文件名。[ProgramMedia](../Sisi/Rooms/ProgramMedia.swift) 通过 walk-media 申请短期签名地址，从 CloudHost 指定的 HTTPS 项目取当前目录，仅接受同一节目桶下与请求同名、同扩展名的版本文件。并发请求只共享进行中的目录或同尺寸图片下载。临时会话关闭 URL 缓存，每次重新请求都忽略本地缓存。开发清单的内存和磁盘缓存容量均为 0。清单格式要求的最长时间字段取最小允许值 1 秒，未启用缓存，应用不读取该字段。节目图离开窗口或应用进入后台时释放，返回后重新联网取图。图片请求失败时提示重试，房间列表和房间页可批量重试。AVPlayer 按需播放远端地址，仅使用正常播放缓冲。没有离线下载、旧目录重试、本地替代媒体或第三方备用播放地址。

[v1](../assets/programs/programs-v1.json) 和 [v2](../assets/programs/programs-v2.json) 仅供历史版本使用。替换时保留逻辑名称，上传新版本的媒体和同名首帧，核对完整回读和分段响应后再更新目录。本版只读取 v3。若改变标题、时长、朗读者或新增节目，需要同步更新 [Station](../Sisi/Rooms/Stations.swift) 和来源记录。旧版随包封面、音轨及空配置保存在 [归档目录](../assets/brand/archive)，不随包分发。

## 页面设计与导航

[第四版产品说明图](Sisi-UI-Overview-v4.png) 共 28 屏，沿用[第三版](Sisi-UI-Overview-v3.png)的前 23 个编号。第 12 屏更新了私信未读分隔，第 24–28 屏依次展示历史消息、充值页下半段、金币明细、退出前核对购买和删号重试。[静态排版稿](Sisi-UI-Overview-v4.html)复用上一版未变化的画面与项目素材。昵称、作品、聊天和账目均为示例，长页仅展示部分内容，尚未核对设备上的换行与裁切。

早期版本可查看[第二版](Sisi-UI-Overview-v2.png)、[第一版](Sisi-UI-Overview.png)和[六屏静态对照稿](SISI_UI.html)。

- **主页面**　City 保留 Sisi 品牌名。Rooms、Play、Inbox 和 Me 直接从筛选栏、路线插画、聊天入口和个人封面开始，底部导航显示当前位置。从其他页面进入同一功能时保留返回操作。收件箱使用分隔线、加粗姓名和未读数量区分对话。
- **内容与导航**　背景和滚动区域铺到屏幕边缘。Me、个人主页、Play、房间详情和短片从顶部开始显示封面或播放器。登录插画和欢迎赠礼插画铺到各自容器的顶部。横屏下限制宽幅插画高度，文字和返回键避开系统遮挡。视频保持原比例并保留 Replay 或 Silent short 标记。选路线时直接显示 Pick a route，色卡以城市或颜色为标题。通话类型保留在返回键旁，等待状态和通话能力不变。
- **滚动边界**　五个主页面可以滚动到导航条背后，末项滚到底时完整露在导航条上方。评论定位、房间翻页和输入框定位会为状态栏留出空间。私信消息仍在固定标题和输入栏之间滚动，已读判定沿用消息实际可见范围。
- **按钮层级**　主操作沿用橙色或深色印刷底。找朋友、色册和视频入口搭配小插画，邀请使用薄荷绿地图。播放与暂停使用亮黄底。刷新、更多和翻页等次要操作保留浅色衬底与至少 44 × 44 点的点击区域。不可用的翻页和快进操作降低不透明度。协议、作者名和素材来源保留文字链接。

- **城市墙**　今日色主卡展示名称、色值与进度，保存照片后使用这次散步最近一张照片。最新列表为空时只保留主卡上的寻色入口。三张作品照按左、右上、右下排列，色值按相同顺序展示。点列表中的组图先进入讨论页，在讨论页点任意一张查看原比例大图。
- **节目与消息**　房间按当前筛选结果显示首张大封面和后续小封面，数量来自节目清单。收件箱按姓名首字和未读文字区分会话。标准邀请在聊天里拆成留言和一张可点卡片。收到单独一张邀请时，卡片下方提供 Report。邀请文字的发送、草稿及解析协议保持不变。
- **个人页与充值**　个人页先展示资料、社交关系、色册和点赞作品，再展示钱包。充值页先列用途与免费范围，数量和美元参考价分行显示。点选档位后才向 Apple 查价，确认弹窗展示商店返回的价格。

[探索、路线、游戏厅设计稿](../assets/brand/edition.png) 用于说明构图。画面由图像工具生成，字体、文字换行、按钮色与屏幕可见范围以实际运行效果为准。稿件不作为运行截图使用。所有页面仍由 UIKit 布局，标题、操作、色值和进度都由应用提供。

- **今日封面**　从城市墙或色册进入，点左上角原路返回。当天的色值铺满上半页，未取色时是相机鸽子，保存第一张后切换成这次散步的照片。右上角打开 My book，拍摄入口下方可邀请好友。
- **探索与路线**　浅黄色探索页会根据当天颜色推荐宾果路线。路线下可直接邀请好友一起寻色，Color passport 入口展示收集进度。点 Street bingo 进入选路线页，市集、雨后、黄昏分别用暖黄、青蓝和粉色衬托。每幅街景下方有该路线的实际进度。图鉴保留所有颜色及只看未收集两种视图。
- **游戏和成绩**　深靛蓝游戏厅中，放大镜、成对纸牌和台阶分别代表三款游戏。答题区保留原始题色。My scores 独立汇总已游玩次数、最佳分数、满分次数，可点游戏重玩。未开始的项目不展示模拟分数。
- **摄影集**　My book 能筛选所有、未完成和已完成路线。Photos 由系统选择器提供。首张保存后，Photo roll 用原始照片和实际取色作为图注底色，可左右滑动或点按翻页、回到原卡及再次寻色。Cities 进入城市索引，按手填城市名忽略大小写归组，空名保留在 No city yet。按城市浏览沿用画廊，返回时用照片 ID 恢复位置，移除当前照片后选择相邻项。无需定位，未改动色册结构。
- **社区和账号**　城市墙空态按完成进度引导拍照或查看原卡，最新页还可直接进入两个房间。个人主页没有投稿时用晾晒照片的街景引导开始今日任务或打开色册。实际投稿由服务端返回。登录页使用[海滨街景](../assets/brand/welcome-street.png)和短句 “Spot a color. Find a friend.”，单一主按钮为 Sign in with one tap。宽屏时采用左图右文。协议在按钮下方，勾选说明按实测文字宽度分配空间，宽度不足时链接换行。Terms 与 Privacy Policy 在勾选前即可分别打开，返回后保留原勾选状态。勾选框默认关闭，未勾选时点登录只显示提示。收件箱按已读状态区分，整行可点按。聊天正文和发送状态保留文字说明。
- **交互**　[页面组件](../Sisi/App/Edition.swift) 使用可缩放的圆体和衬线体区分操作与摄影标题，分区背景随深浅模式调整。缩放反馈仅改变按钮内容，触控区保持不变。减弱动态效果时关闭按压缩放与局部位移。窄容器和超大字号会让主要入口变为单列，插图限高。翻页手势让位于边缘返回，另有显式上一张及下一张按钮。
- **原创图源**　[六幅街景](../assets/brand/streets.png) 与 [九张贴纸](../assets/brand/stickers.png) 均基于 Sisi 相机鸽子创作。运行资源仅包含各自裁出的图片。新增的场景图、画廊、成绩和筛选均使用本地资源或现有数据。登录页和站点使用相同的登录说明。

## Implementation and polish

- 工程为 `Sisi.xcodeproj`，同名 target 和 scheme，源配置为 `project.yml`。Swift 5 语言模式、UIKit、iOS 17 起。使用原生导航、相机、照片选择器、图像处理和播放器以保持取色位置与实际照片一致。使用系统原生授权流程。工程未引入客户端第三方框架。
- Claude Design、ui-taste、Impeccable 与 design-mobile-apps 用于确立街头摄影杂志的层级。封面颜色每天变，配原创挎相机的鸽子。色册让照片占主要空间，取色页和播放器使用深底。文字、色号和取色标记随背景亮度变化。Garden / GPT Image 2 原创图源、裁切引用和交互位置见 [素材记录](../assets/brand/original-asset-plan.json)。[三屏概念稿](../assets/brand/board.png) 仅供视觉参考。站点用 web-design-engineer 和 design-taste-frontend 调整标题、窄屏阅读和减弱动态效果。
- ui-design-reference、iOS 27 Design、UIKit Max、AVKit 与 Duo 用于核对原生布局。会员投稿及房间视频采用等比显示，播放区与操作区分离，文字与操作区根据容器和非对称安全区定位。窄屏及大字号时多列操作转为纵向，滚动区随键盘调整。取色点使用相对位置。视频可暂停和前后跳转，有声内容支持静音，离开页面或失活时暂停。权限被拒可选照片，索引读取失败阻止覆盖，协议加载失败可重试。
- 已对照 [Apple 的 iPhone Duo 指引](https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo) 和本机 SDK 27.3 声明。SDK 27.1、27.2、27.3 配置启用保留区域分支，运行时按可用性避让竖向分隔及顶部遮挡，横向折叠区域增加滚动余量。主导航、聊天标题和输入栏与正文共用安全内容宽度，底栏跟随键盘和底部遮挡变化。其他 SDK 沿用安全区布局，升级 SDK 时需复核条件。未验证内外屏切换、键盘与折叠重叠、滚动及草稿连续性、系统选图和拍摄中断、横屏播放、弱网或辅助功能实际效果。

### City Coins

[充值界面](../Sisi/App/CoinPage.swift) 位于 Me → City Coins。[账本客户端](../Sisi/App/CityWallet.swift) 使用 StoreKit 2。下面 9 个商品的类型均为 Consumable，平台 iOS。价格单位是美元，按美国商店基准价填写。商品 ID 没有统一前缀，均为 16 位小写字母。沿用的 7 个 ID 与其价格保持不变，金币数全部调整。本表是建档清单，尚未在 App Store Connect 核实或写入。

| 美元 | 金币 | 商品 ID | 来源 | 英文展示名 |
| ---: | ---: | --- | --- | --- |
| 0.99 | 500 | `mvonpijjjpziojxy` | 原有 | 500 City Coins |
| 1.99 | 1,050 | `lpyfmvvkzuewvemm` | 原有 | 1,050 City Coins |
| 2.99 | 1,620 | `rftnqkzpjwbsvxhe` | 新增 | 1,620 City Coins |
| 4.99 | 2,800 | `ygwpllefomaegeav` | 原有 | 2,800 City Coins |
| 9.99 | 5,900 | `fynulukwomjsaxbv` | 原有 | 5,900 City Coins |
| 19.99 | 12,400 | `jtrkeznbudjwexxt` | 原有 | 12,400 City Coins |
| 29.99 | 19,200 | `ukdzgqhvxsrlcwna` | 新增 | 19,200 City Coins |
| 49.99 | 33,500 | `cxclcyrmtkbeyamd` | 原有 | 33,500 City Coins |
| 99.99 | 72,000 | `bfqcrxagwnzezmyy` | 原有 | 72,000 City Coins |

- **购买**　列表只用随包的档位。点击一档后检查未完成交易，调用 [Product.products(for:)](https://developer.apple.com/documentation/storekit/product/products(for:)) 请求该 ID，核对类型、美国商店价格、服务端档位和 Bundle ID，显示 Apple 返回的本地价格，由用户确认，再用当前场景的系统购买界面付款。无订阅、自动续费或模拟入账。使用 Supabase 身份 UUID 作为 appAccountToken，当前交易验签路径不要求 App Store Connect 的数字 Apple ID。
- **入账**　监听 [Transaction.updates](https://developer.apple.com/documentation/storekit/transaction/updates)，登录与回前台处理 [Transaction.unfinished](https://developer.apple.com/documentation/storekit/transaction/unfinished)。经 StoreKit 和服务端双重确认再 finish。取消、待批准或验签失败时不发币。网络中断可在余额下方的 Check purchases 重试未完成交易。待批准和未确认交易按账号分别写入受保护的文件。启动时核对未完成交易并重新提交有签名的待确认凭证。待批准不发币，同一商品只能在确认已拒绝或已取消并重新核对后清除提醒。普通退出前复查交易。Coin activity 按环境分页展示明细，用户可复制交易号向支持邮箱求助。消费确认后重新查询当前余额与已解锁状态，余额变化需再次确认。已交付的消耗品不能在新匿名账号恢复。服务端保存交易编号用于去重，已购买金币无有效期。沙盒购买额度和正式购买额度分列，首登赠额按账号共享。处理设备收到的签名撤销交易，未配置独立的 App Store Server Notifications V2，不能保证用户离线时及时处理退款。
- **赠礼**　金币迁移生效后注册的账号首次初始化账本获赠 360，按账号唯一发放。City 首页展示日落街景与原创相机鸽子金币，开启减弱动态效果时保留静态图。弹窗显示后确认已读，可以直接打开今日任务或留在城市墙。网络重试不重复发币。已有用户不追溯发放，退出重建的匿名账号属于另一个身份。
- **消费**　My book → 完成三张照片的色卡 → [Color lab](../Sisi/App/ColorLabPage.swift)。Neon palette 每张卡 120，支持保存、复制与逐色寻色。Three-stop trail 每张卡 240，三站各收集三张照片，色册中对应目标的自由寻色卡计入进度。扣费前展示成本和预计剩余，确认后按账号、环境、卡片和玩法去重。额度不足会进入充值页显示差额，补足后可返回重新确认。若从不足转为足额发生在查价期间或购买确认前，提示返回玩法，不自动发起本次支付。保留完整原卡才能重新打开。私信、通话、房间、互动、邀请与基础寻色不收费。
- **同步**　Me、充值和 Color lab 共享余额。入账及消费直接应用带版本的账本快照。可见期间用 [Supabase Realtime](https://supabase.com/docs/guides/realtime/protocol) 订阅本人余额行，变更通知只触发重新读取，连接中断后退避重连，正常每 45 秒另行同步，离线退避至 90 秒。离线明确标注旧余额。登录切换清空之前的状态并校验返回账号。旧同步请求迟到的错误不能覆盖较新的成功回执。如果退出或删号确认期间余额或待处理购买标记发生变化，保留当前账号并提醒查账。

## Online delivery

### Supabase

在用户确认的 Thingtill Org（Pro）下新建 [Sisi](https://supabase.com/dashboard/project/pwkzbusigaucjgygybro)。控制台显示 Healthy，区域为新加坡，Micro 计算资源按小时计费，闲置也计费，预计增加约 10 美元/月，计算费用不可退还。参考 [Supabase 计算费用说明](https://supabase.com/docs/guides/platform/manage-your-usage/compute)。没有暂停、迁移或改动其他项目。

客户端的 [工程配置](../Config/Project.xcconfig) 已写入该项目主机、可公开的 publishable key 和站点主机。服务密钥仅由 Supabase 云函数从服务环境读取。此机默认 Supabase CLI 登录的是另一个组织，本次在已登录 Thingtill Org 的控制台执行。六份 SQL 迁移已按顺序在 SQL Editor 提交，控制台报告成功。它们不是可重复执行的初始化脚本，未来切换 CLI 前需先核对项目 ref 并对齐远端迁移历史。内部清单 social_backend 为 connected，未做双账号实测。

**实际回读**

- [业务迁移](../supabase/migrations/202612150001_color_wall.sql) 和 [清理迁移](../supabase/migrations/202612150002_media_retention.sql) 共建 10 张私有表，10 张都启用了 RLS。业务表未给 authenticated 直接查询权限。匿名角色不可执行 color_wall，登录角色可执行。walks 为私有桶，已核对三条存储策略。权限配置参照 [Supabase Storage](https://supabase.com/docs/guides/storage/security/access-control)。
- [社交迁移](../supabase/migrations/20261217071019_social_hub.sql) 增加 room_saves、关系查询索引和 sisi_social 接口。社交版本部署时共 11 张启用 RLS 的表，新表不允许 authenticated 直读。入口使用调用者权限，受限实现放在非公开架构内，先核对会话和成员。anon 无权执行入口和内部函数，authenticated 可执行入口。线上函数正文摘要与工程一致。收藏随账号级联删除。好友、关注、粉丝和搜索每页 20 人，关注动态和点赞历史每页 10 条，均过滤拉黑和已举报的不可见内容。未创建账号或执行用户业务请求。
- [金币迁移](../supabase/migrations/20261217072831_city_coins.sql) 新建商品、账本流水和余额三表，均启用 RLS。控制台回读共 9 档，余额表已加入 realtime，登录角色不能直接插入，未登录角色不可调用 sisi_coins。钱包内部函数定义摘要与本地一致。客户端只能读取本人余额并请求已定义操作，发币及退款仅允许服务角色。行锁和唯一流水键防止重复扣费和重复入账。
- [verify-coins](../supabase/functions/verify-coins/index.ts) 已在 Sisi 部署。通过 Auth getUser 验证会话，使用 [Apple Root CA G3](https://www.apple.com/certificateauthority/) 指纹、签发链、签名时间、证书用途与 ES256 验证 [JWS](https://developer.apple.com/documentation/appstoreserverapi/jwstransaction)，核对包、账号、类型、数量、环境、商品和交易编号。未配置在线证书撤销查询。验单函数固定为 app.sisi.colorwalk，若正式 Bundle ID 变化，需同改工程、商店档案与函数并重新部署。未发起交易、充值、扣费或业务调用。
- [账号删除](../supabase/functions/remove-account/index.ts) 与 [媒体清理](../supabase/functions/sweep-media/index.ts) 已部署。当前项目使用 ES256 签名。两函数不依赖旧版共享密钥网关检查，前者要求 Bearer 会话并通过 Auth 的 getUser 验证身份，后者只接受数据库签发的两分钟单次任务凭证。清理 RPC 只授权 service_role，已回读确认 anon 和 authenticated 均无执行权限。请求方不能传入删除目标路径或其他账号 ID。
- 定时任务 sisi-media-retention 已启用，每小时第 9、39 分钟处理失效对象。旧头像与已删除作品附件进入队列，未关联的上传须满 48 小时才入队。后台复查引用后批量删除，失败后租约过期重试。未人为触发清理或删号。发生异常时可先暂停该命名任务并保留队列排查。
- 按用户确认启用 [Supabase 匿名登录](https://supabase.com/docs/guides/auth/auth-anonymous)。控制台保存后从同一项目的公开 Auth 设置回读，anonymous_users、email、mailer_autoconfirm 为 true，disable_signup、apple 为 false。默认 Auth Site URL 为官网。保留旧版邮箱服务，新版移除邮箱密码、注册和 Apple 授权入口与 Apple 登录 entitlement。此前会话仍按原项目、原钥匙串服务名读取。未更改 Bundle ID 和签名团队。
- [登录链路](../Sisi/Community/Cloud.swift) 只在本人同意并点登录后请求匿名会话，检查用户 ID、匿名标识和两个令牌，钥匙串写入成功后切换账号色册。重复点击和并发创建受限。网络失败不自动改用其他账号。有效会话在本机复用。旧游客色册继续隔离，未删除或合并到新账号，当前版本不提供游客入口。匿名账号退出后无法重新进入，换机、重新安装或凭据丢失也可能失去访问权。确认退出前告知风险，需移除数据时可在 Me → Delete account 删除。新版不能用邮箱重新登录旧账号。
- 匿名用户有各自的身份，沿用登录成员的访问权限。按用户 ID、作品可见性、互关和拉黑校验访问。未放开私有桶、匿名 API 角色、审核权限或社区写入限制。未新建验证账号，未实测登录、续期、退出或删号。公开运营前应关注匿名注册量与滥用风险，本次未增设验证码。
- 聊天草稿受设备文件保护。会话页根据游标查询当前 60 条可见消息。消息按时间正序显示，读取回执限当前可见的消息。墙及个人主页每页 10 条，可继续加载。已加发帖、评论与消息频率限制。未实测跨账号互关、私信、读回、弱网恢复、点赞评论、拉黑或内容处置。
- [媒体记录](media-deployment.json) 中 154 份节目素材与 v3 目录在切换私有桶前曾从公开地址无凭据完整读取，核对 MIME 类型、字节数、SHA-256 和索引关系。45 个 MP4 与 7 个 M4A 另对首尾各 1,024 字节发起分段请求，104 次均为 HTTP 206，范围与内容相符。节目桶仅允许指定类型，单对象上限 50 MB，未添加面向客户端的写入策略。
- 私有 walks 桶已限制为经验证上传与短时签名读取。会员投稿照片最长边 2048 像素，JPEG 质量参数 0.92。视频使用 720p 导出预设和分享元数据过滤，上传限制小于 25 MB。私有图片不设公共磁盘缓存，视频按需申请短期签名地址。

### 2026-12-18 运行与恢复

[账户、账本与消息迁移](../supabase/migrations/20261218033215_delivery_guardrails.sql) 和 [媒体迁移](../supabase/migrations/20261218033442_media_access.sql) 已部署。四个函数均通过各自的 Auth 或单次任务凭证进行身份校验。`sisi-programs` 已在控制台设为私有。老版本直接加载公开目录或直接向 walks 写入的路径不再适用，必须配套新版客户端。Supabase 的 CDN 可能暂时保留旧公开节目。

| 范围 | 配置与处理 |
| --- | --- |
| 一键登录 | 匿名注册限每 IP 每小时 15 次。现有会话继续刷新。未增加验证码或改变组织支出上限。 |
| 金币 | verify-coins 仅接受已登录用户交单，核实 Apple 交易签名后按环境和交易 ID 去重。无服务器通知入口。以设备交回的签名撤销交易处理退款，无法独立获得离线退款进度。 |
| 删除 | 收到用户确认后先检查会话，钥匙串保留请求号。事务内移除资料、社交关系、聊天与钱包。sisi-retry-erasure 每分钟检查到期任务，按一次性凭证处理两个桶和 Auth 账号。已完成回执 30 天后删除。没有依靠重装找回匿名账号的路径。 |
| 上传 | [walk-media](../supabase/functions/walk-media/index.ts) 在服务端校验路径、体积及 JPEG 帧头或 MP4 容器、时基与视频轨迹。文件仍须走人工内容审核。每个账号每日上传最多 100 次及 150 MB，单张 JPEG 8 MB、视频 25 MB。 |
| 读取 | 会员媒体授权有效 90 秒，节目 300 秒。UTC 每日每账号分别最多签发 300 MB、500 MB，各 2,500 次。签名地址有效期内可重复读取，签发量与账单流量不同。 |
| 恢复 | sisi-media-recovery 每 10 分钟选取至多 20 个仍被引用、尚无副本的对象，服务端跨桶复制至 walks-recovery。清理原件会同时移除副本。仅覆盖同一项目内单个文件故障，不能用于跨项目灾备或撤销主动删除。 |
| 监控 | 私有表 sisi.health 每 15 分钟按类别计数，保留 14 天，达到 5、25、100 次写入 Postgres 警告。sisi-budget-watch 每小时检查日签发量达到 1 GB、过去一小时匿名新增达 100、删除延迟超过 30 分钟和原件缺失。没有外发邮件。 |

**恢复操作**

1. 在 Supabase 管理端核查原对象的引用、可见性、删除队列和账号状态。缺少有效引用、已请求删除或正在处置的内容不得回填。
2. 单个原件意外丢失且恢复桶存在同路径副本时，先在隔离的私有位置核对大小、文件格式和内容归属。按原路径从恢复桶复制，禁止覆盖已有对象。节目使用 [媒体记录](media-deployment.json) 和对应的源版本核对 SHA-256，再更新线上版本。
3. 数据库故障应先核实可用的 [Supabase 数据库备份](https://supabase.com/docs/guides/platform/backups) 和恢复时间点。恢复数据库不会还原 Storage 对象。对恢复后的账号删除、会话、交易去重、投稿引用及权限逐项核查，再决定切换。未执行恢复演练。

**内容审核**

在受信任的后台以管理员身份查看 sisi.posts 待审记录、sisi.members 的 pending_avatar、sisi.reports 中 resolved 为空的举报。核对私有媒体和正文后，使用 sisi.review_card 的作品 ID 与 revision 或 sisi.review_portrait 的成员 ID 与待审对象路径作出决定。内容已变化时旧版本审核会拒绝。sisi.resolve_report 按类别与目标处理举报，需明确是否移除违规内容。普通成员不能审批。仍需安排实际值守人员和举报响应，未模拟人工审批。

[社区审核迁移](../supabase/migrations/20261218060120_community_review.sql) 本轮只写入仓库，尚未部署。迁移沿用已有词表，在比较前统一全角字符、忽略空白与常见不可见字符，不改写原文。覆盖改名、投稿、评论、私信与可编辑正文。消息已读和作品审批不重复触发文字过滤。

迁移生效后，受信任的管理员可在私有架构查待办。先看儿童安全和骚扰威胁，再核对其余举报、待审作品和头像。作品时间是原投稿时间，头像没有提交时间。视图不展示举报者、正文或媒体链接。处理前应对照当前内容和举报原因，不能仅凭举报数量删除内容。

```sql
select source, kind, target, revision, created, report_count, urgent
from sisi.review_queue
order by urgent desc, created asc nulls last, kind, target;
```

### Cloudflare Pages

此前已发布 [官网](https://sisi-colorwalk.pages.dev/)、[用户协议](https://sisi-colorwalk.pages.dev/terms/) 和 [隐私政策](https://sisi-colorwalk.pages.dev/privacy/)。上一次核对的隐私页为 [6938f93f](https://6938f93f.sisi-colorwalk.pages.dev/privacy/)。当时三页和八项资源均返回 200，已核对 CSP、权限策略、来源策略和公开邮箱 Sisihelpumore2026@gmail.com，未发信验证收件。

仓库内的 [条款](../site/terms/index.html) 和 [隐私政策](../site/privacy/index.html) 补充举报与拉黑的区别、城市可见性、短片声音和服务商保护要求。[Pages 响应头](../site/_headers) 设置 `Cache-Control: no-store`。这些网站改动尚未发布。

登录、Me 和 City Coins 的七个入口共用 [SitePage](../Sisi/Community/AccountPage.swift)。官网、条款、隐私页和条款内的金币段落只通过 HTTPS 在线加载。每次打开、站内跳转或重试都创建新的临时 WKWebView 数据存储，忽略本地缓存并丢弃上一页。网页不可用时提供当前网址的重试入口和邮箱。Apple 退款站和联系邮箱仅在用户点按后交给系统打开。`site/` 是独立部署的站点源码，不进入 App 资源包，客户端不保存网页备份或离线副本。

### 本轮项目核对

- 隐私清单补充可选城市与视频声音。现有 iOS 代码使用系统网络、钥匙串和系统哈希能力，按当前依赖在 Info.plist 声明不使用非豁免加密。新增加密组件后应重新评估[加密出口声明](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations)。
- 充值保留点击单档才查询商品。确认时再次处理待结交易，核对账号、余额、交易环境与前台页面。余额不足进入充值后，如已有足额金币，回到 Color lab 由用户决定是否消费。普通退出需要已知余额和明确的购买状态。只有会话刷新被明确拒绝时，才允许在单独警告后退出失效的账号。退出不会删除服务器数据。
- [节目目录](../assets/programs/programs-v3.json) 的 154 个对象名都能对应到[媒体记录](media-deployment.json)中的节目、照片或截帧。关联的 116 个来源都有作者、来源页和许可类别记录。目录匹配无法证明肖像、音轨和各发行地区的权利，仍需核实。
- 依照 [App 审核指南](https://developer.apple.com/app-store/review/guidelines/) 2.5.19、5.6 静态复核本轮改动。未新增审核专用路径或远程功能切换。首登不触发支付，充值须确认交易，聊天免费，未增加评分诱导。通话与加入房间的等待流程保持原样。未编译或运行验证。

## Size

三批共 116 份源素材，合计 911,384,248 字节。处理后 45 个视频 357,248,187 字节，7 条音轨 52,546,286 字节，102 张照片及截帧 15,880,737 字节。总计 425,675,210 字节，约 405.96 MiB，比源文件小 53.29%。其中第三批的 104 份媒体合计 179,362,710 字节。另有 v1 目录 1,745 字节、v2 目录 2,837 字节、v3 目录 8,289 字节。节目媒体和目录都在 App 打包范围外。已做媒体解码、抽帧、时长、帧数和音轨核对，未完整听审或在 App 内播放。

`Sisi/Resources` 包含 83 个源文件，合计 9,206,836 字节，约 8.78 MiB。新增原创 CityCoin 透明 PNG 2,506,807 字节。登录页新增 1122 × 1402 的 JPEG 插画，733,335 字节，原始 PNG 保留在开发资源目录。移出四套旧封面、两条旧音轨与空播放配置后，减少 1,872,383 字节。较大项为 1024 像素图标 1,260,938 字节、封面鸽子 692,150 字节。已查看原图与裁切，图标保留不透明底。仅引用适配尺寸的运行资源。概念稿、生成原件、站点、后端和内部记录均排除在 App 资源之外。新项目无旧包可比。私人照片占用取决于用户保存量，预览内存缓存的成本上限设为 32 MiB。没有 .app 或 IPA，无法确认最终体积是否达到 50 MB 目标。

## Handoff

2026-12-18 对照 [Apple App 审核指南](https://developer.apple.com/app-store/review/guidelines/) 的 2.5.19、3.1.1 和 5.6 静态复核。未发现新增的隐藏入口、审核专用分支、评分诱导或聊天扣费。九档商品只有用户选中时才向 Apple 查价。语音和视频通话仍然不能接通，未改变界面或建立音视频传输。提审前需核对实际能力披露、商店隐私标签、正式签名与沙盒支付。未进行编译、测试或提审。

本轮回读显示三个桶均为私有。未登录角色不能直接调用业务函数，普通登录角色不能执行清理、恢复、媒体签发及内部统计 RPC。四项计划任务已启用，清理、恢复和删号重试已有调度成功记录。首次回读时每小时的监控还未运行。计划任务状态不代表存在待处理数据，也不能证明文件复制或账号删除成功。详见[验收清单](PRODUCT_ACCEPTANCE.md)。

2026-12-17 复核节目更新涉及的 2.5.19 和 5.6。节目只通过统一的房间入口展示，目录只解析媒体文件版本。播放和邀请均免费，未引入付费解锁、评分引导或针对审核的差异展示。录制内容以 Replay 或 Silent short 展示。页面沿用可滚动安全区容器、动态字体和窄屏纵排，切换页签和翻页不重建播放器。未在设备上验证。

2026-12-15 对照 [Apple App 审核指南](https://developer.apple.com/app-store/review/guidelines/) 的 1.2、2.1、2.3、2.5.14、2.5.19、4.2、4.3、4.8、5.1.1、5.6。城市实拍取色和连续色册是独立主功能。拍照时请求相机，录制投稿视频时才请求麦克风，系统选择器仅读取选中项，无位置请求。通话只含等待和退出流程，无录音、录像或广告跟踪。公开发布前应接通实时能力或收起无法完成连接的操作，并结合实际发布版本复核隐私清单、商店数据披露、权限提示、社区治理、账号删除、真实截图与审核说明。

2026-12-17 针对 1.2、2.5.19、5.1.1 和 5.6 复核登录、好友查询、房间收藏、私信、举报与邀请。所有用户和审核员共用基于本机已有会话的启动路径，未增加远端入口开关。首次使用需主动同意协议并登录，阅读协议无需登录。[账号删除](https://developer.apple.com/support/offering-account-deletion-in-your-app/) 入口对本机匿名账号开放。目录仅按已知文件名选取内容版本，不能下发新页面、开关、脚本或链接。原作与许可链接固定在客户端，点按后才打开。节目播放、时钟对齐和会员通话等待各有独立入口。社交路径免费且无评分引导。原先的通话等待仍存在无法接通的上架风险。

2026-12-17 按 [2.5.19](https://developer.apple.com/app-store/review/guidelines/#2.5.19)、[3.1.1](https://developer.apple.com/app-store/review/guidelines/#in-app-purchase)、[5.6](https://developer.apple.com/app-store/review/guidelines/#5.6) 复核金币变更。登录后所有人从相同入口使用相同商品与权益。沙盒隔离只用于交易记账，无审核专用路由、远程解锁其他业务、强制购买或引导评分。首登礼不触发购买，付费前包含用途、价格、账号限制和确认。隐私清单已增加关联账号的购买历史，App Store 隐私披露需同步。匿名账号缺乏跨机恢复能力，正式收费前需评估丢失访问权及退款处理。Duo 沿用安全区、遮挡避让、限宽滚动容器、动态字体纵排和场景恢复，未做设备验证。

临时标识 `app.sisi.colorwalk` 尚未确认，签名团队待配置。公开支持邮箱已按用户指示发布。审核人员与演示账号、商店经营主体信息及 9 档商店商品的实际配置待核实。

交付检查 `audit_app_repo.py` 在清单阶段退出。脚本限定为邮箱密码与 Apple 登录，当前按用户指定只提供本机匿名登录。此轮清单已经填入 9 个商品 ID 和价格。该脚本的后续检查未执行。另行核对工程的 30 个 Swift 文件、资源目录、隐私清单和新增文件清单。本次未主动执行提交、推送或回退。`git diff --check` 不覆盖未跟踪文件，需另查新增文本。未编译、测试、运行分析器、启动模拟器或真机、验证签名、沙盒交易、音视频播放、折叠状态切换或双账号业务路径。当前版本尚未具备送审条件。
