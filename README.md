# CardRebind

纯本地的手机号绑定平台整理工具。

它的目标很简单：帮助用户根据验证码短信整理“这个手机号绑过哪些平台”，同时尽量减少隐私顾虑。

正式的开源说明见 [OPEN_SOURCE.md](./OPEN_SOURCE.md)。

## 特性

- 纯本地保存，不依赖登录，不上传绑定记录、平台词库和识别结果
- Android 支持读取历史短信、监听新短信并自动识别
- iOS 和其他不支持短信读取的平台可手动粘贴短信识别
- 支持手动补录绑定关系
- 支持同一手机号多选平台批量添加
- 支持自定义平台批量创建
- 支持本地 JSON 导入导出
- 敏感字段在本地加密后保存

## 隐私说明

- 当前版本只保留本地正则识别引擎
- 不包含登录、云同步、后台管理或第三方 AI 短信分析
- 短信内容默认仅在本机处理和保存

## 平台说明

- Android: 可读取短信历史并监听新短信
- iOS: 不支持系统级短信读取，可使用手动粘贴识别和手动补录

## 快速开始

### 环境要求

- Flutter SDK `>=3.0.0 <4.0.0`

### 运行 App

```bash
cd app
flutter pub get
flutter run
```

## 项目结构

```text
card-rebind-tool/
├── app/
│   ├── lib/
│   │   ├── core/         # 路由、主题、通用组件
│   │   ├── features/     # 页面模块
│   │   ├── models/       # 数据模型
│   │   └── services/     # 本地存储、短信读取、识别服务
│   └── android/          # Android 原生短信监听与后台任务
├── README.md
└── .gitignore
```

## 技术栈

- Flutter
- Riverpod
- Hive
- SharedPreferences
- flutter_secure_storage
- Android WorkManager

## 已知限制

- 自动读取短信仅支持 Android
- 当前识别规则基于短信签名和关键词匹配，复杂场景可能需要手动确认
- 这是一个本地优先工具，不提供跨设备同步

## 开源整理说明

当前仓库已经移除了云端架构相关内容，仅保留本地工具版本。
