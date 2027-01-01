# 每日二游 · Daily Gacha

离线优先的每日游戏（二游）奖励提醒工具，面向 Windows 与 Android。
按「游戏 → 区服 → 账号」管理你在玩的内容，每日刷新时提醒你上线，玩没玩、领没领完，打开一眼能查、能确认、能补记。所有数据保存在本机，不依赖云端账号；支持两台设备之间局域网直连同步。

<p align="center">
  <img src="docs/assets/app_icon_1024.png" width="120" alt="每日二游图标">
</p>

## 功能

- **游戏 / 区服 / 账号管理**：按「游戏 → 区服 → 账号」层级维护清单，支持自定义游戏名称与图标（含裁剪与缓存）。
- **每日完成确认**：「今天玩过 / 奖励领完」只能由你亲自确认；程序不会依据启动记录自动标记完成。
- **日历与补记**：日历视图查看完成情况，支持漏记补记与删除记录，冲突按操作时钟收敛。
- **启动记录与自动发现**：记录应用启动情况辅助判断「今天玩过」；自动发现已安装的游戏（Windows 已安装清单 / Android 使用情况访问），识别不出时可手动添加兜底。
- **每日提醒**：Windows 定时通知与托盘常驻、开机后自动重排；Android 本地通知与开机自启重新排程。
- **局域网设备同步**：6 位配对码配对两台设备，增量同步业务数据、Lamport 时钟收敛冲突；纯局域网直连，无云端中转。
- **离线优先**：业务数据存本地 SQLite 数据库（Windows 为 `%APPDATA%\DailyGacha`），完全离线可用。

## 安全与使用边界

- 同步为**明文 HTTP** 局域网直连（默认端口 47821，UDP 47820 广播用于发现附近设备），只建议在家庭 Wi‑Fi / 热点等可信网络使用；不要连公共 Wi‑Fi，跨网络不可达。
- 配对码一次性、5 分钟有效、连错 5 次作废；后续每次请求携带每设备随机 token 校验。
- 参与同步的仅限 8 张业务数据表及被引用的游戏图标；设置、配对信息、设备 ID 不参与同步。

## 从源码构建

- Flutter SDK：Dart SDK `^3.14.4`（见 `app/pubspec.yaml`）；Windows 目标为 Windows 10 build 17763 及以上 x64；Android 构建需 JDK 17 与 Android SDK。
- 未引入任何第三方 Flutter 插件，设备同步等能力均由 `dart:io` 实现。

```powershell
cd app
flutter pub get

# Windows
flutter build windows --release

# Android（分 ABI 小包）
flutter build apk --split-per-abi
```

回到仓库根目录生成 Windows 安装包（需另装 Inno Setup 6.x）：

```powershell
iscc.exe installer\windows\daily_gacha.iss
```

Android release 签名：构建读取 `app/android/key.properties` 及其指向的 keystore，两者均被 git 忽略、不随仓库分发；全新检出没有该文件时回退调试签名，`flutter run --release` 不受影响。

## 项目结构

```
app/                Flutter 工程（Windows / Android）
docs/               各里程碑交付记录与设计决策记录（m1–m5、decisions-daily-gacha）
installer/windows/  Inno Setup Windows 安装程序脚本
tools/              品牌图标生成等辅助脚本
```

## 文档

- `docs/decisions-daily-gacha.md`：逐里程碑的设计与关键决策记录。
- `docs/m5-delivery.md`：最新版本（v2.0.0）的打包、签名与产物校验清单。

## 许可

Copyright (C) 2026 Daily Gacha. All rights reserved.（暂未声明开源许可证。）