# NOTICE — 本目录来源与修改

- **上游**：[lostfnm/hotd0g](https://github.com/lostfnm/hotd0g)，作者 Simon Münch (lostfnm)。
- **本目录取自**：作者自己的 [LinkPass888/AirBeep](https://github.com/LinkPass888/AirBeep) 项目里的 `airbeep/Exploit/Hotd0gShim.{h,m}`。那份是 hotd0g 的改写版，专门做成"按路径读写单个文件"的接口，比上游 PoC 更适合本项目的用途。
- **许可证**：`GPL-3.0-or-later`，全文见 [`../../THIRD_PARTY_LICENSES/worse_query-GPL-3.0.txt`](../../THIRD_PARTY_LICENSES/worse_query-GPL-3.0.txt)（与 worse_query 同为 GPL-3.0，共用同一份全文）。
- **取用方式与修改**：vendored `Hotd0gShim.h`、`Hotd0gShim.m` 两个文件，并做了两处修改：从上游 PoC 移植 `hd_photos_grant`（PhotosFileProvider 相对路径穿越），使 `hd_grant_path` 对 `Containers`/`Media` 下路径走该路线；carrier 构建失败不再被 `dispatch_once` 永久缓存，显式重试可以重新构建。版权声明与 GPL 头完整保留（Copyright (C) 2026 Simon Münch (lostfnm)）。

## 在本项目中的作用

用于两件事：读取 `/private/var/mobile/Library/Preferences/com.apple.carplay.plist`（CarPlay 车机配对记录），以及授权 CarPlayWallpaper 应用容器以读写壁纸缓存。

这个路径不在任何应用容器内。容器作用域的 `worse_query` 扩展在那里会被拒绝（`EPERM`），`cfprefsd` 也不提供该系统域的值。这份 shim 的 `hd_grant_path` 对 `/private/var/mobile/Library` 下的路径走 `hd_fid_grant`，按 **inode 授权父目录**，而不是给文件本身建 bookmark —— 后者在这条路径上会被内核拒绝。

缓存容器授权优先走 hotd0g 的 PhotosFileProvider 穿越路线：`worse_query` 已在 iOS 27.3 beta 2 被修补，在 27.3 RC 上无法授权该容器（这正是 3.0.0 拿不到缓存的原因——它只改了文档与版本门，缓存后端仍是 `worse_query`）。普通 bookmark 无法为其他应用的容器创建（EPERM），所以 `Containers` 下路径必须走穿越路线，并校验 daemon 解析出的路径与请求完全一致。`worse_query` 只作为 hotd0g carrier 不可用时的回退。

## 边界

- 只读这一个固定偏好文件；容器授权只接受白名单校验过的 Application UUID 路径，不接受任何用户输入的路径。
- 不写任何偏好文件。
- 读取结果只用于解析 `pairings` 中的车机名与 `wallpaperIdentifier`。
