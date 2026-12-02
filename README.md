# 桌面伯恩山

小狗默认正面坐在原地。鼠标靠近时，小狗看向光标，并以尾根为转轴让整根尾巴沿弧线上下摆动。离开小狗 15 秒后，它会随机散步或坐着打哈欠。约一分钟没有互动时，小狗会露出伤心的表情，再互动就会恢复。光标靠近会立刻结束散步。

<img src="Assets/idle-0.png" width="184" alt="正面坐着的伯恩山小狗">

- 左键单击向左走，右键单击向右走。左键双击会眯眼笑着摇屁股，右键双击会眯眼吐舌，沿同一水平线来回奔跑约 5 秒。
- 在小狗头顶快速来回移动光标，它会眯眼、吐舌头并开心摇尾巴。趴在窗口上时会保持趴姿。
- 用鼠标左键按住身体拖动时，小狗会切换成四爪自然垂下的姿势。拖到普通窗口上沿附近松手，小狗会趴着慢慢摇尾巴。移动窗口时它会跟着窗口走，关闭或最小化窗口时它会解除吸附。
- 点菜单栏爪印里的「圣诞帽」可开关圣诞帽，选择会记住。
- 点菜单栏爪印里的「喂狗粮」，鼠标旁会出现食盆。用左键把食盆拖到小狗身上再松开，小狗就会吃。菜单也可以暂停散步、隐藏小狗、让它回到右下角或退出。

## 上传到 GitHub 并生成 Mac 应用

1. 解压源码包，将里面的文件和文件夹上传到 GitHub 仓库根目录。沿用旧仓库时，可直接提交同名文件的更新，原有工作流可以继续使用。
2. 工作流文件必须保留在 `.github/workflows/build-macos.yml`。Mac 的 Finder 可以用 **Command + Shift + .** 显示隐藏文件。使用 GitHub 网页上传时，也可以用 **Add file → Create new file** 创建这个路径，再粘贴解压包里工作流文件的内容。
3. 进入仓库的 **Actions → Build macOS app**，等待构建完成。也可以在该页面为默认分支手动运行工作流。
4. 打开成功的构建，在 **Artifacts** 下载 **BerneseDesktopPet-mac**。解压后会看到应用 ZIP，再解压一次得到 `BerneseDesktopPet.app`。如需供别人下载，可把内层的 `BerneseDesktopPet-mac.zip` 附到 GitHub Release。

## 在 Mac 上构建

需要 macOS 12 或更新版本。安装 Xcode 命令行工具后，在项目目录运行：

```sh
bash build.sh
open dist/BerneseDesktopPet.app
```

脚本会生成兼容 Apple 芯片和 Intel 的通用应用，执行本地临时签名和校验，并创建用于分发的 ZIP。下载的构建没有 Apple Developer ID 签名与公证，macOS 可能拦截首次打开。

交互参考 [WinterIsComing](https://github.com/yike-shi/WINTER_IS_COMING) 的桌面叠层和菜单栏入口。小狗使用原先设计的伯恩山插画，程序为独立的 Swift / AppKit 实现。
