# 第2章　run_ スクリプトと適用の順序

[目次](../README.md#章一覧)

確認日：**2026-12-08**。jack06215/dotfiles のコミット [`346c3e0`](https://github.com/jack06215/dotfiles/tree/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc) と chezmoi 2.74.2 を対象にします。コマンドの出力は WSL2（Ubuntu 24.04）で取得しました。macOS、Termux、Windows での結果は、その OS の値でテンプレートを展開して求めています。

**この章のキーポイント**

- `chezmoi apply` は、`before_` のスクリプト、ファイルと `before_` も `after_` も付かないスクリプト、`after_` のスクリプトの順に進みます。それぞれの中は、配置先の名前の順です。
- `run_once_` は、同じ本文で成功したことがあれば動きません。`run_onchange_` は、名前ごとに前回成功した本文と比べて、違えば動きます。`once_` も `onchange_` も付かない `run_`（以下、接頭辞のない `run_`）は、毎回動きます。
- chezmoi が比べるのは、展開後の本文だけです。ほかのファイルやツールが変わったときに動かすには、そのハッシュやパスを本文のコメントに埋め込みます。
- 展開後の本文が空か空白だけのスクリプトは、実行されません。このリポジトリは、シバン（`#!` の行）より前の `if` で、使わない OS では本文を空にします。
- スクリプトが失敗するか、展開に失敗すると、`chezmoi apply` はそこで止まります。記録されるのは成功だけなので、失敗したスクリプトは次の適用でもう一度動きます。

**目次**

- [1. 概要：run_ スクリプトとは何か、なぜ必要か](#ch02-overview)
- [2. 基本：順序、記録、本文](#ch02-basics)
- [3. 詳細：記録の中身、インタープリター、外部のリポジトリ](#ch02-details)
- [4. 動かして確かめる：使い捨てのソースで試す](#ch02-hands-on)
- [まとめ](#ch02-summary)
- [参考資料](#ch02-references)

<a id="ch02-overview"></a>

## 1. 概要：run_ スクリプトとは何か、なぜ必要か

<a id="ch02-what"></a>

### 1.1 run_ スクリプトとは何か

名前が `run_` で始まるソースのファイルは、配置されずに、`chezmoi apply` の途中でスクリプトとして実行されます[[1]](#ch02-ref-1)。このリポジトリの23本のスクリプトは、すべて `.chezmoiscripts/` にあります。このディレクトリのスクリプトは、ほかの場所の `run_` スクリプトと同じように動き、配置先にディレクトリを作りません[[2]](#ch02-ref-2)。23本とも名前が `.tmpl` で終わるテンプレートです。この章では、テンプレートを展開したあとのスクリプトの中身を、本文と呼びます。

名前には、いつ動くかを決める接頭辞が付きます[[1]](#ch02-ref-1)[[3]](#ch02-ref-3)。

| 接頭辞 | 動くとき | このリポジトリの本数 |
|---|---|---|
| `once_` も `onchange_` も付かない `run_`（この章では「接頭辞のない `run_`」） | 適用のたび | 2 |
| `run_once_` | その本文で、まだ成功していないとき | 1 |
| `run_onchange_` | 本文が、前回成功したときと違うとき | 20 |
| `before_` | ファイルを配置する前 | 2 |
| `after_` | ファイルを配置したあと | 21 |

上の3行と下の2行は組み合わせて使います。たとえば `run_onchange_after_` は、本文が変わったときに、ファイルを配置したあとで動きます。

`run_` スクリプトについて、保証されることとされないことを次の表に示します。

| 項目 | 保証 |
|---|---|
| `before_` はどのファイルよりも先に、`after_` はすべてのファイルのあとに動く | される |
| `before_` や `after_` の中の順序 | 配置先の名前の順。`once_` や `onchange_` の有無は関係しない |
| `run_onchange_` のスクリプトは、読むファイルが変わると動く | されない。比べるのは本文だけ |
| 失敗したスクリプトは、次の適用でもう一度動く | される。記録されるのは成功だけ |
| スクリプトが失敗しても、適用は最後まで進む | されない。`--keep-going` で進められるが、終了コードは 1 |
| `chezmoi status` が `R` を付けたスクリプトは、適用で実行される | されない。空白だけの本文にも `R` が付く |
| 外部の git リポジトリは、適用のたびに pull される | されない。`refreshPeriod` が過ぎたときか、`--refresh-externals` を付けたとき |

<a id="ch02-why"></a>

### 1.2 なぜ run_ スクリプトが必要か

chezmoi が配るのはファイルです。ファイルを配っただけでは終わらない作業があります。Neovim がその例です。プラグインの版を固定する `lazy-lock.json` は、`chezmoi apply` でほかのマシンにコピーされます。しかし、入っているプラグインは変わりません。lazy.nvim の更新の確認は、新しい版を知らせるだけです。このリポジトリを使うスマートフォンでは、91個のうち71個のプラグインがロックファイルより古いままでした。その LazyVim は nvim-treesitter を古い `master` ブランチのままにしていて、このブランチは Neovim 0.12 で Markdown のコードブロックごとにエラーを出しました。`run_onchange_after_restore-nvim-plugins.sh.tmpl` が、プラグインをロックファイルの版にそろえます[[4]](#ch02-ref-4)[[5]](#ch02-ref-5)。

このスクリプトは、ロックファイルのハッシュと nvim のパスを本文に埋め込んでいるので、ロックファイルが変わったときと、nvim が入ったときに動きます。`after_` なので、新しいロックファイルは先に配置されています[[1]](#ch02-ref-1)。作業には、このようにファイルとの前後関係と、繰り返す条件があります。Windows 側の適用を止めるスクリプトは、逆に、ファイルを1つも書かないうちに動く必要があります[[6]](#ch02-ref-6)。

使わないマシンでも、スクリプトは展開され、本文が空でなければ実行されます。そのため、適用が失敗することがあります。以前の Windows では、`chezmoi apply` が終了コード 1 で止まっていました。原因は、Windows では使わない2本のスクリプトでした。1本は展開のときに `sh` を呼びましたが、Windows の PATH に `sh` はありません。もう1本の `install-yazi-packages` は、Windows でも bash の本文を出しました。そのため、実行が `%1 is not a valid Win32 application` で失敗しました[[7]](#ch02-ref-7)。

`run_` スクリプトの仕組みは、次の5つの課題に答えます。

| 課題 | 答える仕組み | 節 |
|---|---|---|
| ファイルを配置する前とあとに、作業を挟む | `before_` と `after_`、名前の順 | [2.1](#ch02-order) |
| 作業ごとに、繰り返す条件を選ぶ | `run_once_`、`run_onchange_`、接頭辞のない `run_` | [2.2](#ch02-once) |
| ほかのファイルやツールが変わったら、作業をやり直す | 本文に埋め込むハッシュやパス | [2.3](#ch02-embed) |
| そのマシンで使わないスクリプトを動かさない | 空の本文 | [2.4](#ch02-empty) |
| 失敗を見逃さず、次の適用でやり直す | 終了コードと、成功だけの記録 | [2.5](#ch02-fail) |

<a id="ch02-big-picture"></a>

### 1.3 全体像

chezmoi は、`chezmoi apply` でスクリプトの番が来ると、まずテンプレートを展開します。そのスクリプトを実際に動かすかどうかは、展開後の本文と、それまでの記録で決まります（図2-1）。

```mermaid
flowchart TD
  R["テンプレートを展開する"] -->|"失敗"| X["chezmoi apply が止まる"]
  R --> E{"本文は空か空白だけ？"}
  E -->|"はい"| N["実行しない"]
  E -->|"いいえ"| K{"接頭辞"}
  K -->|"接頭辞のない run_"| RUN["実行する"]
  K -->|"run_once_"| O{"同じ本文で成功済み？"}
  K -->|"run_onchange_"| C{"前回成功した本文と同じ？"}
  O -->|"はい"| N
  O -->|"いいえ"| RUN
  C -->|"はい"| N
  C -->|"いいえ"| RUN
  RUN -->|"終了コード 0"| OK["成功を記録して次へ"]
  RUN -->|"0 以外"| X
```

**図2-1**　スクリプトを実行するかどうかが決まるまで

<a id="ch02-basics"></a>

## 2. 基本：順序、記録、本文

<a id="ch02-order"></a>

### 2.1 before_、after_ と名前の順

`chezmoi apply` は、配置先の名前の ASCII 順に作業します。`before_` のスクリプトはどのファイルよりも先に、`after_` のスクリプトはすべてのファイルのあとに動きます。`before_` も `after_` も付かないスクリプトは、ファイルと混ざって、名前の順に動きます[[1]](#ch02-ref-1)。`before_` や `after_` の中の順序も、接頭辞を除いた名前で決まります。`run_once_after_a.sh` は、`run_onchange_after_b.sh` より先に動きます（[4.2節](#ch02-hands-order)）。

このリポジトリの `before_` は2本です。`run_before_defer-to-wsl.ps1.tmpl` は、WSL2 の中から適用するホストで、Windows 側の `chezmoi apply` を止めます。`before_` なので、ファイルを1つも書かないうちに止まります[[6]](#ch02-ref-6)。`run_once_before_remove-hand-written-carapace-specs.sh.tmpl` は、手書きの補完定義を消します。`after_` の生成スクリプトは自分が書いていない定義を上書きしないので、その前に古いものを片づけます[[8]](#ch02-ref-8)。残りの21本は `after_` です。

<a id="ch02-once"></a>

### 2.2 run_once_、run_onchange_ と接頭辞のない run_

chezmoi は、`run_once_` と `run_onchange_` のスクリプトが成功したことを記録します[[3]](#ch02-ref-3)。記録する中身が違うので、もう一度動く条件も違います。

- `run_once_`：展開後の本文の SHA256 ハッシュで、成功したことがあるかを調べます。同じ本文は、名前が変わっても、実行の記録を消さないかぎり動きません[[3]](#ch02-ref-3)。
- `run_onchange_`：スクリプトの名前ごとに、前回成功したときの本文のハッシュと比べます。本文が前回と違えば、以前に同じ本文で動いたことがあっても動きます[[1]](#ch02-ref-1)。
- 接頭辞のない `run_`：記録を見ずに、適用のたびに動きます[[1]](#ch02-ref-1)。

違いが出るのは、たとえば本文を元に戻したときと、名前を変えたときです。`run_once_` は、戻した本文がすでに成功済みなので動きません。`run_onchange_` は、前回の本文と違うので動きます（[4.3節](#ch02-hands-once)）。

このリポジトリでは、20本が `run_onchange_` です。`run_once_` は、古いファイルをマシンごとに一度消す1本です[[8]](#ch02-ref-8)。接頭辞のない `run_` は2本です。どちらにも `before_` か `after_` は付いています。そのうち `run_after_block-atuin-cloud.sh.tmpl` は、会社の Mac の `/etc/hosts` に、atuin のクラウドへの接続を遮る行を書きます。`/etc/hosts` は、このスクリプトが変わらなくても、macOS の更新やマシンの管理で書き換えられることがあります。`run_onchange_` では、そのときに行を戻せません。行がすでにあれば、スクリプトは `sudo` の前に終わるので、普段の適用でパスワードは聞かれません[[9]](#ch02-ref-9)[[10]](#ch02-ref-10)。もう1本の `run_before_defer-to-wsl.ps1.tmpl` は、`deferToWSL` のホストで適用のたびに終了コード 1 で終わり、適用を止めます[[11]](#ch02-ref-11)。

<a id="ch02-embed"></a>

### 2.3 本文に埋め込んで動かし直す

chezmoi が比べるのは、展開後の本文だけです。スクリプトが読むファイルの中身や、ツールが入っているかどうかは調べません[[3]](#ch02-ref-3)。テンプレートのコメントだけを書き換えても、展開後の本文が同じなら動きません。

そこでこのリポジトリは、もう一度動かしたい条件を、本文のコメントとして埋め込みます。埋め込んだ値が変われば本文が変わり、`run_onchange_` のスクリプトが動きます[[3]](#ch02-ref-3)。埋め込み方は4種類です。

| 埋め込むもの | テンプレートの書き方 | 動くとき | 例 |
|---|---|---|---|
| ファイルのハッシュ | `{{ include "パス" \| sha256sum }}` | そのファイルが変わったとき | `restore-nvim-plugins` の `lazy-lock.json`[[12]](#ch02-ref-12) |
| ツールのパス | `{{ lookPath "nvim" \| default "not installed" }}` | ツールが入ったとき、場所が変わったとき | `restore-nvim-plugins`、`install-yazi-packages`[[13]](#ch02-ref-13) |
| ツールの版 | `{{ output "sh" "-c" "fzf --version …" \| trim }}` | ツールを更新したとき | `nushell-integrations`[[14]](#ch02-ref-14) |
| ディレクトリ全体のハッシュ | `glob` で集めたファイルごとの `sha256sum` をつなげて、もう一度 `sha256sum` | どれかのファイルが変わったとき | `link-powershell-profile`[[15]](#ch02-ref-15) |

`lookPath` は、ツールが見つからないと空文字列を返します[[16]](#ch02-ref-16)。`default` で `not installed` に置き換えておくと、ツールが入った時点で本文が変わります。

ツールのパスを埋め込むのは、新しいマシンでの順番のためです。新しいマシンでは、`setup.sh` がツールを入れるより先に、dotfiles が適用されます。そのとき `ya` がなければ、`install-yazi-packages` はメッセージを出して、終了コード 0 で終わります。新しいマシンでは起きて当然の状態なので、エラーにはしません[[17]](#ch02-ref-17)。終了コード 0 は成功として記録されますが、本文に `ya` のパスがあるので、yazi を入れたあとの適用でもう一度動きます（[4.4節](#ch02-hands-embed)）。

`output` のコマンドは、テンプレートを展開するたびに実行されます[[18]](#ch02-ref-18)。`carapace-specs` は、補完定義を作るのに約1.4秒かかります。そのため本文には、生成スクリプトが約30ミリ秒で求める指紋と、`dot_config/zsh/src` のチェックサムの2つを埋め込んでいます[[19]](#ch02-ref-19)。

<a id="ch02-empty"></a>

### 2.4 本文を空にして、動かすマシンを選ぶ

展開後の本文が空か空白だけのスクリプトは、実行されません[[3]](#ch02-ref-3)。このリポジトリは、この性質を使って、スクリプトを動かすマシンを選びます。条件は、シバン（`#!` の行）より前に書きます[[13]](#ch02-ref-13)。条件より前には、`-}}` で閉じるテンプレートのコメントや変数の代入（`{{- /* … */ -}}`、`{{- $x := … -}}`）を置けます[[20]](#ch02-ref-20)[[21]](#ch02-ref-21)。閉じる側に `-}}` のないコメントや、`#` のコメントは、改行が残ります。本文が `#!` で始まらなくなるので、`exec format error` で失敗します。

```text
{{ if ne .chezmoi.os "windows" -}}
#!/usr/bin/env bash
```

条件をシバンより後ろに書くと、条件が偽でもシバンが残ります。本文が空にならないので、スクリプトは実行されます。1.2節の `install-yazi-packages` は、条件がシバンより後ろにあり、`else` の側にも bash の本文がありました。そのため Windows でも実行されて、失敗しました[[7]](#ch02-ref-7)。

各スクリプトが動く環境を、次の表に示します。macOS、素の Linux、WSL2、Termux、Windows の値で本文を展開し、空白以外の文字が残るかどうかで求めました（[4.7節](#ch02-hands-repo)）。

| 動く環境 | スクリプト |
|---|---|
| Windows 以外 | `remove-hand-written-carapace-specs`、`check-surfingkeys-sync`、`generate-dictionary`、`generate-jisyo`、`install-pinned-shfmt`、`install-yazi-packages.sh`、`nushell-integrations`、`restore-nvim-plugins` |
| Windows だけ | `install-yazi-packages.ps1`、`link-firefox-profile.ps1`、`link-powershell-profile`、`link-powertoys-settings`、`link-vscode-config.ps1` |
| macOS だけ | `link-firefox-profile.sh`、`link-pypoetry-config`、`link-vscode-config.sh` |
| macOS と WSL2 | `install-vscode-extensions`[[22]](#ch02-ref-22) |
| 会社のマシンでない macOS | `macos-defaults`[[23]](#ch02-ref-23) |
| 会社の macOS | `block-atuin-cloud`[[24]](#ch02-ref-24) |
| WSL2（Windows のホームを記録したとき） | `push-windows-configs`[[25]](#ch02-ref-25) |
| Termux（`SKIP_TERMUX_PIP_TOOLS` がないとき） | `install-termux-pip-tools`[[26]](#ch02-ref-26) |
| Windows（`deferToWSL` の行があるホスト） | `defer-to-wsl`[[21]](#ch02-ref-21) |
| monorepo と、その仮想環境があるマシン | `carapace-specs`[[27]](#ch02-ref-27) |

`chezmoi status` は、空白だけの本文のスクリプトにも `R` を付けます。たとえば Linux でも、macOS 用の `block-atuin-cloud.sh` が一覧に出ます。このテンプレートは、最後の `{{- end }}` のあとに改行が残るからです[[28]](#ch02-ref-28)。`chezmoi apply` は、空白だけの本文を実行しません（[4.5節](#ch02-hands-empty)）。どのスクリプトが動くかは、`chezmoi execute-template` で本文を展開して確かめてください。

<a id="ch02-fail"></a>

### 2.5 失敗と記録

スクリプトが 0 以外の終了コードで終わると、`chezmoi apply` は `chezmoi: 1fail.sh: exit status 1` のように表示し、終了コード 1 で止まります。`before_` のスクリプトで止まれば、ファイルは1つも書かれません。`after_` のスクリプトで止まれば、ファイルは書き終わっていて、残りの `after_` のスクリプトは動きません（[4.6節](#ch02-hands-fail)）。`--keep-going` を付けると、失敗したスクリプトを飛ばして最後まで進みます。それでも終了コードは 1 です。

テンプレートの展開に失敗したときも、`chezmoi apply` はそこで止まります。chezmoi は、各スクリプトの番が来てから展開するので、それより前の項目は適用済みです。

記録されるのは成功だけです。失敗した `run_once_` と `run_onchange_` のスクリプトは、次の適用でもう一度動きます[[1]](#ch02-ref-1)[[3]](#ch02-ref-3)。

このリポジトリのスクリプトは、2種類の終わり方を使い分けます。ツールがまだないなど、新しいマシンで起きて当然の状態では、メッセージを出して終了コード 0 で終わります[[29]](#ch02-ref-29)[[17]](#ch02-ref-17)。本当の失敗では 0 以外で終わり、適用を止めます。たとえば `restore-nvim-plugins` は、Tree-sitter のパーサーを入れられなければ、終了コード 1 で終わります[[30]](#ch02-ref-30)。

<a id="ch02-details"></a>

## 3. 詳細：記録の中身、インタープリター、外部のリポジトリ

<a id="ch02-state"></a>

### 3.1 実行の記録

chezmoi は、実行の記録を状態のデータベースに置きます。`run_once_` は `scriptState` というバケットを、本文の SHA256 ハッシュで引きます。`run_onchange_` は `entryState` というバケットを、配置先の絶対パスで引きます[[3]](#ch02-ref-3)。`.chezmoiscripts/` のスクリプトなら、キーは `~/.chezmoiscripts/a.sh` の形です。

操作ごとに、どちらのスクリプトが次の適用で動くかを、次の表に示します。

| 操作 | `run_once_` | `run_onchange_` |
|---|---|---|
| 本文を変える | 動く | 動く |
| 本文を元に戻す | 動かない | 動く |
| 名前を変える、`.chezmoiscripts/` に移す | 動かない | 動く |
| 前回失敗した | 動く | 動く |
| `chezmoi state delete-bucket --bucket=scriptState` | 動く | 動かない |
| `chezmoi state delete-bucket --bucket=entryState` | 動かない | 動く（ファイルの記録も消える） |

`delete-bucket` は、そのバケットのすべてのスクリプトを動かします。`entryState` には、chezmoi が書いたファイルの記録も入っています。このバケットを消すと、手で書き換えたファイルも、`has changed since chezmoi last wrote it` の確認なしに上書きされます。`run_onchange_` のスクリプトを1本だけ動かすには、そのキーだけを消してください。

```sh
chezmoi state delete --bucket=entryState --key="$HOME/.chezmoiscripts/restore-nvim-plugins.sh"
chezmoi apply
```

<a id="ch02-interpreters"></a>

### 3.2 インタープリター

Linux では、chezmoi はスクリプトを直接実行し、シバンのインタープリターが本文を読みます。シバンのインタープリターがなければ、`fork/exec …: no such file or directory` で止まります。Termux でも、chezmoi はスクリプトを直接実行します[[31]](#ch02-ref-31)。設定ファイルの `[interpreters.<拡張子>]` を書くと、その拡張子のスクリプトを指定したコマンドに渡します[[32]](#ch02-ref-32)。

Termux には `/bin/bash` も `/usr/bin/env` もありません。chezmoi はスクリプトを直接実行するので、Termux がシバンを書き換える仕組みも効きません。そこで設定テンプレートは、Termux でだけ `.sh` を `bash` に、`.zsh` を `zsh` に渡します。各スクリプトのシバンを書き換えないのは、ほかのマシンですべてのスクリプトの本文が変わり、全部がもう一度動くからです[[31]](#ch02-ref-31)。

Windows の `.ps1` の既定は、`pwsh -NoLogo -File` です。`pwsh` がなければ、Windows PowerShell に切り替わります[[32]](#ch02-ref-32)。このリポジトリは `-NoProfile` を足して、スクリプトが `$PROFILE` の内容に左右されないようにしています[[33]](#ch02-ref-33)。どちらの設定も設定テンプレートにあるので、変えたあとは `chezmoi init` が要ります（第1章）。

<a id="ch02-env"></a>

### 3.3 スクリプトの環境と、スクリプトを動かさない操作

chezmoi は、スクリプトに `CHEZMOI=1` や `CHEZMOI_OS` などの環境変数を渡します[[3]](#ch02-ref-3)。作業ディレクトリは、配置先の対応する場所です。ソースの直下と `.chezmoiscripts/` のスクリプトでは、ホームディレクトリになります[[1]](#ch02-ref-1)。

主なコマンドについて、スクリプトを実行するかどうかを次の表に示します。

| 操作 | スクリプト |
|---|---|
| `chezmoi apply` | 実行する |
| `chezmoi apply <配置先のパス>`、`chezmoi apply --exclude=scripts` | 実行しない |
| `chezmoi status` | 実行しない。実行の候補に `R` を付ける（空白だけの本文も含む） |
| `chezmoi diff` | 実行しない。埋め込んだハッシュで本文がよく変わるので、このリポジトリは本文も表示しない[[34]](#ch02-ref-34) |
| `chezmoi execute-template --file <テンプレート>` | 実行しない。展開後の本文を表示する |
| `chezmoi apply --dry-run --verbose` | 実行しない。このリポジトリでは、`[diff]` の設定に従ってスクリプトを表示しない[[34]](#ch02-ref-34) |
| `chezmoi diff --exclude= --include=scripts` | 実行しない。記録から見て実行されるスクリプトの本文を、`+` で始まる行で表示する。空の `--exclude=` が `[diff]` の設定を上書きする |

<a id="ch02-externals"></a>

### 3.4 外部のリポジトリ

`.chezmoiexternal.toml` には、chezmoi が配置先に clone する git リポジトリを書きます。このリポジトリは、tmux のプラグインマネージャー tpm を `~/.local/share/tmux/plugins/tpm` に置きます。Windows では置きません[[35]](#ch02-ref-35)。

配置先がなければ、chezmoi は `clone.args` を付けて `git clone` を実行します。配置先があれば、`pull.args` を付けて `git pull` を実行します[[36]](#ch02-ref-36)。ただし pull するのは、前回から `refreshPeriod`（このリポジトリでは 168 時間）が過ぎたときか、`--refresh-externals` を付けたときだけです。`--exclude=externals` を付けると、clone もしません。

clone したディレクトリを消しても、`refreshPeriod` の間は、`chezmoi apply` は何もせずに終了コード 0 で終わります。`--refresh-externals` を付けると、`.local/share/tmux/plugins/tpm has changed since chezmoi last wrote it` と確認を求めます。確認なしで clone し直すには、`--force` と、clone のパスを付けてください。

```sh
chezmoi apply --refresh-externals --force ~/.local/share/tmux/plugins/tpm
```

パスを付けない `--force` は、手で書き換えたファイルも、確認なしで上書きします。

<a id="ch02-hands-on"></a>

## 4. 動かして確かめる：使い捨てのソースで試す

<a id="ch02-hands-setup"></a>

### 4.1 使い捨てのソースとホームを用意する

4.2節から4.6節の `cm apply` は、スクリプトを実行します。適用するのは一時ディレクトリに作った小さなソースだけなので、本物のホームには何も書きません。4.7節は、このリポジトリを clone して本文を展開するだけで、スクリプトは実行しません。ただし WSL2 では、`cm init` が `cmd.exe` で Windows のホームを調べます。展開のときには、本文に埋め込んだ `output` のコマンドも動きます。

同じ手順を [`checks/02-run-scripts.sh`](../.book/checks/02-run-scripts.sh) にまとめてあります。リポジトリの中で `bash docs/book/.book/checks/02-run-scripts.sh` を実行すると、すべてを一度に確かめられます。

1. 環境変数の変更を元のシェルに残さないように、新しい bash を開いてください。

   ```sh
   bash
   ```

2. リポジトリの中で、次を実行してください。`fresh` は、実験ごとに新しいソース、ホーム、記録を用意します。`logscript` は、自分の名前をログに書くだけのスクリプトを作ります。

   ```sh
   repo=$(git rev-parse --show-toplevel)
   T=$(mktemp -d)
   unset IS_COMPANY_MACHINE
   fresh() {
     W="$T/$1"; S="$W/src"; LOG="$W/log"
     export HOME="$W/home"
     export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
     export XDG_CACHE_HOME="$HOME/.cache" XDG_STATE_HOME="$HOME/.local/state"
     mkdir -p "$S" "$HOME" "$XDG_CONFIG_HOME/chezmoi"
     : > "$LOG"
   }
   cm() {
     chezmoi --source "$S" --destination "$HOME" --no-tty --no-pager \
       --color=false --progress=false "$@"
   }
   logscript() { printf '#!/bin/sh\necho %s >> %s\n' "$2" "$LOG" > "$S/$1"; }
   ```

3. 試し終わったら、一時ディレクトリを消して、元のシェルに戻ってください。

   ```sh
   rm -rf "$T"
   exit
   ```

<a id="ch02-hands-order"></a>

### 4.2 順序を確かめる

4.2節から4.7節は、4.1節の `fresh`、`cm`、`logscript` を定義したシェルで実行してください。まず、3本のスクリプトに、そのときホームにあるファイルをログへ書かせます。

```sh
fresh order
echo a > "$S/a.txt"
echo c > "$S/c.txt"
for n in run_before_z.sh run_b.sh run_after_0.sh; do
  printf '#!/bin/sh\necho "%s: $(ls %s | tr "\\n" " ")" >> %s\n' "$n" "$HOME" "$LOG" > "$S/$n"
done
cm apply
cat "$LOG"
```

```text
run_before_z.sh:
run_b.sh: a.txt
run_after_0.sh: a.txt c.txt
```

`run_before_z.sh` は名前が最後でも、どのファイルよりも先に動きました。`run_b.sh` は、`a.txt` と `c.txt` の間で動きました。

`after_` の中の順序は、`once_` や `onchange_` に関係なく、残りの名前で決まります。

```sh
fresh order2
logscript run_onchange_after_b.sh b
logscript run_after_c.sh c
logscript run_once_after_a.sh a
cm apply
cat "$LOG"
```

```text
a
b
c
```

<a id="ch02-hands-once"></a>

### 4.3 run_once_ と run_onchange_ の違いを確かめる

3種類のスクリプトを作り、2回適用します。

```sh
fresh once
logscript run_once_x.sh once
logscript run_onchange_y.sh onchange
logscript run_z.sh plain
cm apply; cm apply
sort "$LOG" | uniq -c
```

```text
      1 once
      1 onchange
      2 plain
```

次に、2本の本文に1行足して適用し、その行を消してもう一度適用します。macOS では、`sed -i` を `sed -i ''` にしてください。

```sh
: > "$LOG"
for f in run_once_x.sh run_onchange_y.sh; do echo '# v2' >> "$S/$f"; done
cm apply
echo "-- after the edit:"; sort "$LOG" | uniq -c
: > "$LOG"
for f in run_once_x.sh run_onchange_y.sh; do sed -i '/^# v2$/d' "$S/$f"; done
cm apply
echo "-- after the revert:"; sort "$LOG" | uniq -c
```

```text
-- after the edit:
      1 once
      1 onchange
      1 plain
-- after the revert:
      1 onchange
      1 plain
```

元に戻した本文は、`run_once_` にとっては成功済みなので、`once` は出ません。

<a id="ch02-hands-embed"></a>

### 4.4 ツールが入ったら動くことを確かめる

`install-yazi-packages` と同じ形のスクリプトを、`faketool` という架空のツールで作ります。

```sh
fresh embed
mkdir -p "$W/bin"
cat > "$S/run_onchange_after_tool.sh.tmpl" <<EOF
#!/bin/sh
# faketool: {{ lookPath "faketool" | default "not installed" }}
if ! command -v faketool >/dev/null 2>&1; then
  echo "faketool not found, skipping" >&2
  exit 0
fi
echo installed >> $LOG
EOF
cm apply
cm apply
printf '#!/bin/sh\n' > "$W/bin/faketool"; chmod +x "$W/bin/faketool"
PATH="$W/bin:$PATH" cm apply
cat "$LOG"
```

```text
faketool not found, skipping
installed
```

1回目は `faketool` がなく、終了コード 0 で終わりました。2回目は本文が同じなので動きません。`faketool` を PATH に置くと、`lookPath` の値が変わって本文が変わり、スクリプトが動きました。

<a id="ch02-hands-empty"></a>

### 4.5 空白だけの本文を確かめる

改行だけを出すスクリプトを、`run_onchange_` と接頭辞のない `run_` で1本ずつ作ります。

```sh
fresh empty
printf '{{ if false }}x{{ end }}\n' > "$S/run_onchange_nl.sh.tmpl"
printf '{{ if false }}x{{ end }}\n' > "$S/run_after_plainnl.sh.tmpl"
cm status
cm apply; echo "exit=$?"
cm status
```

```text
 R nl.sh
 R plainnl.sh
exit=0
 R plainnl.sh
```

`#!` で始まらない本文を実行すると、`exec format error` で失敗します（[2.4節](#ch02-empty)）。`chezmoi apply` が終了コード 0 で終わったのは、どちらも実行しなかったからです。それでも `chezmoi status` は、接頭辞のない `plainnl.sh` に `R` を付け続けます。

<a id="ch02-hands-fail"></a>

### 4.6 失敗したときを確かめる

`after_` のスクリプトの1本目を失敗させます。

```sh
fresh fail
echo a > "$S/a.txt"
printf '#!/bin/sh\nexit 1\n' > "$S/run_after_1fail.sh"
logscript run_after_2ok.sh second
cm apply; echo "exit=$?"
ls "$HOME"; cat "$LOG"
cm apply --keep-going; echo "exit=$?"
cat "$LOG"
```

```text
chezmoi: 1fail.sh: exit status 1
exit=1
a.txt
chezmoi: 1fail.sh: exit status 1
exit=1
second
```

1回目は、`a.txt` は配置されましたが、`2ok.sh` は動いていません。`--keep-going` を付けると `2ok.sh` まで進みますが、終了コードは 1 のままです。

<a id="ch02-hands-repo"></a>

### 4.7 このリポジトリのスクリプトを展開する

clone したリポジトリで、macOS の値で各スクリプトの本文を展開し、空白以外の文字が残るものを表示します。スクリプトは実行しません。

```sh
fresh repo
git clone -q "$repo" "$S"
cm init
mac='{"chezmoi":{"os":"darwin"},"myComputer":{"isDarwin":true,"isLinux":false,"isWSL2":false,"isWindows":false,"isCompanyMachine":false}}'
for f in "$S"/.chezmoiscripts/*; do
  cm --override-data "$mac" execute-template --file "$f" | grep -q '[^[:space:]]' && basename "$f"
done
```

```text
run_once_before_remove-hand-written-carapace-specs.sh.tmpl
run_onchange_after_check-surfingkeys-sync.sh.tmpl
run_onchange_after_generate-dictionary.sh.tmpl
run_onchange_after_generate-jisyo.sh.tmpl
run_onchange_after_install-pinned-shfmt.zsh.tmpl
run_onchange_after_install-vscode-extensions.sh.tmpl
run_onchange_after_install-yazi-packages.sh.tmpl
run_onchange_after_link-firefox-profile.sh.tmpl
run_onchange_after_link-pypoetry-config.sh.tmpl
run_onchange_after_link-vscode-config.sh.tmpl
run_onchange_after_macos-defaults.sh.tmpl
run_onchange_after_nushell-integrations.sh.tmpl
run_onchange_after_restore-nvim-plugins.sh.tmpl
```

`mac` の `os` と `is…` の値を変えると、ほかの環境の一覧になります。2.4節の表のうち `defer-to-wsl`（ホスト名）、`carapace-specs`（monorepo とその仮想環境）、`install-termux-pip-tools`（環境変数）の3行は、`os` と `is…` だけでは決まらないので、各スクリプトの条件を読んで求めました。環境ごとの値の組は、[`checks/02-run-scripts.sh`](../.book/checks/02-run-scripts.sh) の `plats=` にあります。WSL2 の値で展開するときは、`"wsl":{"windowsHome":"/nonexistent/winhome"}` も渡してください。`windowsHome` が空だと、`push-windows-configs` の本文は空になります。

<a id="ch02-debug"></a>

### 4.8 動かないときの調べ方

| 症状 | 原因 | 調べること、対処 |
|---|---|---|
| ファイルを変えたのに、`run_onchange_` のスクリプトが動かない | 展開後の本文が変わっていない | `chezmoi execute-template --file <テンプレート>` で本文を見る。そのファイルのハッシュを本文に埋め込む（[2.3節](#ch02-embed)） |
| ツールを入れたのに、スクリプトが動かない | ツールがないときの本文が、成功として記録された。本文に `lookPath` の行がない | `chezmoi execute-template --file <テンプレート>` で本文を見て、`lookPath` の行を足す。すぐに動かすには、そのスクリプトのキーを `chezmoi state delete` で消す（[3.1節](#ch02-state)） |
| `lookPath` の行があるのに、ツールを入れても動かない | `chezmoi apply` を実行したシェルの PATH にツールがなく、本文が変わっていない | そのシェルで `command -v <ツール>` を確かめる |
| `chezmoi: <名前>: exit status 1` で止まる | スクリプトが失敗した | その上の出力を読んで直し、`chezmoi apply`。失敗は記録されないので、スクリプトはもう一度動く。ほかを先に進めるなら `--keep-going` |
| `error calling output:` で止まる | 展開のときに呼んだコマンドが失敗した | エラーに出たコマンドを手で実行する |
| `fork/exec …: no such file or directory` で止まる | シバンのインタープリターがない（Termux など） | Termux なら `chezmoi init` を実行して、設定ファイルに `[interpreters.sh]` を入れる（[3.2節](#ch02-interpreters)） |
| Windows で `%1 is not a valid Win32 application` と出る | Unix 用のスクリプトの本文が、Windows で空にならなかった | シバンより前の `if` で OS を調べて、本文を空にする（[2.4節](#ch02-empty)） |
| `chezmoi status` に、同じスクリプトの `R` が出続ける | 接頭辞のない `run_` は、本文が空白だけでも、適用のあとに `R` が残る | `chezmoi execute-template --file <テンプレート>` で本文を見る。空白だけなら実行されない。`run_once_` と `run_onchange_` は、一度適用すると `R` が消える |
| Windows で `chezmoi: this machine is applied from inside WSL2` と出て止まる | そのホストの `deferToWSL` が `"true"` | WSL2 の中で `chezmoi apply` を実行する。Windows で適用したいときは、`.chezmoidata/lookups.toml` の `lookups.deferToWSL` から、そのホストの行を消す。消すと、Windows 側の適用が、`push-windows-configs` の置いた設定を上書きする[[11]](#ch02-ref-11) |
| 消した tpm が戻らない | 外部のリポジトリは、`refreshPeriod` の間は clone し直されない | `chezmoi apply --refresh-externals --force ~/.local/share/tmux/plugins/tpm`。パスを付けないと、`--force` はほかのファイルも確認なしで上書きする（[3.4節](#ch02-externals)） |
| どのスクリプトが動くか、先に知りたい | `chezmoi apply --dry-run --verbose` は、このリポジトリの `[diff]` の設定でスクリプトを表示しない | `chezmoi diff --exclude= --include=scripts`。実行されるスクリプトの本文が、`+` で始まる行で表示される（[3.3節](#ch02-env)） |

<a id="ch02-summary"></a>

## まとめ

| 問い | 答え |
|---|---|
| `chezmoi apply` の中で、スクリプトはいつ動くか | `before_` はファイルの前、`after_` はあと、どちらも付かなければファイルと名前の順に混ざる。それぞれの中は名前の順（[2.1節](#ch02-order)） |
| `run_once_` と `run_onchange_` は何が違うか | `run_once_` は本文のハッシュを、`run_onchange_` は名前ごとに前回の本文を記録する。本文を元に戻すと、`run_onchange_` だけが動く（[2.2節](#ch02-once)） |
| 読むファイルやツールが変わったときに動かすには | そのハッシュやパスを、本文のコメントに埋め込む（[2.3節](#ch02-embed)） |
| 使わないマシンで動かさないには | シバンより前の `if` で、本文を空にする（[2.4節](#ch02-empty)） |
| スクリプトが失敗するとどうなるか | 適用はそこで止まり、終了コードは 1。記録されるのは成功だけなので、次の適用でもう一度動く（[2.5節](#ch02-fail)） |
| `chezmoi status` の `R` は、実行されるスクリプトの一覧か | 違う。空白だけの本文にも付く。`chezmoi execute-template` か `chezmoi diff --exclude= --include=scripts` で本文を確かめる（[2.4節](#ch02-empty)、[3.3節](#ch02-env)） |
| 外部のリポジトリは、いつ pull されるか | `refreshPeriod` が過ぎたときか、`--refresh-externals` を付けたとき。消した clone も、それまでは戻らない（[3.4節](#ch02-externals)） |

<a id="ch02-references"></a>

## 参考資料

- <a id="ch02-ref-1"></a>[1] chezmoi 2.74.2：[`reference/target-types.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/target-types.md)
- <a id="ch02-ref-2"></a>[2] chezmoi 2.74.2：[`reference/special-directories/chezmoiscripts.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/special-directories/chezmoiscripts.md)
- <a id="ch02-ref-3"></a>[3] chezmoi 2.74.2：[`user-guide/use-scripts-to-perform-actions.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/user-guide/use-scripts-to-perform-actions.md)
- <a id="ch02-ref-4"></a>[4] dotfiles：コミット [`8a267eb`](https://github.com/jack06215/dotfiles/commit/8a267eb80eb32d1217a5a275f279334e56e471b7)
- <a id="ch02-ref-5"></a>[5] dotfiles：[`run_onchange_after_restore-nvim-plugins.sh.tmpl` 5〜18行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_restore-nvim-plugins.sh.tmpl#L5-L18)
- <a id="ch02-ref-6"></a>[6] dotfiles：[`run_before_defer-to-wsl.ps1.tmpl` 1〜8行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_before_defer-to-wsl.ps1.tmpl#L1-L8)
- <a id="ch02-ref-7"></a>[7] dotfiles：コミット [`588367c`](https://github.com/jack06215/dotfiles/commit/588367c6e9a9cd9ca050d3c56fde5881ad656fae)
- <a id="ch02-ref-8"></a>[8] dotfiles：[`run_once_before_remove-hand-written-carapace-specs.sh.tmpl` 1〜7行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_once_before_remove-hand-written-carapace-specs.sh.tmpl#L1-L7)
- <a id="ch02-ref-9"></a>[9] dotfiles：[`run_after_block-atuin-cloud.sh.tmpl` 7〜10行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_after_block-atuin-cloud.sh.tmpl#L7-L10)
- <a id="ch02-ref-10"></a>[10] dotfiles：コミット [`6b2d254`](https://github.com/jack06215/dotfiles/commit/6b2d2547d4e12fd25e74825ed5650603ece93168)
- <a id="ch02-ref-11"></a>[11] dotfiles：[`run_before_defer-to-wsl.ps1.tmpl` 21〜39行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_before_defer-to-wsl.ps1.tmpl#L21-L39)
- <a id="ch02-ref-12"></a>[12] dotfiles：[`run_onchange_after_restore-nvim-plugins.sh.tmpl` 24〜25行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_restore-nvim-plugins.sh.tmpl#L24-L25)
- <a id="ch02-ref-13"></a>[13] dotfiles：[`run_onchange_after_install-yazi-packages.sh.tmpl` 1〜9行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_install-yazi-packages.sh.tmpl#L1-L9)
- <a id="ch02-ref-14"></a>[14] dotfiles：[`run_onchange_after_nushell-integrations.sh.tmpl` 14〜17行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_nushell-integrations.sh.tmpl#L14-L17)
- <a id="ch02-ref-15"></a>[15] dotfiles：[`run_onchange_after_link-powershell-profile.ps1.tmpl` 19〜25行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_link-powershell-profile.ps1.tmpl#L19-L25)
- <a id="ch02-ref-16"></a>[16] chezmoi 2.74.2：[`reference/templates/functions/lookPath.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/templates/functions/lookPath.md)
- <a id="ch02-ref-17"></a>[17] dotfiles：[`run_onchange_after_install-yazi-packages.sh.tmpl` 11〜18行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_install-yazi-packages.sh.tmpl#L11-L18)
- <a id="ch02-ref-18"></a>[18] chezmoi 2.74.2：[`reference/templates/functions/output.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/templates/functions/output.md)
- <a id="ch02-ref-19"></a>[19] dotfiles：[`run_onchange_after_carapace-specs.sh.tmpl` 12〜16行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_carapace-specs.sh.tmpl#L12-L16)
- <a id="ch02-ref-20"></a>[20] dotfiles：[`run_onchange_after_restore-nvim-plugins.sh.tmpl` 19〜21行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_restore-nvim-plugins.sh.tmpl#L19-L21)
- <a id="ch02-ref-21"></a>[21] dotfiles：[`run_before_defer-to-wsl.ps1.tmpl` 16〜21行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_before_defer-to-wsl.ps1.tmpl#L16-L21)
- <a id="ch02-ref-22"></a>[22] dotfiles：[`run_onchange_after_install-vscode-extensions.sh.tmpl` 14行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_install-vscode-extensions.sh.tmpl#L14)
- <a id="ch02-ref-23"></a>[23] dotfiles：[`run_onchange_after_macos-defaults.sh.tmpl` 8行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_macos-defaults.sh.tmpl#L8)
- <a id="ch02-ref-24"></a>[24] dotfiles：[`run_after_block-atuin-cloud.sh.tmpl` 16行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_after_block-atuin-cloud.sh.tmpl#L16)
- <a id="ch02-ref-25"></a>[25] dotfiles：[`run_onchange_after_push-windows-configs.sh.tmpl` 20行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_push-windows-configs.sh.tmpl#L20)
- <a id="ch02-ref-26"></a>[26] dotfiles：[`run_onchange_after_install-termux-pip-tools.sh.tmpl` 26行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_install-termux-pip-tools.sh.tmpl#L26)
- <a id="ch02-ref-27"></a>[27] dotfiles：[`run_onchange_after_carapace-specs.sh.tmpl` 24〜27行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_carapace-specs.sh.tmpl#L24-L27)
- <a id="ch02-ref-28"></a>[28] dotfiles：[`run_after_block-atuin-cloud.sh.tmpl` 47行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_after_block-atuin-cloud.sh.tmpl#L47)
- <a id="ch02-ref-29"></a>[29] dotfiles：[`run_onchange_after_restore-nvim-plugins.sh.tmpl` 27〜30行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_restore-nvim-plugins.sh.tmpl#L27-L30)
- <a id="ch02-ref-30"></a>[30] dotfiles：[`run_onchange_after_restore-nvim-plugins.sh.tmpl` 61〜64行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_restore-nvim-plugins.sh.tmpl#L61-L64)
- <a id="ch02-ref-31"></a>[31] dotfiles：[`.chezmoi.toml.tmpl` 184〜193行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L184-L193)
- <a id="ch02-ref-32"></a>[32] chezmoi 2.74.2：[`reference/configuration-file/interpreters.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/configuration-file/interpreters.md)
- <a id="ch02-ref-33"></a>[33] dotfiles：[`.chezmoi.toml.tmpl` 176〜183行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L176-L183)
- <a id="ch02-ref-34"></a>[34] dotfiles：[`.chezmoi.toml.tmpl` 195〜200行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L195-L200)
- <a id="ch02-ref-35"></a>[35] dotfiles：[`.chezmoiexternal.toml` 5〜15行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiexternal.toml#L5-L15)
- <a id="ch02-ref-36"></a>[36] chezmoi 2.74.2：[`reference/special-files/chezmoiexternal-format.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/special-files/chezmoiexternal-format.md)
