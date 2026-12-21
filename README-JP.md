# インフラストラクチャ・バイナリ・ユーティリティコマンド

[English](README.md) | [日本語](README-JP.md) | [中文](README-ZH.md) | [Español](README-ES.md) | [हिन्दी](README-HI.md)

このリポジトリには、開発環境のインストールと管理を行うための便利なスクリプト集が
含まれています。

## 概要

これらのスクリプトは主に macOS と Linux (Ubuntu) 向けに設計されており、さまざまな
ツール、アプリケーション、システム設定のセットアップを支援します。実験的な
ものであり、活発に開発が続けられています。

## ドキュメント

各スクリプトの目的、使い方、パラメータなど、すべてのスクリプトの詳細については、
次の包括的なガイドを参照してください。

**[>> スクリプトとツールのドキュメント (PROMPT.md)](PROMPT.md)**

## インストール

`bin/` は**開発者環境**であり、ランタイムプラットフォームを所有する
`tne-plugins` の下流に位置します。まずプラットフォームをインストールしてください。

### ステップ 1 — プラットフォーム (事前のツールチェーンは不要)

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

### ステップ 2 — 開発者環境 (このリポジトリ)

tne-plugins をインストールしたら、`pre-install.sh` が上記の 2 つのステップに加えて
src モノレポのクローンまで自動化します。すでにチェックアウト済みの場合は、
`install.sh` を直接実行してください。

```bash
bash pre-install.sh    # Homebrew + claude + plugin install + bootstrap (bare Mac)
bash install.sh        # 1Password, chezmoi dotfiles, zsh, git tools, SSH config
```

`install.sh` は**開発専用**です。tne-plugins がインストール済みで、
`p-cio-install0-bootstrap` が実行済みであることを前提としています。プラットフォーム
自体には不要なツールを追加します。

### 何がどこにあるか

| レイヤー         | 場所                    | 内容                                                             |
| ---------------- | ----------------------- | ---------------------------------------------------------------- |
| プラットフォーム | `tne-plugins`           | ランタイム依存関係、AI スタック、LaunchAgent、サービススクリプト |
| 開発者環境       | `bin/` (このリポジトリ) | 1Password、chezmoi、zsh、git ツール、インストールスクリプト      |
| ライブラリ       | `lib/`                  | bin/ のスクリプトが使用する共有 bash/make ライブラリ             |

詳細な規則については、tne-plugins の `r-cio-install90-dep-layers` を参照してください。

### 特定のインストーラーを探す

```bash
grep -i "docker" install-*.sh
```

## 環境管理

- **バージョン管理:** `asdf` を使用して、`.tool-versions` ファイル経由でツール
  (Node、Python など) のバージョンを管理します。
- **ディレクトリ単位の環境:** `.envrc` ファイルを使ってディレクトリごとに環境変数を
  管理するには、`direnv` の利用を推奨します。1Password からシークレットを読み込んだり、
  Python 仮想環境を有効化したりする用途に最適です。

## パッケージのカスタマイズ

インストールスクリプトは、パッケージ配列 (`PACKAGE`、`PYTHON_PACKAGE`、
`NODE_PACKAGE` など) に `+=` 追加演算子を使用します。つまり、スクリプトを実行する前に
配列を設定することで、追加のパッケージを注入できます。

```bash
# Install markdown tools plus an extra brew package
PACKAGE=(my-extra-tool) ./install-markdown.sh

# Add extra Python packages alongside the script defaults
PYTHON_PACKAGE=(my-py-tool) ./install-markdown.sh
```

スクリプト自身のパッケージは、指定したものの後ろに追加されるため、追加分とスクリプト
既定のパッケージの両方が 1 回の実行でインストールされます。

## 既知のインストール上の注意点

### uv と macOS の TCC プライバシープロンプト

`uv` は `brew install uv` でインストールされます (システム全体で、すべてのユーザーと
LaunchAgent から利用可能)。

**TCC プロンプトの問題:** `brew install uv` は、バイナリをバージョン付きの Cellar パス
(例: `/opt/homebrew/Cellar/uv/0.11.23/bin/uv`) に配置します。macOS の TCC は、プライバシー
許可を**解決済みのバイナリパスそのもの**に紐付けます。`brew upgrade uv` のたびに新しい
Cellar ディレクトリが作られるため、TCC は未許可の新しいバイナリと見なし、LaunchAgent
からのログイン時に _「uv が他の App のデータにアクセスしようとしています」_ と
再度確認を求めます。

**解決策 — `uv-tcc-grant.sh`:** 安定した Homebrew keg のシンボリックリンク
(`/opt/homebrew/bin/uv`。アップグレードしても変わらない) と、現在解決済みの Cellar パス
(TCC のチェック時にシンボリックリンクを解決する macOS バージョンに対応) の両方に TCC を
許可します。`WatchPath` launchd エージェント (`ai.tne.uv-tcc-grant`) が
`/opt/homebrew/Cellar/uv` を監視し、`brew upgrade uv` のたびに自動で許可を再実行する
ため、新しい Cellar パスも常にカバーされます。

インストール後に一度、またはプロンプトが再び表示されたときはいつでも実行してください。

```bash
bash bin/uv-tcc-grant.sh
```

システム設定 → プライバシーとセキュリティ で、ターミナルに**フルディスクアクセス**が
必要です (TCC データベースへの書き込みのために一度だけ必要)。

### 1Password シェル補完 — `[[ -o interactive ]]` ガードが必須

`OMZP::1password` (oh-my-zsh の 1Password プラグイン) は、ロードのたびに、補完ファイルが
すでに存在する場合でも、無条件に `op completion zsh >| _op &|` (バックグラウンドで実行
され、ジョブ管理から切り離される) を実行します。1Password デーモンがロックされている
か応答が遅い場合、そのバックグラウンドジョブは `SN` (スリープ、低優先度) 状態で無期限に
ハングし、回収されません。多数の非対話型ログインシェルが起動される (Claude Code の
Bash ツール、direnv フック、launchd サービス) 長い開発セッションでは、停止した
`op completion zsh` プロセスが何百も蓄積します。

`install-1password.sh` は次のガードを `~/.zshrc` に書き込みます。

```zsh
[[ -o interactive ]] && zinit snippet OMZP::1password
```

これにより、ユーザーがすでに 1Password のロックを解除している、本当の対話型シェル
(iTerm のタブ、VS Code のターミナル) でのみプラグインがロードされます。非対話型の
ログインシェル (`zsh -lc`、`bash -lc`) では完全にスキップされます。

**`install-zsh.sh` はこのブロックを書き込みません。** 理由とコードを一箇所にまとめる
ため、このブロックは `install-1password.sh` が単独で管理します。

停止したプロセスが蓄積した場合は、次のコマンドで終了させます。

```bash
pkill -f 'op completion zsh'
```

## シークレット管理

シークレットを「保存状態 (at rest)」で保管しないことを強く推奨します。1Password
(`install-1password.sh`) を使用してください。従来の Veracrypt と `stow` のフレームワークは
非推奨であり、既定では無効です。オプトインのレガシーとしてのみ残されています。詳細は
[`install-secrets.sh`](./install-secrets.sh) および [`PROMPT.md`](./PROMPT.md) のドキュメントを
参照してください。

### `add-user.sh`

ローカルマシンに新しいユーザーを追加し、UID、グループ、パスワード、SSH 鍵を設定します。

### `change-string.sh`

1 つ以上のファイル内の文字列を一括で検索・置換するユーティリティです。

### `change-user.sh`

ユーザーファイルで指定された値に合わせて、ユーザーの UID と GID を変更します。

### `checkaws.py`

環境内の AWS 認証情報を確認・検証する Python スクリプトです。

### `claude-clean.sh`

孤立した Claude Code プロセス (リークした node、bash、ゾンビプロセス) をクリーン
アップします。フラグなしの場合は、孤立プロセスとゾンビのみを終了します。Claude 関連の
すべてのプロセスを強制終了するには `-f`、ドライランには `-n`、SIGKILL には `-9` を
使用します。

### `cleanup-brew.sh`

macOS で Homebrew パッケージをクリーンアップするスクリプトです。

### `compass-arena-all-models.sh`

`compass.sh` で起動したプロキシ経由で `litellm` が現在報告するすべてのモデルに
ラウンドトリップを行い、それぞれを pass/skip/fail に分類して、JSON サマリーを出力
します (`--base-url`、`--output`、`--min-pass-rate` フラグ。既定値は
`http://127.0.0.1:4000`、標準出力、合格率しきい値 80%)。`arena-exclusions.yaml` に一致する
モデル (例: 画像専用のモデルや、chat-completions の仕様に対応しないローカル推論モデル)
はスキップし、401/429 または「no credentials configured」というレスポンスボディは
fail ではなく skip として分類するため、1 つのプロバイダーキーが欠けていても実行全体が
失敗になりません。環境に `LITELLM_MASTER_KEY` が必要です。それ自体も `op run` の下で
起動された `compass.sh` 起動のプロキシに対して、
`op run --env-file ~/.config/tne/op-secrets.env -- compass-arena-all-models.sh` で実行して
ください (下記の `compass.sh` を参照 — シークレットなしで既に動作している litellm
プロセスは再起動も再注入もされず、その背後のすべてのモデルが「no credentials
configured」と報告します)。`tests/compass.bats` (e2e-full ティア) およびスタンドアロンで
使用されます。

2026-10-24 時点で、設定済みの全モデルリスト (81 件) に対する結果は、44 件が pass、
20 件が skip (認証情報がない、または非対応の仕様のローカル/画像/オムニモデル)、17 件が
fail で、合格率は 72% と、既定のしきい値 80% をわずかに下回っています。残りの失敗は
システム全体の問題ではなくプロバイダーごとの問題です。OpenRouter の `or-*` モデル 4 件と
`nemotron-*` モデル 3 件は 401 を返し (OpenRouter キーが古い、またはローテーション
済み)、OpenAI の `gpt-5.4*`/`gpt-5.3-codex-spark`/`routellm` エントリ 4 件は 400 を返し
(リクエスト形式またはモデル ID の不一致)、`gpt-6-*` エントリ 4 件と
`gemini-robotics-er-1.6-preview` は 404 を返し (上流のモデル ID が非推奨または名称変更)、
`gemini-nano-banana-2.1` は 500 を返します。いずれも `compass.sh`/litellm のインフラ上の
問題を示すものではなく、それぞれ個別のプロバイダーキーまたはモデルカタログのずれの
問題として別途追跡する必要があります。

### `compass.sh`

切り替え可能なバックエンドのランチャー兼ハーネスのエントリポイント (メタハーネス) で、
`litellm` と一般的なモデルバックエンドのインフラ (mlflow、postgres、redis、
cliproxyapi、routellm、lms-server) を管理し、Claude Code などのハーネスが単一のローカル
litellm プロキシ経由でモデルバックエンドを切り替えられるようにします。フラグは
`-H harness` (実行する CLI バイナリ。既定は `claude`) と `-P provider` (プロキシ経由で
ルーティングするモデル/プロバイダー) です。フラグの後、またはリテラルの `--` の後に
あるものはすべて、解決されたハーネスのバイナリにそのまま渡されます。
`--status` はポートごとのヘルステーブルを表示して終了し、`--stop` は compass が所有する
サイドカーを停止します (postgres/redis は起動したままになります)。
フラグも引数もない場合は、スタックを起動/検証して終了します (サービス専用モード。
例: LaunchAgent)。

検証リスト内のすべてのプロバイダーキー
(`LITELLM_MASTER_KEY`、`MOONSHOT_API_KEY`、`MINIMAX_API_KEY`、
`MINIMAX_PLAN_KEY`、`Z_AI_PLAN_KEY`、`ALIBABA_PLAN_KEY`、`DEEPSEEK_API_KEY`、
`OPENROUTER_API_KEY`、`GEMINI_API_KEY`、`SAMBANOVA_API_KEY`、
`CLIPROXYAPI_KEY`、`OPENAI_API_KEY`、`LM_STUDIO_API_TOKEN`) が環境に設定されている
必要があります。標準的な呼び出し方は
`op run --env-file ~/.config/tne/op-secrets.env -- compass.sh` です。litellm は
`if ! port_open "$LITELLM_PORT"` の場合にのみ起動されます。つまり、そのポートで
litellm プロセスがすでに待ち受けている場合 (例: 以前の、異なる方法での起動によるもの)、
`compass.sh` はそれをそのまま実行させ、シークレットを再注入しません。修正された
シークレットを反映するには、`compass.sh --stop` の後に `op run` の下で再起動して
ください。

### `conda-activate.sh`

`restart` conda 環境を有効化するシンプルなスクリプトです。

### `create-agents-authorized-keys.sh`

ユーザーの公開鍵を集約して、エージェントアカウントへのアクセスを許可します。

### `create-prebuild-private.sh`

(Linux) ビルド前のシークレット用に暗号化ディレクトリを作成します。

### `create-private-prebuild.sh`

(macOS) ビルド前スクリプト用に暗号化ディスクイメージを作成します。

### `delete-google-user.sh`

Google Workspace ユーザーを削除し、そのデータをアーカイブします。

### `disk-info.sh`

接続されているストレージデバイスの詳細情報を表示します。

### `disk-wipe.sh`

ディスクを安全に消去します。**細心の注意を払って使用してください。**

### `docker-list-tags.sh`

パブリックレジストリ上の Docker イメージのすべてのタグを一覧表示します。

### `docker-machine-create.sh`

複数のホスト上に Docker Swarm を作成します。

### `dotfiles-backup.sh`

リポジトリからリンクする前に、既存のドットファイルをバックアップします。

### `dotfiles-to-repo.sh`

ドットファイルを `stow` で管理されるリポジトリに移動します。

### `download-acml.sh`

AMD Core Math Library (ACML) をダウンロードします。

### `exif-copy.sh`

画像ファイル間で EXIF メタデータをコピーします。

### `find-broken-symlinks.sh`

壊れたシンボリックリンクを検出して一覧表示します。

### `fix-ssh-permissions.sh`

SSH 鍵やその他の機密ディレクトリのファイルパーミッションを修正します。

### `gcloud-create.sh`

Terraform 用に Google Cloud Platform プロジェクトをセットアップします。

### `gcloud-serviceaccount-create.sh`

Google Cloud のサービスアカウントを作成します。

### `get-ip.sh`

ホストの IP アドレスを取得します。

### `git-create-repo.sh`

GitHub リポジトリを作成し (既定ではプライベート)、delete_branch_on_merge を有効にします。または、その設定を既存のリポジトリに適用します。

### `git-ls-large.sh`

git リポジトリ内の大きなファイルを一覧表示します。

### `git-merge-repos.sh`

ある git リポジトリを別のリポジトリにマージします。

### `git-set-default-branch.sh`

GitHub リポジトリのデフォルトブランチを変更します。

### `git-submodule.sh`

すべての git サブモジュールのワークフローに対する単一のエントリポイント:
`git-submodule.sh <verb>
[flags]`。verb を指定しない場合は `pull` を実行します。以前の
`git-submodule-*.sh` ファイル群 (18 ファイル、うち 8 つはシンボリックリンクのエイリアス) を
置き換えるものです。旧名称から新しい verb への対応は
[移行](#git-submodule-sh-からの移行) を参照してください。

#### Verbs

| Verb      | 内容                                                                                                              |
| --------- | ----------------------------------------------------------------------------------------------------------------- |
| `pull`    | すべてのサブモジュールを init + update し、デフォルトブランチに切り替えて pull (`-S`: 切り替えのみ、`-R`: rebase) |
| `track`   | 各サブモジュールの `.gitmodules` ブランチを、検出したデフォルトブランチに設定                                     |
| `push`    | 日常サイクル: `fix`、`track`、`pull -R`、upstream の rebase + push、親リポジトリのコミット                        |
| `fix`     | サブモジュールを再帰的にスキャンして問題を検出し自動修正 (古いエントリ、URL の欠落、detached HEAD、autodelete)    |
| `reset`   | **破壊的**: 親リポジトリとサブモジュールに対して `git reset --hard` + `git clean -xfd` を実行                     |
| `install` | 各サブモジュールで `make` を使い、lib の Makefile、ワークフロー、pre-commit をインストール                        |
| `hooks`   | 組織所有のサブモジュール全体で pre-commit フックを標準化 (`-o` org、`-f` force)                                   |
| `add`     | 一度限りのセットアップ: upstream リポジトリをフォークしてサブモジュールとして追加し、その後 `track` + `pull`      |
| `rm`      | サブモジュールを削除、またはその origin を変更                                                                    |

`git-submodule.sh <verb> -h` で verb ごとのフラグを表示します。

#### パイプライン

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

#### 共通フラグ

| フラグ | 説明                                  |
| ------ | ------------------------------------- |
| `-h`   | ヘルプを表示                          |
| `-d`   | デバッグモードの切り替え              |
| `-v`   | 詳細出力の切り替え                    |
| `-n`   | ドライラン (コマンドを実行せずに表示) |
| `-l`   | origin リモート名 (既定: `origin`)    |
| `-p`   | リポジトリへのパス (既定: `$PWD`)     |

すべての verb がすべてのフラグを受け付けるわけではありません。verb ごとに `-h` で確認してください。

#### 例

```bash
git-submodule.sh                   # same as: pull
git-submodule.sh pull -R -n        # dry run a rebase sync
git-submodule.sh pull -S           # just switch every submodule to its default branch
git-submodule.sh push              # recursive: fix, track, pull -R, rebase upstream, push, commit parent
git-submodule.sh push -r "bin lib" # explicit mode: listed repos only
git-submodule.sh hooks -o extern -p /path/to/repo
git-submodule.sh add -u richtong   # fork from richtong org
```

すべての verb は `lib-git.sh` の `git_default_branch()` を使ってデフォルトブランチを
検出します。まずキャッシュされた `remote/HEAD` (ネットワーク不要)、次に
`git remote set-head -a`、最後に `main` の順です。

#### `git-submodule-*.sh` からの移行

古い名前は、すべてのシンボリックリンクのエイリアスを含めて、互換用の shim なしで削除されました。

| 旧スクリプト                                              | 新しいコマンド             |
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

ディレクトリを hashdeep ファイルと照合して監査します。

### `hashdeep-create.sh`

一連のファイルまたはディレクトリに対する hashdeep ファイルを作成します。

### `install-1password.sh`

1Password とその CLI をインストールします。

### `install-11template.sh`

11template をインストールします。

### `install-accounts.sh`

ファイルからグループとユーザーを追加します (非推奨)。

### `install-agent.sh`

無人エージェント用の設定をインストールします。

### `install-agents.sh`

各エージェント用に ssh とビルド前スクリプトをコピーします。

### `install-ai.sh`

デスクトップ AI ツールをインストールします。

### `install-android-tools.sh`

Android Studio とプラットフォームツールをインストールします。

### `install-android.sh`

Android Studio をインストールします。

### `install-ansible.sh`

Ansible をインストールします。

### `install-asdf.sh`

複数のランタイムバージョンを管理するための asdf をインストールします。

### `install-auth0.sh`

Auth0 CLI をインストールします。

### `install-aws-config.sh`

AWS の認証情報と設定を構成します。

### `install-aws-local.sh`

ローカルでの AWS 開発用ツールをインストールします。

### `install-bash-completion.sh`

bash 補完をインストールします。

### `install-bazel.sh`

Bazel ビルドツールをインストールします。

### `install-bcm43228.sh`

BCM43228 Wi-Fi ドライバーをインストールします。

### `install-benchmark.sh`

ベンチマークツールをインストールします。

### `install-chezmoi.sh`

ドットファイル管理用の chezmoi をインストールします。

### `install-choco.ps1`

(Windows) Chocolatey パッケージマネージャーをインストールします。

### `install-comfyui.sh`

ComfyUI とそのモデルをインストールします。

### `install-conda.sh`

Miniconda または Anaconda をインストールします。

### `install-cssh.sh`

ClusterSSH をインストールします。

### `install-deluge.sh`

Deluge BitTorrent クライアントをインストールします。

### `install-dev-repos.sh`

標準的な開発支援リポジトリをインストールします。

### `install-divvy.sh`

macOS 用ウィンドウマネージャーの Divvy をインストールします。

### `install-docker-alternative.sh`

Podman、Lima、Colima などの Docker 代替ツールをインストールします。

### `install-docker-for-mac.sh`

Docker for Mac をインストールします。

### `install-docker.sh`

Docker、Docker Machine、Docker Compose をインストールします。
macOS では Homebrew cask `docker-desktop` のみを使用します (dmg へのフォールバックなし)。

### `install-dorothy.sh`

ドットファイルマネージャーの Dorothy をインストールします。

### `install-dropbox.sh`

Dropbox をインストールします。

### `install-dwa182.sh`

D-Link DWA-182 Wi-Fi アダプターのドライバーをインストールします。

### `install-ecryptfs.sh`

eCryptfs をインストールしてセットアップします。

### `install-enpass.sh`

パスワードマネージャーの Enpass をインストールします。

### `install-flocker.sh`

Flocker Docker ボリュームマネージャーをインストールします。

### `install-fonts.sh`

各種フォントをインストールします。

### `install-gazebo.sh`

Gazebo と OpenDroneMap をインストールします。 ### `install-gitter.sh`

インスタントメッセージングツールの Gitter をインストールします。

### `install-google-cloud-sdk.sh`

Google Cloud SDK とコアコンポーネント (`kubectl`、
`gke-gcloud-auth-plugin`) をインストールし、AWS CLI が AWS を管理するのと同様に、
GCP リソースを CLI で管理できるようにします。オプションで
[GAM](https://github.com/GAM-team/GAM) (Google Workspace Admin Manager) もインストールでき、
Google Workspace のユーザー、グループ、組織部門をコマンドラインから管理できます。

```bash
# Install Google Cloud SDK only (default)
./install-google-cloud-sdk.sh

# Also install GAM for Google Workspace administration
./install-google-cloud-sdk.sh -g
```

### `install-google-chrome.sh`

Google Chrome と Chrome リモートデスクトップをインストールします。

### `install-google-drive.sh`

Mac では Google ドライブを、Linux では rclone をインストールします。

### `install-gpg.sh`

GPG をインストールし、秘密鍵をエクスポートします。

### `install-grub.sh`

起動時に GRUB が無音にならないよう設定します。

### `install-hammerspoon.sh`

Hammerspoon と各種ウィンドウ管理用 Spoon をインストールします。

### `install-hfs.sh`

Linux で HFS+ ドライブをマウントするためのツールをインストールします。

### `install-hugin.sh`

Mac に Hugin パノラマスティッチャーとその依存関係をインストールします。

### `install-iam-key-daemon.sh`

AWS IAM キーを Linux マシンに同期するデーモンをインストールします。

### `install-intel-opencl.sh`

Intel OpenCL SRB 5 パッケージをインストールします。

### `install-intel-realsense.sh`

Mac に Intel RealSense SDK をインストールします。

### `install-iterm2.sh`

iTerm2、ダイナミックプロファイル、シェル統合をインストールします。

### `install-java.sh`

jenv または asdf に対応した Java SDK をインストールします。

### `install-jenv.sh`

Java 環境を管理するための jenv をインストールします。

### `install-jupyter.sh`

JupyterLab と多数の便利な拡張機能をインストールします。 ### `install-lint.sh`

さまざまなプログラミング言語向けのリンター一式をインストールします。

### `install-mac-wireless.sh`

macOS 上でワイヤレスネットワークを管理するユーティリティです。

### `install-machines.sh`

(非推奨) テストおよびデプロイ用マシンのアカウントをインストール・設定します。

### `install-menumeters.sh`

macOS のシステム監視用に MenuMeters をインストールします。

### `install-minikube.sh`

ローカルの Kubernetes クラスターを実行するための Minikube をインストールします。

### `install-ml.sh`

機械学習フレームワーク用のさまざまな Docker イメージを取得します。

### `install-models.sh`

Ollama 用の AI モデルをインストール・管理します。

### `install-mongodb.sh`

MongoDB Community Edition をインストールします。

### `install-node.sh`

Node.js と関連ツールをインストールします。

### `install-nvidia-docker.sh`

Docker コンテナで GPU を利用できるようにする nvidia-docker をインストールします。

### `install-nvidia.sh`

NVIDIA のプロプライエタリなグラフィックスドライバーをインストールします。

### `install-nvim.sh`

Neovim とその設定をインストールします。

### `install-nvm.sh`

Node Version Manager (nvm) をインストールします。 ### `install-packages.sh`

パッケージをインストールする汎用スクリプトです。

### `install-pia.sh`

Private Internet Access VPN クライアントをインストールします。
macOS では Homebrew cask `private-internet-access` のみを使用します (dmg へのフォールバックなし)。

### `install-post-macos-upgrade.sh`

macOS のメジャーアップグレード後に Homebrew を修復するために実行するスクリプトです。

### `install-qgc.sh`

QGroundControl をインストールします。

### `install-quicktile.sh`

XFCE 用のタイリングウィンドウマネージャー `quicktile` をインストールします。

### `install-rkt.sh`

CoreOS のコンテナランタイム `rkt` をインストールします。

### `install-rpi-os.sh`

Raspberry Pi OS のイメージを SD カードに書き込みます。

### `install-rstudio.sh`

R と RStudio をインストールします。

### `install-ruby.sh`

Ruby をインストールします。

### `install-rust.sh`

Rust プログラミング言語をインストールします。

### `install-samba.sh`

Samba をインストールして設定します。

### `install-scoop.ps1`

(Windows) Scoop パッケージマネージャーをインストールします。

### `install-shiftit.sh`

macOS 用ウィンドウマネージャーの ShiftIt をインストールします。

### `install-sound.sh`

無料のオープンソースのシステム全体向けパラメトリック EQ である SystemEQ をインストールします (SoundSource の代替)。macOS 14.4 より前では BlackHole を追加します。

### `install-sphinx.sh`

Sphinx とその拡張機能をインストールします。 ### `install-ssh-keys.sh`

暗号化されたソースから SSH 鍵をインストールします。

### `install-ssh.ps1`

(Windows) OpenSSH をインストールして設定します。

### `install-ssh.sh`

OpenSSH と SSH サーバーをインストールします。

### `install-sshfs.sh`

SSH 経由でリモートファイルシステムをマウントするための `sshfs` をインストールします。

### `install-ssmtp.sh`

メール送信用の `ssmtp` をインストールして設定します。

### `install-stylelint.sh`

CSS と PostCSS をリントするための `stylelint` をインストールします。

### `install-sublime.sh`

Sublime Text と推奨パッケージをインストールします。

### `install-tailscale.sh`

設定不要の VPN である Tailscale をインストールします。

### `install-tensorflow.sh`

TensorFlow をインストールします。

### `install-thefuck.sh`

コマンドラインのエラー訂正ツール `thefuck` をインストールします。

### `install-tlp.sh`

ノート PC の電源管理用に TLP をインストールします。

### `install-travis.sh`

Travis CI のコマンドラインツールをインストールします。

### `install-typescript.sh`

TypeScript をインストールします。

### `install-ufw.sh`

UFW (Uncomplicated Firewall) をインストールして設定します。

### `install-vagrant.sh`

Vagrant と VirtualBox をインストールします。

### `install-veracrypt.sh`

VeraCrypt ディスク暗号化ソフトウェアをインストールします。非推奨: 代わりに 1Password を
使用してください。オプトインのレガシーとして残されています。

### `install-vim.py`

カスタマイズされた Vim 設定をインストールする Python スクリプトです。

### `install-vpn.sh`

NordVPN、NordLocker、NordPass をインストールします (既定)。Proton のアプリは非推奨であり、`-p` を指定した場合にのみインストールされます。

### `install-vscode.sh`

Visual Studio Code と拡張機能のリストをインストールします。

### `install-yubikey.sh`

YubiKey Manager と Authenticator アプリケーションをインストールします。

### `install-zfs-quotas.sh`

ユーザーとデータセットの ZFS クォータを設定します。

### `install-zotero.sh`

文献管理ソフトの Zotero をインストールします。

### `migrate-python-pin.sh`

リポジトリを Python 3.13 専用の標準 (`r-cto-dev195-tool-versions`) に移行します。
`.tool-versions`、`python-version-file` を使った `setup-python`、Python マトリクスの廃止、
`lfs: true` の廃止、そして `.pre-commit-config.yaml` での `python3.13` です。既定ではドライラン
で、`-y` で適用します。[docs/migrate-python-pin.md](docs/migrate-python-pin.md) を参照してください。

### `remove-homebrew-ci.sh`

リポジトリの GitHub Actions ワークフローから Homebrew を取り除きます。`setup-homebrew` を削除し、`brew install hadolint` を固定バージョンかつ sha256 検証済みのリリースダウンロードに、`brew install shellcheck` を単純な `shellcheck --version` に置き換えます。既定ではドライランで、`-y` で適用します。[docs/remove-homebrew-ci.md](docs/remove-homebrew-ci.md) を参照してください。

### `bump-submodule-pointers.sh`

アンブレラリポジトリ (`tne-ai/src` など) 内でずれたサブモジュールのポインターを、各サブモジュールの `origin/main` に移動します。チェーンを深さ優先 (リーフ、親、アンブレラ) でたどるため、`rich` での変更は `user` と `src` も更新します。更新対象となるコミットログを表示します。既定ではドライランで、`-y` を指定すると一時的なワークツリーから `chore/bump-submodule-pointers-*` ブランチを 1 つ push し、AI の帰属表記なしで PR を 1 つ作成します。マージは行いません。`cto-dev11-merge-pr.sh` を使用してください。ネストされたリポジトリの PR は、アンブレラの PR より先にマージする必要があります。[docs/bump-submodule-pointers.md](docs/bump-submodule-pointers.md) を参照してください。

### `pin-tool-versions-ci.sh`

`.tool-versions` で shellcheck、bats、markdownlint-cli を固定し、GitHub Actions ワークフロー内のそれらの apt/npm によるインストールを、SHA 固定された 1 つの `jdx/mise-action` ステップに置き換えます。これにより、CI とノート PC で同じバージョンが動作します。他のパッケージと混在しているツールは警告のうえそのままにし、macOS のワークフローはスキップします。既定ではドライランで、`-y` で適用します。「Install hadolint and shellcheck」ステップで `remove-homebrew-ci.sh` と重複するため、そちらを先に実行してください。[docs/pin-tool-versions-ci.md](docs/pin-tool-versions-ci.md) を参照してください。

### `sync-model.sh`

統合されたモデル同期のエントリポイントで、従来の `litellm-sync.sh`、
`sync-lms.sh`、`sync-lls.sh`、`install-lmstudio-model.sh` を置き換えます。1 回の実行で
次を行います。

- **クラウド同期:** ライブのプロバイダー API (OpenAI 互換、Anthropic 互換、
  Gemini、および `api-keys.yaml` で `discover_all: true` が指定された任意のプロバイダー)
  に問い合わせ、各プロバイダーのモデルティアを解決し (パターンマッチ → LLM ジャッジ →
  バージョン付きデフォルト)、結果を `~/.config/litellm/config.yaml` にアップサートします。
- **ローカル同期:** ダウンロード済みの LM Studio (`lms/*`) と
  llama-server (`lls/*`) のモデルを、サイズ順のフォールバックチェーンとともに同じ設定に
  登録し、(`-n` が渡されない限り) `lms load --estimate-only` によるハードウェア適合
  チェックで制御された段階的なカタログを使って、新しいローカルモデルの重みを
  ダウンロードします。

`start-ai.sh` (`-n` 付きで呼び出されるため、スタックの起動のたびにダウンロードは
行わずモデル名のみを更新) と `install-ai.sh` (`-n` なしのため、初回インストール時には
ローカルモデルの重みも取得) から自動的に呼び出されます。また、`install-litellm.sh` からも
間接的に source されます。`install-litellm.sh` は、`sync-model.sh` が毎回書き込む
`model-cache.env` ファイルを読み込み、自身にハードコードされたモデル名のフォールバックを
最新に保ちます。

主なフラグ:

- `-L` — ローカル専用: クラウド同期をスキップし、LM Studio/llama-server の同期のみ実行します。
- `-n` — ダウンロードなし: ダウンロード済みのローカルモデルのみを登録します (重みは
  既定でダウンロードされます)。
- `-l` — 一覧モード: 設定を変更せずに、利用可能/設定済みのモデルを表示します。
- `-f` — 強制: 7 日間のクラウドプロバイダーキャッシュを無視します。
- `-0` から `-5` — サイズ別のローカルモデルティアを含めます (xsmall..mega)。`-a` は
  システムメモリに基づく自動ティア選択を切り替えます (既定で有効)。

```bash
# Refresh cloud + local model names only, no local downloads (what start-ai.sh runs)
./sync-model.sh -n

# Local-only: sync/register LM Studio + llama-server models, download weights for
# whatever tiers fit this machine's memory
./sync-model.sh -L

# See what would be synced without changing litellm's config.yaml
./sync-model.sh -l
```

## Claude Code GitHub Actions 連携

このリポジトリは、GitHub の issue やプルリクエストを支援できる AI アシスタントである
Claude Code と連携しています。Claude はメンションに応答し、コードをレビューし、リポジトリに直接変更を実装できます。

### Claude Actions の使い方

#### 1. @claude メンション

次の場所で `@claude` をメンションできます。

- Issue のコメント
- プルリクエストのコメント
- 新しい issue を作成するときの issue 本文
- プルリクエストのレビューコメント

例:

```text
@claude Can you help me fix the installation script for Docker?
```

#### 2. プルリクエストの自動レビュー

Claude は、プルリクエストが開かれたとき、または更新されたときに自動的にレビューします。レビューは次の点に重点を置きます。

- コード品質とベストプラクティス
- 潜在的なバグやセキュリティ上の問題
- 改善の提案
- 既存のコードベースとの一貫性

#### 3. Issue の自動トリアージ

新しい issue が作成されると、Claude は次の方法でトリアージを支援できます。

- issue の説明を分析する
- ラベルや優先度を提案する
- 初期の返信や確認事項を提供する
- 関連する issue やドキュメントを特定する

#### 4. セキュリティレビューのトリガー

Claude は、次の対象に対して強化されたセキュリティレビューを提供します。

- シェルスクリプト (`.sh` ファイル)
- シークレットや認証情報を含むファイル
- `.env` ファイルと環境設定
- セキュリティ上の影響がありうるその他のファイル

#### 5. claude-code[bot] を Issue に割り当てる

`claude-code[bot]` ユーザーを issue に割り当てて、Claude に作業させることができます。これは次の用途に便利です。

- バグ修正
- ドキュメントの更新
- コードのリファクタリング
- 機能の実装

Claude を issue に割り当てるには:

1. issue を開く
2. サイドバーの「Assignees」をクリックする
3. 「claude-code[bot]」を検索して選択する

### クイックリファレンス表

| トリガー                     | アクション                 | 例                                          |
| ---------------------------- | -------------------------- | ------------------------------------------- |
| issue/PR 内の `@claude`      | Claude がメンションに応答  | `@claude Can you explain this function?`    |
| 新しい PR が開かれた         | 自動コードレビュー         | Claude が変更を自動的にレビュー             |
| 新しい issue が作成された    | 自動トリアージ             | Claude が分析し、ラベルを提案することがある |
| シェルスクリプトが変更された | セキュリティレビュー       | `.sh` ファイルに対する強化レビュー          |
| `.env` ファイルが変更された  | セキュリティアラート       | Claude が漏洩したシークレットがないか確認   |
| claude-code[bot] を割り当て  | Claude が issue に取り組む | ボットを割り当てて変更を実装させる          |

### ワークフローの設定

Claude Actions は、`.github/workflows/` 内の GitHub Actions ワークフローで設定されます。

- `claude.yml` - @claude メンションと割り当て用のメインワークフロー

これらのワークフローは公式の `anthropics/claude-code-action` を使用し、リポジトリ設定で `ANTHROPIC_API_KEY` シークレットを構成する必要があります。

## サービスは `compass.sh` 経由でのみ起動

tne のサービスは、ログイン時に launchd や `brew services` に登録されません。`compass.sh` が
`TNE_SERVICES=1` をエクスポートし、必要に応じて mlflow、litellm、postgres、redis などを
起動します (`brew services run` を使用。ログイン時の自動起動は有効になりません)。tne-plugins の
SessionStart フックは、`TNE_SERVICES=1` が設定されている場合にのみサービスを起動します。
