# 桌面伯恩山

一只住在 Mac 桌面上的伯恩山幼犬。它闲时正面坐着摇尾巴，散步时切换为对应方向的侧身走姿。光标靠近时，它会回应并可能凑近一小步。

<img src="Assets/idle-0.png" width="184" alt="正面坐着的伯恩山小狗">

- 按住小狗的身体即可拖动。拖到普通窗口的上沿附近松手，会换成趴姿，一只前爪和尾巴垂在窗口前。移动、关闭或最小化窗口时，小狗会跟随或解除吸附。
- 双击小狗，它会张嘴蹦跳一下。
- 从菜单栏爪印选择「喂狗粮」，小狗会和食盆一起出现，低头吃几口。
- 爪印菜单也可暂停散步、隐藏小狗、回到右下角或退出。小狗身体周围的透明区域允许点击穿透。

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
