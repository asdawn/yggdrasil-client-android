# 遗迹传说 · Android Beta 5

本轮源码已同步按种族和职业设计的中世纪常服、76 套可独立混穿的分职业战装、怪物模型和装备状态。下方已发布的 APK 属于 Beta 4。遥控器操作请使用[电视版](https://github.com/asdawn/yggdrasil-client-atv)。

[下载 APK](https://github.com/asdawn/yggdrasil-releases/releases/download/v0.1.0-beta.4-touch/Reliquia-Android-Beta.apk) · [游戏协议和服务端](https://github.com/asdawn/yggdrasil-next) · [3D 代码和美术](https://github.com/asdawn/yggdrasil-client-3d)

横屏联机版支持 ARM64 和 x86_64。进入时可以修改服务器地址，成功进游戏后只保存地址。请使用独立的测试口令。世界地图会在角色进入场景时显示，直至 3D 画面准备完成。

## 触摸操作

| 操作 | 手势 |
| --- | --- |
| 移动、对话、拾取 | 点地面、NPC、物品或掉落标签 |
| 普攻 | 点怪持续攻击，也可点右侧普攻键 |
| 技能与连击 | 点底部技能格选技能，长按设置连击。右侧技能键可拖动瞄准后松手，或先点再点目标。滑回按钮取消 |
| 四格快捷物品 | 轻点使用，长按换绑。滑出原格取消 |
| 任务、人物、背包 | 点底栏对应按钮。装备可从背包拖向身体部位，长按背包物品执行对应动作 |
| 地图与系统 | 点小地图边缘展开。系统按钮或安卓返回键可以开关菜单。返回会优先收起键盘、瞄准和弹层 |

画面使用 1280 × 720 逻辑坐标，在屏幕安全区内等比居中。刘海、系统手势区与软键盘会影响可用区域。超宽屏和平板保留边距，画面不拉伸，触摸和绘制共用同一坐标转换。地面贴图在构建时生成多级纹理，移动端单张地表贴图最长边为 1024 像素。

## 从锁定的源码构建

使用 Git 和 Python 3.11 或更高版本。递归克隆可取得准确版本的模型、音画、规则、地形与共享逻辑。

```sh
git clone --branch master --recurse-submodules --shallow-submodules https://github.com/asdawn/yggdrasil-client-android.git
cd yggdrasil-client-android
python -B tools/prepare.py --check
python -B tools/prepare.py
```

按 [Godot 安卓导出指南](https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_android.html) 配置 Godot 4.4.1、匹配的导出模板、JDK 17 和 Android SDK 34。用编辑器打开 `local-project/project.godot` 并等待导入完成。要重新生成副本，先移走原有的 `local-project` 并保留需要的改动。

```sh
godot --headless --path local-project --script ../tools/smoke.gd
mkdir -p out
godot --headless --path local-project --export-release Android ../out/Reliquia-Android-Beta.apk
```

发布签名使用环境变量 `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`、`GODOT_ANDROID_KEYSTORE_RELEASE_USER` 和 `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`。不要提交密钥、口令、生成的工程或 APK。签名不同的包不能直接覆盖安装。

## 回归检查

`tools/prepare.py --check` 复核原始美术与音频的 SHA-256、模型头、共享数据与资源路径。确认共享资源变更后可用 `--check --refresh-assets` 更新清单。`tools/smoke.gd` 实际注入触摸，覆盖登录输入、注册切换、世界地图过渡、系统与任务面板、人物装备、快捷物品、技能选择、普攻和点地移动。测试采用本机回环连接，不需要正式账号。
