# Notepad

多标签记事本。

> 本项目用 [Moonbow](https://github.com/xlz-star/moonbow)（mb）框架改写自 [ashutoshswamy/gpui-notepad](https://github.com/ashutoshswamy/gpui-notepad)。原版使用 Rust 和 GPUI，这一版使用 MoonBit。

## 功能

- 多标签页，关闭后再打开会恢复上次的内容
- 查找替换、跳转到行、自动保存、行号和自动换行
- 内置 12 套配色，包括 Dracula、Nord、Tokyo Night 等
- 文件在外部被修改时会提示，不会直接覆盖

## 运行

先安装 [MoonBit 工具链](https://www.moonbitlang.com/download/)、Node.js 和系统的 C 编译器，然后在仓库根目录执行：

```sh
moon run main
moon run main -- notes.txt   # 直接打开文件
```

只支持 UTF-8 文本，原有的 BOM 会保留。

项目使用 Moonbow 0.13。装了它的命令行工具 [mb](https://github.com/xlz-star/moonbow/tree/main/cli)（0.14.0 以上）的话，也可以用：

```sh
mb run     # 运行
mb build   # 打包成桌面应用，macOS 上是 _build/macos/release/ 里的 .app
```

目前只在 macOS 上验证过构建、测试和运行。`cmd/` 下有安卓、iOS、鸿蒙的入口代码，但没有配套的原生工程，还不能直接打包。

## 和原版的关系

基于原版的 [32d48947](https://github.com/ashutoshswamy/gpui-notepad/tree/32d48947) 版改写。编辑器、搜索、标签页、存储和系统集成用 MoonBit 重写，会话和原版分开保存。不会从原版的发布页安装更新。

这是独立维护的改写版，这一版的问题请提到本仓库，不要打扰原作者。

## 许可证

MIT，与原版相同，原作者的版权声明见 [LICENSE](LICENSE)。依赖的许可证见 [NOTICE](NOTICE) 和 [licenses/](licenses/)。
