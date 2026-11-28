# JaySplash — AnimeJay 启动图 + 开关记忆

给 AnimeJay 3.0 注入的 dylib，做两件事：

1. 启动时从 `splash1.jpg` ~ `splash4.jpg` 里随机挑一张全屏显示，右上角「跳过」，不点的话 2 秒自动淡出。
2. 记住 JIE 悬浮面板里的开关状态：关掉音效 / 雪花，下次启动保持关闭。

## 目录

```
Makefile                     编译脚本（xcrun + iPhoneOS SDK）
src/Splash.m                 源码
images/splash1..4.jpg        启动图（已裁成 1179x2556）
.github/workflows/build.yml  GitHub Actions 云编译
```

## 一、云编译出 dylib

1. 在 GitHub 新建一个仓库（Public 或 Private 都行）。
2. 把本目录下的**全部文件**传上去，注意 `.github/workflows/build.yml` 这个路径不能变。
3. 打开仓库的 **Actions** 标签页 → 左边选 `build-jaysplash` → 右边 **Run workflow**。
4. 等 1~2 分钟跑完，点进这次运行，页面底部 **Artifacts** 下载 `JaySplash.zip`。
5. 解压得到 `JaySplash.dylib`。

## 二、注入 + 签名

1. 用签名工具导入 `AnimeJay_splash.ipa`（这个包里已经把 4 张启动图放进了 `Payload/Runner.app/`）。
2. 选择「注入 dylib」，把 `JaySplash.dylib` 注入到 `Payload/Runner.app/`。
3. 用自己的证书签名，安装。

## 三、说明

- 启动图只覆盖前 2 秒，点「跳过」立即消失；找不到图片时自动跳过，不会卡住。
- 开关记忆默认认为面板初始状态是「开」，所以只记录「被关掉」的项，下次启动自动点一下还原。
- 「浮球显示」这一项不自动还原，避免把入口藏起来后没法再打开。
- 如果注入后启动闪退，先确认 dylib 注入路径是 `Payload/Runner.app/`，再确认签名工具把 `splash*.jpg` 一起打进包里了。

## 四、以后想改

- 换图：替换 `images/splash*.jpg`，同时用新图重打 IPA（图必须在 `Payload/Runner.app/` 根目录，文件名 `splash1`~`splash4`）。
- 改显示时长：`src/Splash.m` 里 `NSTimer ... WithTimeInterval:2.0`。
- 加图（5 张以上）：改 `arc4random_uniform(4)` 里的数字和文件名。
