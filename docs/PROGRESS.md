# Orca 跨对话进度与本地接手指南（PROGRESS）

> 本文档用于在云端对话与 Windows 本地对话之间同步上下文，使任意新对话无需历史聊天记录即可直接接替推进。
> 最后更新：2026-12-13（基于上游 `stablyai/orca` `main` 分支 `96303ea2`）

---

## 1. 当前状态与接力摘要

- **上游仓库**：`https://github.com/stablyai/orca`（MIT 开源）
- **个人 Fork 仓库**：`https://github.com/zeyayue8-creator/orca`
- **工作分支**：`custom/main`（保持 `main` 与上游 `stablyai/orca` 同步，所有个性化配置、文档与二次开发提交放在 `custom/main`）
- **总体三阶段路线**：
  1. **阶段一：了解用法与架构梳理** —— **已完成**（明确了 Orca 定位、Bot 自动化、多 Agent 编排机制及对应源码入口）
  2. **阶段二：Windows 本地部署与试用** —— **待开始（下一步）**
  3. **阶段三：确定痛点并做个性化源码改造** —— **待开始**

---

## 2. 用户环境与核心方向

- **本地操作系统**：`Windows`
- **主力 CLI Agent**：`Antigravity`（命令行可执行文件为 `agy`）
- **核心使用与改造方向**：`Bot 自动化` + `多 Agent 编排`

---

## 3. 另一对话可见进度与云端环境脚本

- 原云端对话已输出并挂载了环境初始化脚本 `/home/antigravity/env-setup.sh`（本分支已同步保存副本至 `docs/env-setup.sh`）。
- 该脚本针对 **Ubuntu 24.04+** 云端开发/CI 环境固化了以下版本与步骤：
  - **Node.js**：`24.22.3`（通过 `/opt/nvm`）
  - **pnpm**：`12.18.0`
  - **Bun**：`1.4.4`（位于 `$HOME/.bun/bin`）
  - **系统依赖**：`build-essential`、`python3`、`xvfb`、`libgtk-3-0t64`、`libnss3`、`libgbm1`、`libasound2t64`
  - **依赖安装**：根目录 `pnpm install --frozen-lockfile`（含 `node-gyp` 失败重试）+ 移动端独立 lockfile `pnpm -C mobile install --frozen-lockfile`
- **说明**：受平台对话隔离限制，当前对话无法读取另一云端对话的原始聊天记录；若那边还有未写入文件的口头约定或补充结论，可由用户手动追加到本文档后继续。

---

## 4. 阶段二：Windows + Antigravity (`agy`) 本地部署与避坑清单

### 4.1 安装并验证 Antigravity CLI (`agy`)

> Orca 调用的是独立的 **`agy` CLI**（安装 Antigravity 桌面应用不会自动配置 `agy`，`gemini` 是另一套 Agent）。

1. 在 **PowerShell** 中运行官方安装脚本（默认安装到 `%LOCALAPPDATA%\agy\bin`）：
   ```powershell
   irm https://antigravity.google/cli/install.ps1 | iex
   ```
2. **新开一个 PowerShell 窗口**加载更新后的 `PATH`，验证可执行文件并完成首次真实对话（仅 `agy models` 成功不代表凭证可用）：
   ```powershell
   Get-Command agy -All | Select-Object CommandType, Source, Definition
   agy --version
   # 进入任意项目目录启动 agy，完成 Google 登录并测试发送一条 prompt
   agy
   ```

### 4.2 安装与配置 Orca Windows 客户端

1. 从 [stablyai/orca Releases](https://github.com/stablyai/orca/releases/latest) 下载安装 `orca-windows-setup.exe`（Windows on ARM 设备选 `orca-windows-setup-arm64.exe`）。
2. 基础配置：
   - **Settings → Terminal**：默认 Shell 选 **PowerShell**。
   - **Settings → Agents**：点击 **Refresh**，确认检测到 **Antigravity**，建议将界面模式设为 **Chat**（结构化 Chat UI，对 Bot 与编排支持最佳）。
   - **Settings → Antigravity → Sign in with**：支持 Google 账号、Gemini API Key（本地加密存储）或 Google Agent Platform（ADC，`gcloud auth application-default login`）。

### 4.3 Windows & Antigravity 关键避坑点

1. **带空格路径的 Command 写法**：在 PowerShell 下若手动填写 `Command`，含空格路径必须使用 `&` 调用符（例如 `& "C:\Agent Tools\agy.exe"`），且**不要**把启动参数填进 `Command` 字段。
2. **Windows 与 WSL 共用 Command 字段**：若未来同时在 Windows 原生工作区和 WSL 发行版中使用 `agy`，请将 Windows 版 `agy` 加入 `PATH` 并保持 Orca 的 `Command` 为默认 `agy`，不要写死 Windows 绝对路径（否则 WSL 会报错找不到 Linux 可执行文件）。
3. **登录态与多账号并发限制**：
   - Antigravity 的 **Chat UI 登录**与终端 **`agy` 登录**是分别维护的；
   - 通过 `Settings → AI Provider Accounts → Antigravity` 可保存多个 `agy` 账号，但点击切换会修改本机共享凭证，**同一台机器无法让两个新开的 `agy` 终端同时绑定不同账号并发运行**。
4. **默认权限模式提醒**：Orca 默认为各 Agent 开启自动批准（Yolo 模式），而 Git Worktree **不是安全沙箱**（Agent 仍可读写本机与网络资源）。初期测试 Bot 和编排前，建议在 **Settings → Agents → Agent Permissions** 按需调整为 `Manual` 或确认信任边界。

---

## 5. 核心玩法速查：Bot 自动化 & 多 Agent 编排

### 5.1 Bot 自动化

Antigravity 已在 `src/shared/bots/bot-agents.ts`（`BOT_AGENTS`）中原生支持作为 Bot 引擎。

1. **模式 A：Orca Bots（长期记忆 + 派发 Worker + 外部连接器）**
   - 路径：侧边栏 **Bots → `+` → New bot**（支持 24 个内置模板如 *Bug investigation*、*CI failures*、*Daily standup notes*、*Pull request review*，或从空白创建）。
   - 运行引擎选 **Antigravity**，可直接指定模型与思考强度。
   - Bot 的人设与长期记忆以明文 Markdown 存储在 `SOUL.md`、`MEMORY.md`，可随时审阅和编辑。
   - 涉及改代码时，Bot 会自动创建 Worker 在隔离的 Git Worktree 中干活并提 PR；需要人类拍板的事项会进入 **Needs you** 队列。
   - **Connectors**：Slack / GitHub / Linear / Webhook 需登录 Orca 账号（由本地电脑主动出站连 Orca Cloud 拉任务，无需公网 IP）；Google（Gmail / Calendar / Drive）支持本机直连。
   - **Bot Group**：支持多个 Bot 在同一个群聊房间内通过 `@` 协同。
2. **模式 B：轻量定时自动化（`orca automations` CLI）**
   ```powershell
   # 推荐先加 --disabled 和 --precheck（precheck 返回非 0 则跳过，节省额度）
   orca automations create `
     --name "Weekday PR review" `
     --trigger weekdays `
     --time 09:00 `
     --precheck "gh pr list --json number -q .[0].number" `
     --prompt "检查待评审 PR 并总结高风险改动" `
     --provider antigravity `
     --repo my-repo `
     --disabled --json

   # 手动试跑验证（会跳过 precheck）
   orca automations run <automationId> --json

   # 验证通过后启用
   orca automations edit <automationId> --enabled --json
   ```
   - 支持 `--workspace active --reuse-session` 延续会话，或 `--extra-agent-args="--model <slug>"` 指定单任务模型（不可与 `--reuse-session` 同时使用）。
3. **Windows 跑 Bot 的已知限制**：
   - 目前仅 macOS/Linux 支持本地 Bot 对话跨 Orca 重启/更新保活；**Windows 上关闭或重启 Orca 会终止正在运行的 Bot 会话**。
   - 建议开启设置中的 **Keep computer awake** 防止休眠中断；若需 7×24h 在线，后续可搭配一台 Linux 主机跑 Remote Orca Server。

### 5.2 多 Agent 编排（Orchestration）

1. **开启与安装内置 Skill**：
   - 在 **Settings → Experimental** 打开 **Orchestration**。
   - 在 Orca 内置终端执行：
     ```powershell
     orca status --json
     orca skills install --skill orca-cli --skill orchestration
     ```
2. **核心模型与常用命令**：
   - 核心对象：`Run`（命名空间与协调者收件箱）→ `Task`（支持依赖 DAG 的任务）→ `Dispatch`（某次 Worker 执行实例）→ `Message`（收件箱异步通信）→ `Decision Gate`（阻塞等待决策）。
   - 典型编排命令（主协调者 Agent 在读取 `orchestration` skill 后会自动调用）：
     ```powershell
     orca orchestration run-create --objective "拆分子任务并行改造"
     orca orchestration task-create --spec "实现模块 A 并补充测试" --task-title "模块 A"
     orca orchestration worker-start --task <taskId> --worktree new-child --name module-a --agent antigravity --setup run
     orca orchestration check --run <runId>
     orca orchestration worker-read --dispatch <dispatchId> --limit 50
     orca orchestration worker-release --dispatch <dispatchId>
     ```
   - 嵌套深度默认支持 **4 层**（可在 Settings 调整 `Nested worker depth`）；支持在编排设置开启 **Let coordinators approve worker permission prompts** 让主协调者代批子 Worker 权限请求。
3. **Windows & Antigravity 编排注意事项**：
   - PowerShell 中 `@` 是特殊字符，使用群组地址广播时必须加引号：`--to "@all"`、`--to "@idle"`。
   - 本地新建子 Worktree 启动 Antigravity Worker 前 Orca 会自动配置信任（trust）；**通过 SSH 远程启动受监督的 Antigravity Worker 暂不支持该自动 trust 配置**。

---

## 6. 阶段三：个性化改造入口地图与 Windows 源码开发指南

### 6.1 重点模块的源码入口

| 改造目标 | 核心源码位置 | 备注 |
| --- | --- | --- |
| **Bot 引擎、模板、记忆、Skills 联动** | `src/main/bots/`、`src/shared/bots/` | 包含 `bot-agents.ts`、`bot-own-skills.ts`、`bot-look-around-runtime.ts` 等 |
| **定时自动化（CLI & 调度）** | `src/cli/automations/`、`src/main/automations/`、`src/shared/automations/` | 触发器解析、precheck、session 复用逻辑 |
| **多 Agent 编排协议与命令** | `src/cli/orchestration/`、`src/shared/orchestration/` | Run / Task / Dispatch / Gate 状态机与 CLI |
| **Antigravity (`agy`) 专属适配** | `src/main/antigravity/`、`src/shared/agent-session/options/catalog-providers/` | 模型目录、MCP 包装、登录与启动参数 |
| **桌面端 & Web UI 界面** | `src/renderer/src/` | React 19 + Tailwind + Zustand，需遵循 `docs/STYLEGUIDE.md` |
| **主题 / 面板 / 轻扩展** | `resources/plugins/` | 优先考虑插件机制，减少与上游合并冲突 |

### 6.2 Windows 本地源码开发与构建环境

在 Windows 本地对源码进行二次开发（`pnpm dev` / `pnpm build:win`），需准备：
1. **Node.js `24.22.3`**、**pnpm `12.18.0`**、**Bun `1.4.4`**（见根 `package.json` 与 `config/.bun-version`）
2. **Python 3** 与 **Visual Studio Build Tools**（安装 **Desktop development with C++** 工作负载，用于编译 `node-pty` 与原生模块）
   - 注：Windows 节点路径中若通过 PowerShell 安装 pnpm 且 Corepack 报 `EPERM`，直接执行 `npm install -g pnpm@12.18.0`。
3. 安装依赖与运行：
   ```powershell
   pnpm install
   pnpm -C mobile install --frozen-lockfile
   pnpm dev          # 启动本地开发版桌面应用
   pnpm build:win    # 构建 Windows 安装包
   ```
4. **代码校验约定**（来自 `AGENTS.md`）：
   - 改动完成后运行：`pnpm check:changed`（格式化、Lint、类型检查、受影响单测；绝不使用 `--no-verify`）。
   - 分块类型检查使用 `pnpm tc:node` / `pnpm tc:web` / `pnpm tc:cli`（项目用 `tsrs` / `bun`，**禁止直接运行裸 `tsc`**）。
   - 跑指定测试：`pnpm test <file.test.ts> --maxWorkers=2`。

---

## 7. 本地对话接手操作指南 & 待推进 Checklist

### 7.1 在 Windows 本地拉取本分支并交接给本地 Agent

1. 在 Windows 本地 PowerShell 克隆个人 Fork 并关联上游：
   ```powershell
   git clone -b custom/main https://github.com/zeyayue8-creator/orca.git
   cd orca
   git remote add upstream https://github.com/stablyai/orca.git
   ```
2. 在本地对话（如 Orca / Antigravity / 其他本地 IDE Agent）中发送以下接力指令即可无缝续接：
   > “请先阅读仓库里的 `docs/PROGRESS.md` 和 `AGENTS.md`，了解我当前已完成的阶段一进度、Windows + Antigravity (`agy`) 环境以及 Bot 自动化 / 多 Agent 编排的目标。接下来陪我开始阶段二的 Windows 本地安装验证（如果还没装依赖也帮我检查 Node 24 / pnpm / Bun / VS Build Tools），然后一起梳理阶段三要做的个性化改造清单。”

### 7.2 下一步待办 Checklist

- [ ] 在 Windows 安装并登录 `agy` CLI，确认 `agy --version` 与单次测试对话正常
- [ ] 安装 Orca Windows 客户端，配置默认 Shell 为 PowerShell 并启用 Antigravity（Chat 模式）
- [ ] 跑通 1 个带 `--precheck` 的 `orca automations` 或 Orca Bot
- [ ] 在 Settings → Experimental 开启 Orchestration，安装 `orca-cli` 与 `orchestration` skills，跑通 1 次多 Worker 编排任务
- [ ] 记录试用期间的痛点，确定阶段三首批个性化修改点并在 `custom/main` 分支开发验证
