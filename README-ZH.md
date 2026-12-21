# Infrastructure Binary Utility commands

[English](README.md) | [日本語](README-JP.md) | [中文](README-ZH.md) | [Español](README-ES.md) | [हिन्दी](README-HI.md)

本仓库包含一组便捷脚本,用于安装和管理开发环境。

## 概述

这些脚本主要面向 macOS 和 Linux(Ubuntu),用于协助设置各种工具、应用程序和系统配置。它们属于实验性质,并在持续开发中。

## 文档

有关每个脚本的详细信息(包括其用途、用法和参数),请参阅完整指南:

**[>> 脚本和工具文档 (PROMPT.md)](PROMPT.md)**

## 安装

`bin/` 是一个**开发者环境**——它位于 `tne-plugins` 的下游,而 `tne-plugins` 拥有运行时平台。请先安装平台。

### 第 1 步 — 平台(无需预先安装任何工具链)

```bash
# Install Claude Code (pick one)
brew install --cask claude
# or: npm install -g @anthropic-ai/claude-code

# Install the TNE plugin
claude plugin install tne@tne-plugins

# Inside Claude Code — bootstrap runtime deps then AI stack:
/tne:p-cio-install0-bootstrap    # brew, bash 5, git, mise, direnv
/tne:p-cio-llm0-install          # litellm, cliproxyapi, LaunchAgent
```

### 第 2 步 — 开发者环境(本仓库)

安装 tne-plugins 之后,`pre-install.sh` 会自动完成上述两个步骤,并克隆 src 单体仓库。如果你已经有了检出的代码,也可以直接运行 `install.sh`:

```bash
bash pre-install.sh    # Homebrew + claude + plugin install + bootstrap (bare Mac)
bash install.sh        # 1Password, chezmoi dotfiles, zsh, git tools, SSH config
```

`install.sh` **仅用于开发**——它假定 tne-plugins 已经安装,并且 `p-cio-install0-bootstrap` 已经运行。它会添加平台本身不需要的工具。

### 各层内容所在位置

| 层级       | 位置           | 内容                                        |
| ---------- | -------------- | ------------------------------------------- |
| 平台       | `tne-plugins`  | 运行时依赖、AI 栈、LaunchAgent、服务脚本    |
| 开发者环境 | `bin/`(本仓库) | 1Password、chezmoi、zsh、git 工具、安装脚本 |
| 库         | `lib/`         | bin/ 脚本使用的共享 bash/make 库            |

完整的管辖规则请参见 tne-plugins 中的 `r-cio-install90-dep-layers`。

### 查找特定的安装脚本

```bash
grep -i "docker" install-*.sh
```

## 环境管理

- **版本管理:** 使用 `asdf` 通过 `.tool-versions` 文件管理工具版本(Node、Python 等)。
- **目录级环境:** 推荐使用 `direnv`,通过 `.envrc` 文件按目录管理环境变量。这非常适合从 1Password 加载机密信息,或激活 Python 虚拟环境。

## 软件包自定义

安装脚本对软件包数组(`PACKAGE`、`PYTHON_PACKAGE`、`NODE_PACKAGE` 等)使用 `+=` 追加运算符。这意味着你可以在运行脚本之前先设置数组,从而注入额外的软件包:

```bash
# Install markdown tools plus an extra brew package
PACKAGE=(my-extra-tool) ./install-markdown.sh

# Add extra Python packages alongside the script defaults
PYTHON_PACKAGE=(my-py-tool) ./install-markdown.sh
```

脚本自身的软件包会追加到你提供的内容之后,因此你的额外软件包和脚本默认软件包会在一次运行中一并安装。

## 已知的安装问题

### uv 与 macOS TCC 隐私提示

`uv` 通过 `brew install uv` 安装(系统级,所有用户和 LaunchAgent 均可使用)。

**TCC 提示问题:** `brew install uv` 会把二进制文件放在带版本号的 Cellar 路径下(例如 `/opt/homebrew/Cellar/uv/0.11.23/bin/uv`)。macOS TCC 将隐私授权绑定到**确切解析后的二进制路径**。每次 `brew upgrade uv` 都会创建新的 Cellar 目录——TCC 会把它视为一个未授权的新二进制文件,并在登录时由 LaunchAgent 再次弹出提示 _"uv would like to access data from other apps"_。

**解决方法 — `uv-tcc-grant.sh`:** 同时向稳定的 Homebrew keg 符号链接(`/opt/homebrew/bin/uv`,升级时不会改变)和当前解析出的 Cellar 路径(覆盖在检查 TCC 时会解析符号链接的 macOS 版本)授予 TCC 权限。一个 `WatchPath` launchd 代理(`ai.tne.uv-tcc-grant`)会监视 `/opt/homebrew/Cellar/uv`,并在每次 `brew upgrade uv` 之后自动重新运行授权,从而始终覆盖新的 Cellar 路径。

安装后运行一次,或在提示再次出现时随时运行:

```bash
bash bin/uv-tcc-grant.sh
```

需要在“系统设置 → 隐私与安全性”中为终端(Terminal)授予**完全磁盘访问权限**(写入 TCC 数据库时需要,仅需一次)。

### 1Password shell 补全 — 必须使用 `[[ -o interactive ]]` 保护

`OMZP::1password`(oh-my-zsh 的 1Password 插件)每次加载时都会无条件运行 `op completion zsh >| _op &|`(后台运行并脱离作业控制)——即使补全文件已经存在。如果 1Password 守护进程被锁定或响应缓慢,该后台任务会无限期地挂起在 `SN`(休眠、低优先级)状态,并且永远不会被回收。在一次很长的开发会话中,会产生大量非交互式登录 shell(Claude Code Bash 工具、direnv 钩子、launchd 服务),从而累积数百个卡住的 `op completion zsh` 进程。

`install-1password.sh` 会将此保护写入 `~/.zshrc`:

```zsh
[[ -o interactive ]] && zinit snippet OMZP::1password
```

这样可以确保该插件仅在真正的交互式 shell(iTerm 标签页、VS Code 终端)中加载,因为在这些环境中用户已经解锁了 1Password。非交互式登录 shell(`zsh -lc`、`bash -lc`)会完全跳过它。

**`install-zsh.sh` 不会写入此代码块**——它专属于 `install-1password.sh`,因此原因说明与代码放在一起。

如果卡住的进程不断累积,可以用以下命令终止它们:

```bash
pkill -f 'op completion zsh'
```

## 机密管理

强烈建议避免“静态存储”机密信息。请使用 1Password(`install-1password.sh`)。较旧的 Veracrypt 和 `stow` 框架已被弃用且默认关闭;它仅作为可选启用的遗留方案保留。更多详情请参见 [`install-secrets.sh`](./install-secrets.sh) 以及 [`PROMPT.md`](./PROMPT.md) 中的文档。

### `add-user.sh`

向本地机器添加新用户,并配置其 UID、组、密码和 SSH 密钥。

### `change-string.sh`

一个在一个或多个文件中对字符串进行全局查找和替换的实用工具。

### `change-user.sh`

更改用户的 UID 和 GID,使其与用户文件中指定的值一致。

### `checkaws.py`

一个 Python 脚本,用于检查并验证环境中的 AWS 凭据。

### `claude-clean.sh`

清理孤立的 Claude Code 进程(泄漏的 node、bash 和僵尸进程)。不带标志时,仅终止孤儿进程和僵尸进程。使用 `-f` 强制终止所有与 Claude 相关的进程,使用 `-n` 进行试运行,使用 `-9` 发送 SIGKILL。

### `cleanup-brew.sh`

用于在 macOS 上清理 Homebrew 软件包的脚本。

### `compass-arena-all-models.sh`

对 `litellm` 通过由 `compass.sh` 启动的代理当前报告的每个模型进行往返测试,将其分类为通过/跳过/失败,并写出 JSON 摘要(标志为 `--base-url`、`--output`、`--min-pass-rate`;默认值分别为 `http://127.0.0.1:4000`、标准输出,以及 80% 的通过率阈值)。它会跳过与 `arena-exclusions.yaml` 匹配的模型(例如仅支持图像或本地推理、不遵循 chat-completions 约定的模型),并将 401/429 或“no credentials configured”的响应正文归类为跳过而非失败,这样缺少某个提供商的密钥就不会拖垮整个运行。需要在环境中设置 `LITELLM_MASTER_KEY`——通过 `op run --env-file ~/.config/tne/op-secrets.env -- compass-arena-all-models.sh` 运行,且所针对的由 `compass.sh` 启动的代理本身也必须是在 `op run` 下启动的(参见下文的 `compass.sh`——已经在无机密状态下运行的 litellm 进程不会被重启或重新注入机密,其后的每个模型都会报告“no credentials configured”)。被 `tests/compass.bats`(e2e-full 层级)使用,也可独立使用。

截至 2026-10-24,针对完整配置的模型列表(81 项):44 项通过,20 项跳过(没有凭据或使用不受支持约定的本地/图像/全模态模型),17 项失败——通过率为 72%,略低于 80% 的默认阈值。其余失败是按提供商划分的,而非系统性问题:四个 OpenRouter `or-*` 模型和三个 `nemotron-*` 模型返回 401(OpenRouter 密钥过期/已轮换),四个 OpenAI 的 `gpt-5.4*`/`gpt-5.3-codex-spark`/`routellm` 条目返回 400(请求格式或模型 ID 不匹配),四个 `gpt-6-*` 条目和 `gemini-robotics-er-1.6-preview` 返回 404(上游模型 ID 已弃用/重命名),`gemini-nano-banana-2.1` 返回 500。这些都不指向 `compass.sh`/litellm 基础设施问题——每一项都是各自独立的提供商密钥或模型目录漂移问题,需要单独跟踪。

### `compass.sh`

可切换后端的启动器和 harness 入口(元 harness),它拥有 `litellm` 以及通用的模型后端基础设施(mlflow、postgres、redis、cliproxyapi、routellm、lms-server),使 Claude Code 和其他 harness 能够通过单个本地 litellm 代理在不同模型后端之间切换。标志为 `-H harness`(要执行哪个 CLI 二进制,默认为 `claude`)和 `-P provider`(通过代理路由到哪个模型/提供商);标志之后的所有内容,或字面量 `--` 之后的所有内容,都会原样传递给解析出的 harness 二进制。`--status` 会打印按端口划分的健康状况表并退出;`--stop` 会终止由 compass 拥有的附属进程(postgres/redis 保持运行)。不带任何标志/参数时,启动/验证整个栈然后退出(仅服务模式,例如用于 LaunchAgent)。

要求其验证列表中的每个提供商密钥(`LITELLM_MASTER_KEY`、`MOONSHOT_API_KEY`、`MINIMAX_API_KEY`、`MINIMAX_PLAN_KEY`、`Z_AI_PLAN_KEY`、`ALIBABA_PLAN_KEY`、`DEEPSEEK_API_KEY`、`OPENROUTER_API_KEY`、`GEMINI_API_KEY`、`SAMBANOVA_API_KEY`、`CLIPROXYAPI_KEY`、`OPENAI_API_KEY`、`LM_STUDIO_API_TOKEN`)都已在环境中设置——规范的调用方式是 `op run --env-file ~/.config/tne/op-secrets.env -- compass.sh`。它仅在 `if ! port_open "$LITELLM_PORT"` 时才启动 litellm——如果已有 litellm 进程正在监听该端口(例如来自之前以不同方式获取机密的调用),`compass.sh` 会让它原样继续运行,并且不会向其重新注入机密;若要获取修正后的机密,请先执行 `compass.sh --stop`,然后在 `op run` 下重新启动。

### `conda-activate.sh`

一个用于激活 `restart` conda 环境的简单脚本。

### `create-agents-authorized-keys.sh`

汇总用户公钥,以授予对代理账户的访问权限。

### `create-prebuild-private.sh`

(Linux)为预构建机密创建一个加密目录。

### `create-private-prebuild.sh`

(macOS)为预构建脚本创建一个加密磁盘映像。

### `delete-google-user.sh`

删除 Google Workspace 用户并归档其数据。

### `disk-info.sh`

显示已连接存储设备的详细信息。

### `disk-wipe.sh`

安全擦除磁盘。**请极其谨慎地使用。**

### `docker-list-tags.sh`

列出公共注册表上某个 Docker 镜像的所有标签。

### `docker-machine-create.sh`

在一系列主机上创建 Docker Swarm。

### `dotfiles-backup.sh`

在从仓库建立链接之前,备份现有的 dotfiles。

### `dotfiles-to-repo.sh`

将 dotfiles 移入由 `stow` 管理的仓库。

### `download-acml.sh`

下载 AMD 核心数学库(ACML)。

### `exif-copy.sh`

在图像文件之间复制 EXIF 元数据。

### `find-broken-symlinks.sh`

查找并列出失效的符号链接。

### `fix-ssh-permissions.sh`

修正 SSH 密钥和其他敏感目录的文件权限。

### `gcloud-create.sh`

为 Terraform 设置 Google Cloud Platform 项目。

### `gcloud-serviceaccount-create.sh`

创建 Google Cloud 服务账户。

### `get-ip.sh`

获取主机的 IP 地址。

### `git-create-repo.sh`

创建 GitHub 仓库(默认为私有)并启用 delete_branch_on_merge,或将该设置应用于现有仓库。

### `git-ls-large.sh`

列出 git 仓库中的大文件。

### `git-merge-repos.sh`

将一个 git 仓库合并到另一个中。

### `git-set-default-branch.sh`

更改 GitHub 仓库的默认分支。

### `git-submodule.sh`

所有 git 子模块工作流的单一入口:`git-submodule.sh <verb>
[flags]`。不带 verb 时运行 `pull`。它取代了以前的 `git-submodule-*.sh` 系列(18 个文件,其中 8 个是符号链接别名);旧名称到新 verb 的对应关系请参见[迁移](#从-git-submodule-sh-迁移)。

#### Verbs

| Verb      | 作用                                                                          |
| --------- | ----------------------------------------------------------------------------- |
| `pull`    | 初始化并更新所有子模块,切换到默认分支,拉取(`-S`:仅切换,`-R`:变基)             |
| `track`   | 将每个子模块的 `.gitmodules` 分支设置为其检测到的默认分支                     |
| `push`    | 日常循环:`fix`、`track`、`pull -R`、上游变基 + 推送、提交父仓库               |
| `fix`     | 递归扫描子模块中的问题并自动修复(过期条目、缺失 URL、分离的 HEAD、autodelete) |
| `reset`   | **破坏性操作**:对父仓库和子模块执行 `git reset --hard` + `git clean -xfd`     |
| `install` | 通过在每个子模块中运行 `make` 来安装 lib Makefile、工作流和 pre-commit        |
| `hooks`   | 在组织拥有的子模块中标准化 pre-commit 钩子(`-o` 组织,`-f` 强制)               |
| `add`     | 一次性设置:fork 上游仓库并添加为子模块,然后执行 `track` + `pull`              |
| `rm`      | 移除子模块或更改其 origin                                                     |

`git-submodule.sh <verb> -h` 会显示每个 verb 的标志。

#### 流水线

```text
git-submodule.sh add                (one-time setup: fork + add submodules)
  +-- track                         (configure .gitmodules tracking)
  +-- pull -S                       (switch submodules to default branch)
  +-- pull                          (init + sync + pull)

git-submodule.sh push               (daily workflow: sync + push + commit parent)
  +-- fix                           (step 0: auto-fix problems)
  +-- track                         (step 1: configure tracking)
  +-- pull -R                       (step 2: init + sync + pull --rebase)
  +-- foreach: upstream rebase+push (step 3: unique to push)
  +-- parent repo: commit + push    (step 4: update submodule refs)
```

#### 通用标志

| 标志 | 说明                           |
| ---- | ------------------------------ |
| `-h` | 显示帮助                       |
| `-d` | 切换调试模式                   |
| `-v` | 切换详细输出                   |
| `-n` | 试运行(打印命令但不执行)       |
| `-l` | origin 远程名称(默认:`origin`) |
| `-p` | 仓库路径(默认:`$PWD`)          |

并非每个 verb 都接受所有标志;请使用 `-h` 查看该 verb 的标志。

#### 示例

```bash
git-submodule.sh                   # same as: pull
git-submodule.sh pull -R -n        # dry run a rebase sync
git-submodule.sh pull -S           # just switch every submodule to its default branch
git-submodule.sh push              # recursive: fix, track, pull -R, rebase upstream, push, commit parent
git-submodule.sh push -r "bin lib" # explicit mode: listed repos only
git-submodule.sh hooks -o extern -p /path/to/repo
git-submodule.sh add -u richtong   # fork from richtong org
```

所有 verb 都使用 `lib-git.sh` 中的 `git_default_branch()` 来检测默认分支:首先使用缓存的 `remote/HEAD`(无需网络),然后是 `git remote set-head -a`,最后是 `main`。

#### 从 `git-submodule-*.sh` 迁移

旧名称(包括所有符号链接别名)已被移除,没有保留兼容层。

| 旧脚本                                                    | 新命令                     |
| --------------------------------------------------------- | -------------------------- |
| `git-submodule-pull.sh`, `git-submodule-update.sh`        | `git-submodule.sh pull`    |
| `git-submodule-checkout-default.sh`, `-switch-default.sh` | `git-submodule.sh pull -S` |
| `git-submodule-track.sh`, `git-submodule-set-branch.sh`   | `git-submodule.sh track`   |
| `git-submodule-sync.sh`, `git-submodule-commit-push.sh`   | `git-submodule.sh push`    |
| `git-submodule-doctor.sh`, `-detect-and-fix.sh`           | `git-submodule.sh fix`     |
| `git-submodule-reset.sh`, `git-submodule-clean-all.sh`    | `git-submodule.sh reset`   |
| `git-submodule-bootstrap.sh`, `-install-lib.sh`           | `git-submodule.sh install` |
| `git-submodule-pre-commit.sh`                             | `git-submodule.sh hooks`   |
| `git-submodule-fork-init.sh`, `-upstream-install.sh`      | `git-submodule.sh add`     |
| `git-submodule-rm.sh`                                     | `git-submodule.sh rm`      |

### `hashdeep-audit.sh`

根据 hashdeep 文件审计目录。

### `hashdeep-create.sh`

为一组文件或目录创建 hashdeep 文件。

### `install-1password.sh`

安装 1Password 及其 CLI。

### `install-11template.sh`

安装 11template。

### `install-accounts.sh`

从文件添加组和用户(已弃用)。

### `install-agent.sh`

安装无人值守代理的配置。

### `install-agents.sh`

为每个代理复制 ssh 和预构建脚本。

### `install-ai.sh`

安装桌面 AI 工具。

### `install-android-tools.sh`

安装 Android Studio 和平台工具。

### `install-android.sh`

安装 Android Studio。

### `install-ansible.sh`

安装 Ansible。

### `install-asdf.sh`

安装 asdf,用于管理多个运行时版本。

### `install-auth0.sh`

安装 Auth0 CLI。

### `install-aws-config.sh`

配置 AWS 凭据和设置。

### `install-aws-local.sh`

安装用于本地 AWS 开发的工具。

### `install-bash-completion.sh`

安装 bash 补全。

### `install-bazel.sh`

安装 Bazel 构建工具。

### `install-bcm43228.sh`

安装 BCM43228 Wi-Fi 驱动程序。

### `install-benchmark.sh`

安装基准测试工具。

### `install-chezmoi.sh`

安装 chezmoi,用于 dotfile 管理。

### `install-choco.ps1`

(Windows)安装 Chocolatey 包管理器。

### `install-comfyui.sh`

安装 ComfyUI 及其模型。

### `install-conda.sh`

安装 Miniconda 或 Anaconda。

### `install-cssh.sh`

安装 ClusterSSH。

### `install-deluge.sh`

安装 Deluge BitTorrent 客户端。

### `install-dev-repos.sh`

安装标准的辅助开发仓库。

### `install-divvy.sh`

安装 Divvy,一款 macOS 窗口管理器。

### `install-docker-alternative.sh`

安装 Docker 的替代品,如 Podman、Lima 和 Colima。

### `install-docker-for-mac.sh`

安装 Docker for Mac。

### `install-docker.sh`

安装 Docker、Docker Machine 和 Docker Compose。
在 macOS 上仅使用 Homebrew cask `docker-desktop`(无 dmg 回退)。

### `install-dorothy.sh`

安装 Dorothy,一款 dotfile 管理器。

### `install-dropbox.sh`

安装 Dropbox。

### `install-dwa182.sh`

安装 D-Link DWA-182 Wi-Fi 适配器驱动程序。

### `install-ecryptfs.sh`

安装并设置 eCryptfs。

### `install-enpass.sh`

安装 Enpass 密码管理器。

### `install-flocker.sh`

安装 Flocker Docker 卷管理器。

### `install-fonts.sh`

安装各种字体。

### `install-gazebo.sh`

安装 Gazebo 和 OpenDroneMap。 ### `install-gitter.sh`

安装 Gitter 即时通讯工具。

### `install-google-cloud-sdk.sh`

安装 Google Cloud SDK 及核心组件(`kubectl`、`gke-gcloud-auth-plugin`),提供类似于 AWS CLI 管理 AWS 的 GCP 资源命令行管理能力。可选安装 [GAM](https://github.com/GAM-team/GAM)(Google Workspace Admin Manager),用于从命令行管理 Google Workspace 的用户、组和组织单位。

```bash
# Install Google Cloud SDK only (default)
./install-google-cloud-sdk.sh

# Also install GAM for Google Workspace administration
./install-google-cloud-sdk.sh -g
```

### `install-google-chrome.sh`

安装 Google Chrome 和 Chrome Remote Desktop。

### `install-google-drive.sh`

在 Mac 上安装 Google Drive,在 Linux 上安装 rclone。

### `install-gpg.sh`

安装 GPG 并导出私钥。

### `install-grub.sh`

将 GRUB 配置为启动时不静默。

### `install-hammerspoon.sh`

安装 Hammerspoon 以及各种窗口管理 Spoon。

### `install-hfs.sh`

安装用于在 Linux 上挂载 HFS+ 驱动器的工具。

### `install-hugin.sh`

在 Mac 上安装 Hugin 全景拼接器及其依赖项。

### `install-iam-key-daemon.sh`

安装一个守护进程,用于将 AWS IAM 密钥同步到 Linux 机器。

### `install-intel-opencl.sh`

安装 Intel OpenCL SRB 5 软件包。

### `install-intel-realsense.sh`

在 Mac 上安装 Intel RealSense SDK。

### `install-iterm2.sh`

安装 iTerm2、动态配置文件和 shell 集成。

### `install-java.sh`

安装 Java SDK,并支持 jenv 或 asdf。

### `install-jenv.sh`

安装 jenv,用于管理 Java 环境。

### `install-jupyter.sh`

安装 JupyterLab 及许多实用扩展。 ### `install-lint.sh`

安装适用于各种编程语言的一套 linter。

### `install-mac-wireless.sh`

用于在 macOS 上管理无线网络的实用工具。

### `install-machines.sh`

(已弃用)为测试和部署机器安装并配置账户。

### `install-menumeters.sh`

在 macOS 上安装 MenuMeters,用于系统监控。

### `install-minikube.sh`

安装 Minikube,用于运行本地 Kubernetes 集群。

### `install-ml.sh`

拉取各种机器学习框架的 Docker 镜像。

### `install-models.sh`

安装并管理 Ollama 的 AI 模型。

### `install-mongodb.sh`

安装 MongoDB 社区版。

### `install-node.sh`

安装 Node.js 及相关工具。

### `install-nvidia-docker.sh`

安装 nvidia-docker,以在 Docker 容器中启用 GPU 支持。

### `install-nvidia.sh`

安装专有的 NVIDIA 显卡驱动程序。

### `install-nvim.sh`

安装 Neovim 及其配置。

### `install-nvm.sh`

安装 Node Version Manager (nvm)。 ### `install-packages.sh`

一个用于安装软件包的通用脚本。

### `install-pia.sh`

安装 Private Internet Access VPN 客户端。
在 macOS 上仅使用 Homebrew cask `private-internet-access`(无 dmg 回退)。

### `install-post-macos-upgrade.sh`

在 macOS 大版本升级后运行的脚本,用于修复 Homebrew。

### `install-qgc.sh`

安装 QGroundControl。

### `install-quicktile.sh`

安装 `quicktile`,一款适用于 XFCE 的平铺窗口管理器。

### `install-rkt.sh`

安装 `rkt`,来自 CoreOS 的容器运行时。

### `install-rpi-os.sh`

将 Raspberry Pi OS 映像写入 SD 卡。

### `install-rstudio.sh`

安装 R 和 RStudio。

### `install-ruby.sh`

安装 Ruby。

### `install-rust.sh`

安装 Rust 编程语言。

### `install-samba.sh`

安装并配置 Samba。

### `install-scoop.ps1`

(Windows)安装 Scoop 包管理器。

### `install-shiftit.sh`

安装 ShiftIt,一款 macOS 窗口管理器。

### `install-sound.sh`

安装 SystemEQ,一款免费开源的系统级参量均衡器(取代 SoundSource);在 14.4 之前的 macOS 上还会添加 BlackHole。

### `install-sphinx.sh`

安装 Sphinx 及其扩展。 ### `install-ssh-keys.sh`

从加密来源安装 SSH 密钥。

### `install-ssh.ps1`

(Windows)安装并配置 OpenSSH。

### `install-ssh.sh`

安装 OpenSSH 和 SSH 服务器。

### `install-sshfs.sh`

安装 `sshfs`,用于通过 SSH 挂载远程文件系统。

### `install-ssmtp.sh`

安装并配置 `ssmtp`,用于发送电子邮件。

### `install-stylelint.sh`

安装 `stylelint`,用于对 CSS 和 PostCSS 进行 lint 检查。

### `install-sublime.sh`

安装 Sublime Text 及推荐的软件包。

### `install-tailscale.sh`

安装 Tailscale,一款零配置 VPN。

### `install-tensorflow.sh`

安装 TensorFlow。

### `install-thefuck.sh`

安装 `thefuck`,一款命令行错误纠正工具。

### `install-tlp.sh`

安装 TLP,用于笔记本电脑电源管理。

### `install-travis.sh`

安装 Travis CI 命令行工具。

### `install-typescript.sh`

安装 TypeScript。

### `install-ufw.sh`

安装并配置 UFW(Uncomplicated Firewall)。

### `install-vagrant.sh`

安装 Vagrant 和 VirtualBox。

### `install-veracrypt.sh`

安装 VeraCrypt 磁盘加密软件。已弃用:请改用 1Password。仅作为可选启用的遗留方案保留。

### `install-vim.py`

一个用于安装自定义 Vim 配置的 Python 脚本。

### `install-vpn.sh`

安装 NordVPN、NordLocker 和 NordPass(默认)。Proton 应用已弃用,仅在使用 `-p` 时安装。

### `install-vscode.sh`

安装 Visual Studio Code 及一系列扩展。

### `install-yubikey.sh`

安装 YubiKey Manager 和 Authenticator 应用程序。

### `install-zfs-quotas.sh`

为用户和数据集配置 ZFS 配额。

### `install-zotero.sh`

安装 Zotero 文献管理器。

### `migrate-python-pin.sh`

将仓库迁移到仅支持 Python 3.13 的标准(`r-cto-dev195-tool-versions`):`.tool-versions`、带 `python-version-file` 的 `setup-python`、不使用 Python 矩阵、不使用 `lfs: true`,以及 `.pre-commit-config.yaml` 中的 `python3.13`。默认为试运行;使用 `-y` 实际应用。参见 [docs/migrate-python-pin.md](docs/migrate-python-pin.md)。

### `remove-homebrew-ci.sh`

将 Homebrew 从仓库的 GitHub Actions 工作流中移除:删除 `setup-homebrew`,将 `brew install hadolint` 替换为固定版本、经 sha256 校验的发布包下载,并将 `brew install shellcheck` 替换为简单的 `shellcheck --version`。默认为试运行;使用 `-y` 实际应用。参见 [docs/remove-homebrew-ci.md](docs/remove-homebrew-ci.md)。

### `bump-submodule-pointers.sh`

将总括仓库(如 `tne-ai/src`)中已漂移的子模块指针移动到每个子模块的 `origin/main`。按深度优先遍历链条(叶子、父级、总括仓库),因此 `rich` 中的变更也会同时更新 `user` 和 `src`。会打印它将要更新的提交日志。默认为试运行;使用 `-y` 会从临时 worktree 推送一个 `chore/bump-submodule-pointers-*` 分支,并打开一个不带 AI 署名的 PR。它从不合并:请使用 `cto-dev11-merge-pr.sh`。嵌套仓库的 PR 必须先于总括仓库的 PR 合并。参见 [docs/bump-submodule-pointers.md](docs/bump-submodule-pointers.md)。

### `pin-tool-versions-ci.sh`

在 `.tool-versions` 中固定 shellcheck、bats 和 markdownlint-cli 的版本,并将 GitHub Actions 工作流中它们的 apt/npm 安装替换为一个固定 SHA 的 `jdx/mise-action` 步骤,使 CI 和笔记本电脑运行相同的版本。与其他软件包混合安装的工具会发出警告并保持不变;macOS 工作流会被跳过。默认为试运行;使用 `-y` 实际应用。在“Install hadolint and shellcheck”步骤上与 `remove-homebrew-ci.sh` 有重叠:请先运行那一个。参见 [docs/pin-tool-versions-ci.md](docs/pin-tool-versions-ci.md)。

### `sync-model.sh`

整合后的模型同步入口——取代旧的 `litellm-sync.sh`、`sync-lms.sh`、`sync-lls.sh` 和 `install-lmstudio-model.sh`。它一次性完成:

- **云端同步:** 查询实时提供商 API(兼容 OpenAI、兼容 Anthropic、Gemini,以及 `api-keys.yaml` 中任何设置了 `discover_all: true` 的提供商),解析每个提供商的模型层级(模式匹配 → LLM 评判 → 带版本的默认值),并将结果更新插入到 `~/.config/litellm/config.yaml`。
- **本地同步:** 将已下载的 LM Studio(`lms/*`)和 llama-server(`lls/*`)模型注册到同一配置中,并带有按大小排序的回退链;并且(除非传入 `-n`)使用分层目录下载新的本地模型权重,下载前会通过 `lms load --estimate-only` 进行硬件适配检查。

由 `start-ai.sh` 自动调用(带 `-n`,因此每次启动栈时只刷新模型名称——不下载),也由 `install-ai.sh` 调用(不带 `-n`,因此首次安装时也会拉取本地模型权重)。`install-litellm.sh` 也会间接引用它,后者会读取 `sync-model.sh` 每次运行时写入的 `model-cache.env` 文件,以便让它自己硬编码的模型名称回退值保持最新。

主要标志:

- `-L` — 仅本地:跳过云端同步,只运行 LM Studio/llama-server 同步。
- `-n` — 不下载:仅注册已下载的本地模型(默认会下载权重)。
- `-l` — 列表模式:打印可用/已配置的模型,而不更改配置。
- `-f` — 强制:绕过 7 天的云提供商缓存。
- `-0` 至 `-5` — 按大小包含本地模型层级(xsmall..mega);`-a` 切换按系统内存自动选择层级(默认开启)。

```bash
# Refresh cloud + local model names only, no local downloads (what start-ai.sh runs)
./sync-model.sh -n

# Local-only: sync/register LM Studio + llama-server models, download weights for
# whatever tiers fit this machine's memory
./sync-model.sh -L

# See what would be synced without changing litellm's config.yaml
./sync-model.sh -l
```

## Claude Code GitHub Actions 集成

本仓库已与 Claude Code 集成,这是一个可以协助处理 GitHub issue 和 pull request 的 AI 助手。Claude 可以响应提及、审查代码,并直接在你的仓库中实现更改。

### 如何使用 Claude Actions

#### 1. @claude 提及

你可以在以下位置提及 `@claude`:

- Issue 评论
- Pull request 评论
- 创建新 issue 时的 issue 正文
- Pull request 审查评论

示例:

```text
@claude Can you help me fix the installation script for Docker?
```

#### 2. 自动 Pull Request 审查

Claude 会在 pull request 被打开或更新时自动审查。审查重点包括:

- 代码质量和最佳实践
- 潜在的 bug 或安全问题
- 改进建议
- 与现有代码库的一致性

#### 3. 自动 Issue 分流

创建新 issue 时,Claude 可以通过以下方式协助分流:

- 分析 issue 描述
- 建议标签或优先级
- 提供初步回复或澄清
- 识别相关 issue 或文档

#### 4. 安全审查触发器

Claude 会对以下内容提供增强的安全审查:

- Shell 脚本(`.sh` 文件)
- 包含机密或凭据的文件
- `.env` 文件和环境配置
- 任何具有潜在安全影响的文件

#### 5. 将 claude-code[bot] 分配给 Issue

你可以将 `claude-code[bot]` 用户分配给 issue,让 Claude 来处理它们。这适用于:

- Bug 修复
- 文档更新
- 代码重构
- 功能实现

将 Claude 分配给 issue 的方法:

1. 打开该 issue
2. 点击侧边栏中的“Assignees”
3. 搜索并选择“claude-code[bot]”

### 快速参考表

| 触发条件                | 动作                | 示例                                     |
| ----------------------- | ------------------- | ---------------------------------------- |
| issue/PR 中的 `@claude` | Claude 响应该提及   | `@claude Can you explain this function?` |
| 打开新 PR               | 自动代码审查        | Claude 自动审查更改                      |
| 创建新 issue            | 自动分流            | Claude 进行分析并可能建议标签            |
| 修改 Shell 脚本         | 安全审查            | 对 `.sh` 文件进行增强审查                |
| 更改 `.env` 文件        | 安全警报            | Claude 检查是否泄露机密                  |
| 分配 claude-code[bot]   | Claude 处理该 issue | 分配机器人来实现更改                     |

### 工作流配置

Claude Actions 通过 `.github/workflows/` 中的 GitHub Actions 工作流进行配置:

- `claude.yml` - 处理 @claude 提及和分配的主工作流

这些工作流使用官方的 `anthropics/claude-code-action`,并要求在你的仓库设置中配置 `ANTHROPIC_API_KEY` 机密。

## 服务仅通过 `compass.sh` 启动

登录时不会向 launchd 或 `brew services` 注册任何 tne 服务。`compass.sh` 会导出 `TNE_SERVICES=1`,并按需启动 mlflow、litellm、postgres、redis 等服务(使用 `brew services run`,它不会启用登录自动启动)。tne-plugins 的 SessionStart 钩子仅在设置了 `TNE_SERVICES=1` 时才启动服务。
