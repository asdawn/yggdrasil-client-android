# 遗迹传说 · Android

横屏联机客户端，使用 Godot 4.4.1。当前为源码阶段，未编译、未签名、未在安卓设备上验证。

## 本地源码

将以下三个仓库放在同一个父目录，已有的仓库可跳过克隆。

```sh
git clone https://github.com/asdawn/yggdrasil-next.git yggdrasil
git clone https://github.com/asdawn/yggdrasil-client-3d.git
git clone https://github.com/asdawn/yggdrasil-client-android.git
cd yggdrasil-client-android
python -B tools/prepare.py --check
```

检查只在临时目录组合源码、验证引用与 GLB 文件头，并以六组屏幕尺寸和边距检查战斗按钮的间距与遮挡。需要查看完整工程时运行 `python -B tools/prepare.py`，读取 `local-project/project.godot`。脚本不会启动 Godot、调用 SDK 或生成 APK。若目录已存在，脚本会拒绝覆盖。

- [移动入口](mobile/start.gd)接入共享的登录、角色选择、背包拖放、地图和服务端判定。仅记住成功连接的游戏服地址。
- [战斗操作](mobile/actions.gd)使用横屏 1280 × 720 逻辑坐标。按钮与触控区域同步避开屏幕边缘、法力球和下方状态栏。窗口大小变化或从后台恢复时重新计算位置。切到后台或触点取消时先取消背包拖动，再释放指针。
- [工程适配](tools/prepare.py)从同级 3D 仓读取可运行源码、地图和美术，改用工程内资源路径。修改公共模型或协议后可重新生成，不需要手工复制整套资源。生成副本不入库。
- [安卓预设](export_presets.cfg)为 ARM64 和 x86_64 预留，启用联网。包名暂定 `io.github.asdawn.yggdrasil`。

## 操作

| 手势 | 动作 |
| --- | --- |
| 点地面、怪物、掉落、NPC | 走位、普通攻击、拾取、对话 |
| 普攻 | 按当前目标和共享战斗规则出手 |
| 技能后点怪或地面 | 按当前技能执行目标攻击或范围施法。再次点技能或等待 6 秒取消 |
| 交互 | 使用附近可交互对象 |
| 轻触红药或蓝药 | 松手时按当前缺口选药。手指滑出快捷格、切换角色或离开地图会取消 |
| 长按红药或蓝药 420 毫秒 | 展开小、中、大三档，查看数量和预计回复量。点可用的一行使用一瓶，点面板外或按返回键收起 |
| 拖动物品 | 沿用共享背包和装备界面的拖放规则 |
| 安卓返回 | 优先取消触控、拖放、键盘、技能瞄准或选药，再开关系统菜单 |

联机时在登录页填写手机可访问的游戏服地址与端口，例如 `游戏服域名:54321`。只连接游戏服务端，数据库连接参数保留在服务端。下一阶段需要实机检查异形屏、虚拟键盘、触控和 GPU 内存。
