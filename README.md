# 酷狗 iOS 客户端（自用）

安卓端 `kugou-android` 的 iOS 版本，界面按酷狗 iOS 客户端 + 飞牛网页端移动版的样子做，接口走自建
`https://kgg.cunc.top`（KuGouMusicApi）。

- 纯 SwiftUI，无第三方依赖，最低 iOS 15
- 登录：token + userid → `/login/token` 换 cookie，保存在本机 UserDefaults
- 播放：AVPlayer（后台播放 + 锁屏控制），地址走 `/song/url?hash=&quality=flac|320|128` 逐个降级
- 已做页面：登录、推荐歌单、排行榜（榜单详情）、搜索（歌曲 / 歌单）、我的（含我的歌单）、
  歌单详情、歌单简介页、播放页与底部迷你条

## 打包（GitHub Actions，不需要 Mac）

`.github/workflows/ios.yml` 在 `macos-15` 上跑：

```
xcodebuild -project KugouIOS.xcodeproj -target KugouIOS -sdk iphoneos -configuration Release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

产物是**未签名**的 `KugouIOS-unsigned.ipa`（`Payload/KugouIOS.app` 打包），在 Actions 页面 Run 的
Artifacts 里下载。

手动触发：Actions → ios-build → Run workflow；或本地 `git push` 到 main 自动跑。

## 签名装机（Windows 也行）

1. 下载 `KugouIOS-unsigned.ipa`
2. 用 [Sideloadly](https://sideloadly.io/) 或 AltStore 连上 iPhone，填 Apple ID 签名安装
3. 免费 Apple ID 签名 7 天到期，重签一次即可；有开发者证书（p12 + mobileprovision）可导入 Sideloadly，1 年有效

首次装完要在 iPhone「设置 → 通用 → VPN与设备管理」里信任证书，再回桌面打开。

## 改 Bundle ID / 版本

- Bundle ID：`tools/gen_pbxproj.py` 顶部的 `BUNDLE_ID`
- 版本号：同文件里的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`
- 改完跑一次 `python3 tools/gen_pbxproj.py` 重新生成 `KugouIOS.xcodeproj/project.pbxproj`
  （新增 Swift 文件也要跑，脚本会自动把 `KugouIOS/*.swift` 全部加进 Sources）

## 目录

```
KugouIOS/
  KugouApp.swift      入口 + 四个 tab + 迷你播放条
  Theme.swift         配色令牌（对齐安卓/网页端）+ 封面组件
  Api.swift           接口 + JSON 映射（照搬安卓端字段）
  Store.swift         本地状态（接口地址 / 登录态 / 收藏 / 音质）
  Player.swift        AVPlayer + 锁屏控制 + 播放页 + MiniBar
  LoginView.swift     登录
  HomeView.swift      推荐歌单
  RankView.swift      排行榜 + 榜单详情
  SearchView.swift    搜索（歌曲 / 歌单 + 热搜）
  MineView.swift      我的 + 设置 + 关于
  PlaylistView.swift  歌单详情 + 歌单简介页
  Components.swift    卡片 / 歌曲行 / 空态
tools/gen_pbxproj.py  生成 xcodeproj
.github/workflows/ios.yml
```
