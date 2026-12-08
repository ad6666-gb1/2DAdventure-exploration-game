# 开发与发布 · Development and releases

## 运行与调试 · Run and test

在 Windows 上验证使用 [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/)。克隆本仓库后，用 Godot 导入 `project.godot` 并按 F5。运行图集已随仓库提供。保存进度位于 Godot 的 `user://`，测试脚本会使用仓库内独立的 `.tools/` 配置目录。

The verified environment is Windows with [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/). Import `project.godot` and press F5. Runtime atlases are included. The game saves to `user://`, while the test scripts use an isolated profile under `.tools/`.

从工程根目录运行以下命令，替换 Godot 路径。局域网测试会启动一个房主和七个客机，使用本机 UDP。 / Run these commands from the project root and replace the executable path. The LAN test uses one host and seven clients over local UDP.

```powershell
$godot = 'C:/path/to/Godot_v4.7.2-stable_win64_console.exe'
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test_game.ps1 -Godot $godot
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test_lan.ps1 -Godot $godot -VoyageRoute
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test_lan.ps1 -Godot $godot -WideVoyageRoute
```

## Windows 构建 · Windows build

在 Godot 中安装对应版本的导出模板。在工程根目录运行以下命令。Python 3.9 或更新版本用于压缩发行包。

Install the matching Godot export templates. Run these commands from the project root. Packaging uses Python 3.9 or later.

```powershell
& $godot --headless --path . --editor --import --quit
& $godot --headless --path . --export-release 'Windows x86_64' 'release/AdventureAndCommerce.exe'
& $godot --headless --path . --script scripts/write_engine_licenses.gd
python scripts/package_release.py --windows-only
```

生成 `release/AdventureAndCommerce-Windows.zip`，其中包含游戏、玩家说明及许可文件。全套美术验收包使用本地原稿与历史录像帧。 / The command creates `release/AdventureAndCommerce-Windows.zip` with the game, instructions, and licenses. Full art review packages use local drafts and historical capture frames.

## 后续版本 · Future versions

1. 更新 `project.godot` 的版本和 [CHANGELOG.md](../CHANGELOG.md)。如果联机协议变化，同步更新 `src/autoload/network_manager.gd` 的版本和 Windows 导出版本信息。
2. 验证一次从源码启动、存档、联机和 Windows 导出。记下测试使用的版本、平台和可复现步骤。
3. 提交变更后，为该提交创建 `vMAJOR.MINOR.PATCH` 标签。在 GitHub Releases 发布双语更新说明和新的 Windows 包。后续发布使用各自的新标签。

1. Update the project version and [changelog](../CHANGELOG.md). Synchronize the network version and Windows metadata when applicable.
2. Test startup from source, saves, LAN, and the Windows export. Record the version, platform, and steps needed to reproduce a problem.
3. Tag the verified commit as `vMAJOR.MINOR.PATCH`. Create a GitHub Release with bilingual notes and the new Windows archive. Give each future release a new tag.

## 目录 · Project layout

| 路径 / Path | 用途 / Contents |
| --- | --- |
| `src/core/` | 世界状态、地图生成与航海主线 / World state, map generation, and campaign |
| `src/systems/` | 贸易、战斗、生态、种植与建造 / Trade, combat, ecology, farming, and building |
| `src/ui/` | 操作界面、世界渲染与动作 / Interface, world rendering, and animation |
| `config/` | 内容、资源与平衡配置 / Content, resource, and balance data |
| `assets/` | 运行图集与着色器 / Runtime atlases and shaders |
| `tests/` | 自动验证与性能巡检脚本 / Regression and playtest scripts |
