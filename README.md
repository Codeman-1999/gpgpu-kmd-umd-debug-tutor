# GPGPU KMD/UMD 中文调试导师 · 多 Agent 安装包

把原来那份单文件提示词 [`gpgpu-kmd-umd-debug-tutor.md`](./gpgpu-kmd-umd-debug-tutor.md)，做成**一套内容、五种装法**：一条命令装进 dst、dsh web、Claude Code、Codex、OpenCode，行为和写法都不变。

- 内容源只有一个：`skills/gpgpu-kmd-umd-debug-tutor/SKILL.md`
- 原文正文（第 7–305 行）**一字未改**，只把 frontmatter 换成五家都认的写法
- 各平台需要的额外文件（OpenCode agent、Claude 斜杠命令）在安装时从同一份正文派生，不会出现「改了 A 忘了 B」

---

## 1. 快速开始

```bash
cd gpgpu-kmd-umd-debug-tutor
./install.sh
```

脚本会探测你机器上实际存在的 agent（认 CLI，也认配置目录），只往存在的地方装。装完会打印每个平台的落点和验证方法。

```bash
./install.sh --all               # 忽略探测，五个入口全装
./install.sh --only claude,codex # 只装指定平台（dsh / claude / codex / opencode）
./install.sh --dry-run           # 只看计划，不落盘
./install.sh --status            # 看已装到哪些位置
./install.sh --uninstall         # 按清单卸载（备份文件不动）
./install.sh --link              # 用软链接代替拷贝，方便二次开发
./install.sh --prefix /tmp/x     # 把家目录整体重定向，沙箱/测试用
```

环境变量可覆盖默认家目录：`DSH_HOME`、`CLAUDE_CONFIG_DIR`、`CODEX_HOME`、`XDG_CONFIG_HOME`。

> `dst` 就是 `dsh-tui` 的启动器名（`dst --help` 与 `dsh-tui --help` 完全一致）。dst 和 `dsh web` 共用同一个 `$DSH_HOME`，所以**装一次，两边都生效**。

---

## 2. 装了什么

| 平台 | 落点 | 形态 | 怎么触发 |
|---|---|---|---|
| **dst / dsh web** | `~/.dsh/skills/gpgpu-kmd-umd-debug-tutor/SKILL.md` | 技能 | 描述故障时自动触发，或直接点名 |
| **Claude Code** | `~/.claude/skills/gpgpu-kmd-umd-debug-tutor/SKILL.md`<br>`~/.claude/commands/gpgpu-debug.md` | 技能 + 斜杠命令 | `/gpgpu-debug <日志>`，或直接描述故障 |
| **Codex** | `~/.codex/skills/gpgpu-kmd-umd-debug-tutor/SKILL.md` | 技能 | `$gpgpu-kmd-umd-debug-tutor`，或描述故障 |
| **OpenCode** | `~/.config/opencode/skills/gpgpu-kmd-umd-debug-tutor/SKILL.md`<br>`~/.config/opencode/agents/gpgpu-kmd-umd-debug-tutor.md` | 技能 + primary agent | `Tab` 切到该 agent，或 `@gpgpu-kmd-umd-debug-tutor` |

```
                    ┌──────────────────────────────┐
                    │ skills/<name>/SKILL.md       │  ← 唯一内容源
                    └──────────────┬───────────────┘
        ┌───────────────┬──────────┴─────────┬────────────────┐
        ▼               ▼                    ▼                ▼
   ~/.dsh/skills   ~/.claude/skills   ~/.codex/skills   ~/.config/opencode/skills
   (dst + web)     + commands/        (Codex)           + agents/<name>.md
```

说明几个容易踩的点：

- **dst 与 dsh web**：只装一份，两个入口共享。
- **OpenCode**：它自己会扫 `~/.claude/skills` 和 `~/.agents/skills`，所以多平台共存时同一条技能可能被它列出多次；内容完全一致，用哪份都一样。
- **共享根**：如果你的机器上更多工具都认 `~/.agents/skills`（DSH、OpenCode 都认），也可以只往那儿放一份，见第 6 节末尾。

---

## 3. 各平台细节

### 3.1 dst（dsh-tui）与 dsh web

```bash
mkdir -p ~/.dsh/skills
cp -R skills/gpgpu-kmd-umd-debug-tutor ~/.dsh/skills/
```

DSH 的扫描根按优先级从高到低是：项目级 `.dsh/skills`、项目级 `.agents/skills`、自定义目录、`$DSH_HOME/skills`（默认 `~/.dsh/skills`，跳过 `.system`）、`~/.agents/skills`。目录 bundle 或平铺的 `<name>.md` 都行，frontmatter 必须有 `name`（kebab-case）和 `description`，可选 `whenToUse`、`metadata`。

**验证**：新开一个 dst 会话，输入「帮我分析这段 dmesg：<贴几行>」。技能出现在目录里就说明装好了；热加载会让新技能不用重启也能进下一轮的技能列表。

### 3.2 Claude Code

技能拷贝（`install.sh` 默认走这条）：

```bash
mkdir -p ~/.claude/skills ~/.claude/commands
cp -R skills/gpgpu-kmd-umd-debug-tutor ~/.claude/skills/
cp commands/gpgpu-debug.md ~/.claude/commands/
```

**插件方式**（想在 `/plugin` 里统一管理、或分发给团队时用）：

```bash
claude plugin marketplace add "$PWD"
claude plugin install gpgpu-kmd-umd-debug-tutor@gpgpu-tutor
```

本仓库本身就是合法的 Claude Code 插件与 marketplace：`.claude-plugin/plugin.json` 是插件清单，`.claude-plugin/marketplace.json` 里插件名 `gpgpu-kmd-umd-debug-tutor`、marketplace 名 `gpgpu-tutor`。插件方式会顺带注册 `/gpgpu-debug` 命令。

**验证**：`/gpgpu-debug 帮我看看这份 build.log`。

### 3.3 Codex

```bash
mkdir -p ~/.codex/skills
cp -R skills/gpgpu-kmd-umd-debug-tutor ~/.codex/skills/
```

Codex 从 `$CODEX_HOME/skills/<name>/SKILL.md` 发现技能（默认 `~/.codex/skills`）。`skills/<name>/agents/openai.yaml` 是 Codex 技能列表里的展示信息（显示名、一句话简介、默认提示），其它平台会忽略这个文件。

**验证**：输入 `$gpgpu-kmd-umd-debug-tutor 分析这份 dmesg`，或直接描述故障等它自己选中。

仓库里还有 `.codex-plugin/plugin.json`，供使用 Codex 插件体系（`~/.agents/plugins/marketplace.json`）的机器引用；不用插件体系时它不参与工作，留着无害。

### 3.4 OpenCode

```bash
mkdir -p ~/.config/opencode/skills ~/.config/opencode/agents
cp -R skills/gpgpu-kmd-umd-debug-tutor ~/.config/opencode/skills/
./install.sh --only opencode     # 由它生成下面的 agent 文件
```

技能部分和别家一样；agent 文件是 OpenCode 特有的，安装器会把 `SKILL.md` 的正文整段搬进去（只剥掉开头那段 frontmatter），换成：

```yaml
---
description: GPGPU KMD/UMD 中文调试导师：证据优先、单步教学，全程简体中文。…
mode: primary
---
```

`mode: primary` 意味着它是一个可以 `Tab` 切过去的主 agent，适合「整场会话都按导师模式来」；如果你只想当子 agent 用，把 `primary` 改成 `subagent` 即可（新版按 `~/.config/opencode/agents/`，旧版 `agent/` 也认，安装器统一用 `agents/`）。

**验证**：`Tab` 切换 agent，或 `@gpgpu-kmd-umd-debug-tutor 看下这个 GPU hang`。

---

## 4. 怎么用

三种说法都能触发，差别只在入口：

**① 直接贴日志**

> 帮我分析这段 dmesg，GPU 任务卡住了：
> `[ 1234.567] galcore: hang check timeout ...`

它会先建时间线、区分「发现异常的位置 / 最早出错的位置 / 根因位置」，再问你要仓库路径和内核版本，然后只给**一条**最小命令。

**② 编译失败**

> build.log 里 umd 编译挂了，帮我找第一个真正的错误。

它会跳过最后一大堆级联报错，回到第一个实质性错误，顺着头文件/宏/条件编译分支查。

**③ 只要结论**

> 证据够了，直接给我完整报告。

默认是单步教学；明确要报告时才按导师规则第九节的十段式模板输出（现象、时间线、调用路径、已验证源码位置、根因与置信度、已排除假设、最小修复、复现验证、知识点、独立复现方法）。

---

## 5. 兼容性是怎么做的

四个约束，缺一个就会在某个平台上翻车：

1. **内容源唯一。** 平台专属文件在安装时派生，正文永远只有一份。
2. **frontmatter 取交集。** 只保留 `name` + `description`——五家都强制要求这两个。原文件的 `whenToUse` 已并入 `description`，语义没丢；name 保持 kebab-case（五家的共同要求），长度 25 字符，description 247 字符，都在 1024 上限内。
3. **正文原样。** 原文第 7–305 行整段搬入，包括所有 `---` 分隔线；安装器剥离 frontmatter 时只剥文件开头那一段，正文里的分隔线不会误删。
4. **平台元数据各归各家。** Codex 的 `agents/openai.yaml`、Claude 的 `.claude-plugin/`、OpenCode 的 `agents/*.md` 互不干扰，谁不认识谁忽略。

唯一新增的内容是正文末尾的 **附录 A：跨平台执行约定**。它只做两件事：把原文提到的工具（Serena、superpowers、debug-agent、DSH 内置工具）映射到各平台的等价能力并给出回退方案；提醒原文 §1.6 的工作区路径是作者环境示例。原有规则的优先级、措辞一条都没改。

---

## 6. 能力差异与替代

原文假设环境里有 Serena、superpowers、debug-agent。换到 Claude Code / Codex / OpenCode 时这些不一定在，附录 A 已经写死回退路径，这里再列一遍方便查：

| 原文能力 | 有就用 | 没有就退 |
|---|---|---|
| Serena 语义索引 | `s.lsp.find_symbol` / `find_referencing_symbols` | `rg`、`git grep`、`ctags`、`compile_commands.json` + clangd、`gcc -E` |
| superpowers 调试纪律 | 加载 `systematic-debugging`、`verification-before-completion` | 手工执行同样的四阶段：根因调查 → 模式分析 → 假设验证 → 实施 |
| debug-agent 插桩 | 起日志服务器、`#region debug log` 插桩、按行号判定 | `trace_printk`、`ftrace`、`kprobes`、`perf`、`trace-cmd` |
| DSH 内置工具 | `bash` / `read` / `grep` / `glob` / `todo_write` | 当前平台的 shell、读文件、搜索、待办 |

想省事只装一份共享技能的话：

```bash
mkdir -p ~/.agents/skills && cp -R skills/gpgpu-kmd-umd-debug-tutor ~/.agents/skills/
```

DSH 和 OpenCode 都扫这个目录；Claude Code 和 Codex 仍然需要各自的 `~/.claude/skills`、`~/.codex/skills`。

---

## 7. 常见问题

**装完没看到技能？**
新开会话（目录刷新发生在下一个模型步骤）；确认 `SKILL.md` 在正确路径、`name` 与目录名一致、frontmatter 有 `name` 和 `description`。

**OpenCode 里看到两条同名技能？**
它同时扫了自己的配置目录和 `~/.claude/skills`。两份内容一致，无视即可；想干净就删掉其中一份。

**更新怎么弄？**
重新跑 `./install.sh`。内容一致的目录直接覆盖；目标位置已有**别人**的东西时，先备份成 `<目标>.bak.<时间戳>` 再写。

**怎么卸载？**
`./install.sh --uninstall` 按安装清单精确删除，`*.bak.*` 保留。Claude 插件方式装的用 `claude plugin uninstall gpgpu-kmd-umd-debug-tutor@gpgpu-tutor`。

**Windows 能用吗？**
WSL / Git Bash 直接跑 `./install.sh`；纯 PowerShell 环境按第 3 节的手动命令复制到对应目录即可。

**原文里的 `/root/code` 是什么？**
作者环境的工作区示例。换机器时先 `ls`、`git -C <repo> status` 确认真实仓库边界，再把语义索引激活到实际出问题的仓库——附录 A 第 1 条写的就是这件事。

**能发布出去给别人装吗？**
仓库布局同时兼容几种常见分发方式：`skills/<name>/SKILL.md` 能被 `npx skills add <repo>@gpgpu-kmd-umd-debug-tutor` 识别；`.claude-plugin/` 让它成为可 `marketplace add` 的 Claude Code 插件；`.codex-plugin/` 是 Codex 插件清单。发布前记得把两个 manifest 里的 `author` 换成你自己。

---

## 8. 目录结构

```
.
├── README.md                          # 本文档
├── install.sh                         # 一键安装 / 状态 / 卸载
├── gpgpu-kmd-umd-debug-tutor.md       # 原始单文件版（未改动，留作溯源）
├── skills/
│   └── gpgpu-kmd-umd-debug-tutor/
│       ├── SKILL.md                   # 唯一内容源：原文正文 + 附录 A
│       └── agents/
│           └── openai.yaml            # Codex 技能列表展示信息
├── commands/
│   └── gpgpu-debug.md                 # Claude Code 斜杠命令 /gpgpu-debug
├── .claude-plugin/
│   ├── plugin.json                    # Claude Code 插件清单
│   └── marketplace.json               # Claude Code marketplace（gpgpu-tutor）
└── .codex-plugin/
    └── plugin.json                    # Codex 插件清单
```

---

## 9. 验证记录

在本机沙箱（`--prefix`）实际跑过，不是纸面声明：

- 四个平台落点全部生成，`--status` 能逐条列出
- `SKILL.md` 正文与原文件逐字对比：一致（9724 字符）
- 正文里的 3 处 `---` 分隔线在派生出的 OpenCode agent 里全部保留
- frontmatter：`name` 符合 `[a-z0-9]+(-[a-z0-9]+)*`，`description` 247 字符
- `plugin.json` / `marketplace.json` / `openai.yaml` / 命令 frontmatter 全部解析通过
- 幂等重装、`--only` 增量清单合并、`--link`、`--uninstall` 均验证

---

*原文件、原始规则与教学口径均来自 `gpgpu-kmd-umd-debug-tutor.md`；本安装包只负责搬运与适配。*
