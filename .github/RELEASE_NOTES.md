## moonmark v0.36.3 — YAML 修复与合并键、Action/MCP 健壮性

MoonBit 写的 CommonMark Markdown 解析器 + HTML 渲染器，附 TOML / JSON /
YAML 1.2 解析与互转、JSON Schema 校验和 ECMA-262 正则引擎。

本版：修复 YAML 多行 plain scalar 在续行上合法 `:` 被误报的问题
（外部用户用 `src/config` 审计 K8s / Argo CD 清单时报告并定位）；
YAML 合并键 `<<` 按 PyYAML / go-yaml 语义合并进外层映射，锚点复用
配置段不再多出一层 `<<`；GitHub Action 断链检查补引用式链接与原始
HTML 链接、配置写错直接报错不再绿灯放行；MCP server 参数写错时
报错点名参数；VS Code 预览原地更新保滚动、相对链接可打开目标文件；
文档站模板摩擦修复与反馈回路（issue 模板、Action 报告链接）。
GitHub Action：`uses: yuxuan-fan/moonmark@v0.36.3`。
VS Code 扩展附 `moonmark-0.36.3.vsix`、WebAssembly 组件附
`moonmark.component.wasm`。二进制、库版本与 mooncakes 发布版均为 0.36.3
（npm 版停在 0.35.0）。

### 下载

| 平台 | 文件 |
| --- | --- |
| Linux x86-64 | `moonmark-linux-x64` |
| macOS Apple Silicon | `moonmark-macos-arm64` |
| Windows x86-64 | `moonmark-windows-x64.exe` |

单文件二进制，不依赖 MoonBit 运行时。下载后（Linux / macOS 先
`chmod +x`）：

```sh
./moonmark-linux-x64 render --gfm "# Hello *world*"
./moonmark-linux-x64 version
```

校验和见 `SHA256SUMS.txt`。二进制内含 MoonBit 核心标准库代码，
许可见随附的 `LICENSE` 与 `THIRD_PARTY_NOTICES.md`。

### 合规数字（实测，测试在仓库里）

- CommonMark 0.31.2：655 / 655
- GFM 专属示例：59 / 59（按 cmark-gfm 上游归一化比对）
- YAML 1.2：yaml-test-suite 343 个逐字嵌入用例全部通过
- `moon test`：4716 个测试全部通过

### 链接

- 在线编辑器：https://yuxuan-fan.github.io/moonmark/
- 使用指南：https://yuxuan-fan.github.io/moonmark/guide.html
- mooncakes：https://mooncakes.io/docs/yuxuan-fan/moonmark
- 作为库安装：`moon add yuxuan-fan/moonmark`（JS/TS：`npm install moonmark`）
