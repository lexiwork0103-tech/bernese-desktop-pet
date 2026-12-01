# 桌面伯恩山

一只住在 Mac 桌面上的伯恩山幼犬。它会沿当前屏幕底部散步，停下来摇尾巴。把光标移到它附近，它会朝光标方向歪头、加快摇尾巴，停留片刻还会凑近一小步。

<img src="Assets/idle-0.png" width="184" alt="桌面伯恩山小狗">

- 从菜单栏的爪印图标暂停散步、隐藏小狗、让它回到右下角或退出。
- 暂停散步后，小狗仍会回应靠近的光标。隐藏后停止动画刷新。
- 小狗的透明窗口允许点击穿透。应用在本地运行，无需联网或辅助功能权限。

## 上传到 GitHub 并生成 Mac 应用

1. 解压源码包，将里面的文件和文件夹上传到 GitHub 仓库根目录。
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
