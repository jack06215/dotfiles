# 用語集

[目次](README.md#章一覧)

<a id="term-source-directory"></a>

### ソースディレクトリ

chezmoi が配置のもとにするディレクトリです。この本では、jack06215/dotfiles のリポジトリを指します。

詳しく読む：[第1章 1.1節](chapters/01-machine-data.md#ch01-what)

<a id="term-target"></a>

### 配置先

ソースディレクトリのファイルが置かれる場所です。普通はホームディレクトリです。`.chezmoiignore` と `.chezmoiremove` のパスは、配置先からの相対パスで書きます。

詳しく読む：[第1章 2.4節](chapters/01-machine-data.md#ch01-ignore)

<a id="term-config-template"></a>

### 設定テンプレート

ソースディレクトリの直下にある `.chezmoi.toml.tmpl` です。`chezmoi init` がこれを展開して、設定ファイル `~/.config/chezmoi/chezmoi.toml` を作ります。

詳しく読む：[第1章 2.1節](chapters/01-machine-data.md#ch01-init)

<a id="term-machine-data"></a>

### マシンデータ

設定ファイルの `[data]` の表です。WSL2 かどうか、Windows のホーム、マシンごとのパスなどを、`chezmoi init` のときに記録します。テンプレートは `.myComputer.isWSL2` のように読みます。

詳しく読む：[第1章 1.1節](chapters/01-machine-data.md#ch01-what)

<a id="term-lookups"></a>

### lookups.toml の表

`.chezmoidata/lookups.toml` にある、マシンごとの値の表です。`.chezmoitemplates/lookup` が、`OS/ホスト名/ユーザー名`、`OS/ホスト名`、`OS` の順にキーを探します。

詳しく読む：[第1章 2.2節](chapters/01-machine-data.md#ch01-lookup)

<a id="term-missingkey"></a>

### missingkey=error

存在しないキーを読んだテンプレートをエラーにする、Go のテンプレートのオプションです。chezmoi の既定で、このリポジトリも設定ファイルで指定しています。

詳しく読む：[第1章 2.3節](chapters/01-machine-data.md#ch01-missingkey)

<a id="term-chezmoiignore"></a>

### .chezmoiignore

配置しないファイルのパターンを並べたファイルです。テンプレートとして展開されるので、OS や WSL2 かどうかで外すファイルを変えられます。

詳しく読む：[第1章 2.4節](chapters/01-machine-data.md#ch01-ignore)

<a id="term-chezmoiremove"></a>

### .chezmoiremove

`chezmoi apply` が、適用のたびに配置先から消すファイルを並べたファイルです。あとから同じパスに置いたファイルも消えます。chezmoi は、管理をやめただけのファイルを消しません。

詳しく読む：[第1章 2.5節](chapters/01-machine-data.md#ch01-remove)

<a id="term-run-script"></a>

### run_ スクリプト

名前が `run_` で始まるソースのファイルです。配置されずに、`chezmoi apply` の途中で実行されます。このリポジトリでは、すべて `.chezmoiscripts/` にあります。

詳しく読む：[第2章 1.1節](chapters/02-run-scripts.md#ch02-what)

<a id="term-script-body"></a>

### 本文（スクリプトの）

スクリプトのテンプレートを展開したあとの中身です。`chezmoi apply` は、本文とそれまでの記録で、スクリプトを動かすかどうかを決めます。空か空白だけの本文は実行されません。

詳しく読む：[第2章 2.3節](chapters/02-run-scripts.md#ch02-embed)

<a id="term-before-after"></a>

### before_ と after_

スクリプトの名前の接頭辞です。`before_` はどのファイルよりも先に、`after_` はすべてのファイルのあとに動きます。

詳しく読む：[第2章 2.1節](chapters/02-run-scripts.md#ch02-order)

<a id="term-once-onchange"></a>

### run_once_、run_onchange_ と接頭辞のない run_

スクリプトの名前の接頭辞です。`run_once_` は同じ本文で成功したことがあれば動かず、`run_onchange_` は名前ごとに前回成功した本文と比べて、違えば動きます。どちらも付かない `run_`（接頭辞のない `run_`）は、適用のたびに動きます。

詳しく読む：[第2章 2.2節](chapters/02-run-scripts.md#ch02-once)

<a id="term-state-buckets"></a>

### 実行の記録（scriptState、entryState）

chezmoi が状態のデータベースに置く、スクリプトの成功の記録です。`run_once_` は `scriptState` を、`run_onchange_` は `entryState` を引きます。`entryState` には、chezmoi が書いたファイルの記録も入っています。

詳しく読む：[第2章 3.1節](chapters/02-run-scripts.md#ch02-state)

<a id="term-external"></a>

### 外部のリポジトリ

`.chezmoiexternal.toml` に書いた、chezmoi が配置先に clone する git リポジトリです。pull するのは、`refreshPeriod` が過ぎたときか、`--refresh-externals` を付けたときです。

詳しく読む：[第2章 3.4節](chapters/02-run-scripts.md#ch02-externals)
