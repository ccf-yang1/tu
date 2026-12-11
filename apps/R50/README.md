# R50 助手（佳能 R50 拍摄手册）

佳能 EOS R50 掌上拍摄手册：离线、无账号，拍摄前后随手翻。

## 功能

- **Tab1 拍摄台**：按时段给场景建议；27 个旅行拍人场景（海边烈日/夕阳/蓝调、爬山日落、云雾、雨天、古镇、夜市、花海、星空…）按 5 组组织，可搜索，场景详情含「曝光起点 → 镜头对焦 → 姿势站位 → 出片要点 → 翻车补救」；拍前 8 项清单（可勾选、本机记忆）。
- **Tab2 基础知识**：16 篇 2 分钟短课，按构图/用光/曝光/对焦抓拍四类组织。
- **Tab3 我的镜头**：RF-S 18-45 与小痰盂（EF 50 f/1.8 + 转接环）参数卡、出门选镜头决策表、安全快门速查（等效焦距 ×1.6）。
- 收藏场景（本机存储）；纯离线、无网络请求。

## 器材基准（佳能官网规格）

- R50：APS-C 2420 万，裁切 1.6x，无机身防抖，识别人/动物/车辆。
- RF-S 18-45 f/4.5-6.3 IS STM：等效 29-72，IS 4 档，MF 近摄 0.15m。
- EF 50 f/1.8 STM：等效 80，最近对焦 0.35m，无防抖。

## 结构

```
project.yml          XcodeGen 工程定义
R50/Core             Models + Store（数据加载/收藏/清单）
R50/UI               RootView / DeskView / SceneDetailView / BasicsView / LensView / ChecklistView / Theme
R50/Resources        scenes.json（数据）、Assets（图标、启动色）
docs/ui-design.html  17 屏界面设计稿
```

## 构建入口

GitHub Actions → **Build R50**，产物 artifact `R50-ipa`。
