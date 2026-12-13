<p align="center"><img src="docs/img/icon.png" width="104" alt="BasaltBar"></p>
<h1 align="center">BasaltBar</h1>
<p align="center">在 Mac 菜单栏查看 Basalt 的推理速度和硬件状态。</p>
<p align="center">
  <a href="https://github.com/Ryuchen/BasaltBar/stargazers"><img src="https://img.shields.io/github/stars/Ryuchen/BasaltBar?label=Stars&amp;color=e3b341&amp;style=flat" alt="GitHub Stars"></a>
  <a href="https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md"><img src="https://img.shields.io/badge/Sponsor-%E2%99%A5-d45c80" alt="赞助 Ryuchen"></a>
</p>
<p align="center"><a href="https://github.com/Ryuchen/BasaltBar/releases/latest">下载最新版</a> · <a href="https://github.com/Ryuchen/BasaltBar/actions/workflows/ci.yml">构建状态</a> · <a href="README.md">English</a></p>

[Basalt](https://github.com/jesdga95/basalt) 在推理机器上运行，BasaltBar 在 Mac 上通过一条状态流读取数据。菜单栏常驻 Prefill 和 Decode 速度。点击即可查看显存占用、专家路由和槽位统计。

<p align="center">
  <img src="docs/img/overview.png" width="350" alt="监控概览">
  <img src="docs/img/experts.png" width="350" alt="放大的专家热力图">
  <br><sub>界面使用模拟数据展示。BasaltBar 是独立开发的第三方客户端。</sub>
</p>

## 快速开始

1. 在 [Releases](https://github.com/Ryuchen/BasaltBar/releases/latest) 下载通用版 ZIP 和同名校验文件。在下载目录执行 <code>shasum -a 256 -c BasaltBar-v*.zip.sha256</code>。
2. 解压后将应用放入「应用程序」，启动后点击菜单栏六边形图标。支持 macOS 14 及以上的 Apple Silicon 和 Intel Mac。当前发行版使用临时签名，未经 Apple 公证。如系统阻止打开，可从源码构建。
3. 点击齿轮，填写服务根地址，如 <code>https://basalt.example.com/</code>。支持反向代理前缀，不要追加 <code>/v1</code>。输入 API 密钥后点击「连接服务器」。

远程连接请使用 HTTPS。HTTP 会明文传输密钥。代理需要转发 <code>api/</code> 与 <code>v1/</code>，允许 SSE 实时传输并避免重定向。默认地址为 <code>http://127.0.0.1:8080</code>。

「存入本机钥匙串」默认开启。应用收到有效状态后保存新密钥，重启时按服务地址读取。关闭开关可仅在本次使用新密钥。「移除已存密钥」会删除对应条目，当前连接仍可使用内存中的密钥。

## 设置

点击菜单栏面板右上角的齿轮。以下设置已合入主分支，可[从源码构建](#构建与发布)，v0.1.0 安装包尚未包含这些更新。

| 设置项 | 使用方式 |
| --- | --- |
| 语言 | 默认简体中文，可选 English 或跟随系统。跟随系统时，中文系统显示简体中文，其他语言显示英文。 |
| 外观与强调色 | 跟随 macOS 或固定浅色、深色。可选海蓝、青绿、紫罗兰、琥珀四种强调色。语言和外观即时生效，自动保存在本机。 |
| 当前服务器模型 | 点击「切换」加载模型或卸载当前模型。面板顶部仅显示当前模型名。更改服务器地址后，先连接新地址再切换模型。 |

## 读懂监控面板

| 区域 | 读数与操作 |
| --- | --- |
| Prefill 与 Decode | 显示实时速度，空闲时沿用最近有效值。历史 Prefill 只统计未缓存输入至少 512 tokens 的请求。 |
| 专家分布 | 最多显示 576 个分组。颜色代表引擎标记的存储层，亮度表示相对访问速率。点击可锁定分组，右上角可放大。密集模型显示权重切片。 |
| 硬件 | 显示服务器 CPU 负载、已用与总内存（GiB）、GPU 利用率、功耗、温度和显存。悬停查看 CPU 详情和可用内存。多卡时用箭头切换。 |
| 槽位 | 点击查看上下文、缓存命中、首字延迟和推测解码。草稿提议数超过 20 才显示接受率。 |

模型加载与卸载、调整计价和重置统计会直接影响远端服务。[槽位详情](docs/img/slot.png)

## 构建与发布

安装 Xcode 26 或更高版本，在项目目录执行 <code>make test</code> 和 <code>make package</code>。运行 <code>open dist/BasaltBar.app</code> 启动。MiSans 为可选字体，缺少对应字重时使用系统字体。详见[发布流程](docs/releasing.md)。

## 开发与支持

我在 **Nexus-OPC** 工作流中以 **Orca** 为基础，借助 **Codex、Antigravity 和 DeepSeek** 开发和维护 BasaltBar。感谢 Basalt 社区提供推理引擎、状态接口与原版控制台。

[提交反馈](https://github.com/Ryuchen/BasaltBar/issues) · [通过微信或支付宝赞助](https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md)

<table align="center">
<tr>
<td align="center"><a href="https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md"><img src="https://raw.githubusercontent.com/Ryuchen/ImageBed/c3381ac748cacf0b5601e001a5f2dc1e94762ce4/wechat.jpg" width="160" alt="微信支付"></a><br>微信支付</td>
<td align="center"><a href="https://github.com/Ryuchen/ImageBed/blob/sponsor/SPONSOR.md"><img src="https://raw.githubusercontent.com/Ryuchen/ImageBed/c3381ac748cacf0b5601e001a5f2dc1e94762ce4/alipay.jpg" width="160" alt="支付宝"></a><br>支付宝</td>
</tr>
</table>
