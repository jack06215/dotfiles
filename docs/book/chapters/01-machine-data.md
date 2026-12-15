# 第1章　chezmoi とマシンデータ

[目次](../README.md#章一覧)

確認日：**2026-12-08**。jack06215/dotfiles のコミット [`346c3e0`](https://github.com/jack06215/dotfiles/tree/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc) と chezmoi 2.74.2 を対象にします。コマンドの出力は WSL2（Ubuntu 24.04）で取得しました。macOS、Termux、Windows での結果は、その OS の値でテンプレートを展開して求めています。

**この章のキーポイント**

- `chezmoi init` は `.chezmoi.toml.tmpl` を展開し、WSL2 かどうか、Windows のホーム、マシンごとのパスを `chezmoi.toml` に記録します。`chezmoi apply` はこの記録を読み、マシンを調べ直しません。
- マシンごとの値は `.chezmoidata/lookups.toml` の表に書きます。キーは `OS/ホスト名/ユーザー名`、`OS/ホスト名`、`OS` の順に探し、最初に見つかった行を使います。
- `lookups.toml` を書き換えても、chezmoi は警告を出しません。記録された値は、`chezmoi init` を実行し直すまで古いままです。
- テンプレートは `missingkey=error` で展開されます。記録にないキーを読むと、`chezmoi apply` はその場で止まります。
- そのマシンで使わないファイルは `.chezmoiignore` が外します。管理をやめたファイルは配置先に残り、消すには `.chezmoiremove` に書くか、消すスクリプトを書きます。

**目次**

- [1. 概要：マシンデータとは何か、なぜ必要か](#ch01-overview)
- [2. 基本：記録、表、除外、削除](#ch01-basics)
- [3. 詳細：WSL2 の判定と、値が決まるとき](#ch01-details)
- [4. 動かして確かめる：使い捨てのホームで試す](#ch01-hands-on)
- [まとめ](#ch01-summary)
- [参考資料](#ch01-references)

<a id="ch01-overview"></a>

## 1. 概要：マシンデータとは何か、なぜ必要か

<a id="ch01-what"></a>

### 1.1 マシンデータとは何か

chezmoi は、ソースディレクトリのファイルを、名前の規則に従ってホームディレクトリに配置します[[1]](#ch01-ref-1)。このリポジトリがソースディレクトリです。ファイル名の先頭と末尾には、配置のしかたを表す印が付きます。このリポジトリでよく使う印を、次の表に示します。

| 印 | 意味 | 例 |
|---|---|---|
| `dot_` | 名前の先頭を `.` にする | `dot_zshenv.tmpl` は `~/.zshenv` になる |
| `private_` | グループとその他のユーザーの権限を外す | `dot_config/private_atuin/` |
| `executable_` | 実行権限を付ける | `dot_local/bin/executable_zshfn` |
| `symlink_` | 通常のファイルの代わりにシンボリックリンクを作る | `dot_config/claude/skills/symlink_research.tmpl` |
| `run_` | 配置せずに、スクリプトとして実行する（第2章） | `.chezmoiscripts/` の各ファイル |
| 末尾の `.tmpl` | 中身をテンプレートとして展開してから配置する | `dot_config/git/config.tmpl` |

テンプレートは Go の `text/template` で書きます[[2]](#ch01-ref-2)。同じソースから、マシンごとに違う中身を作るための仕組みです。テンプレートが「このマシンは何か」を判断するには、材料になる値が要ります。この本では、その値をマシンデータと呼びます。

マシンデータは、設定ファイル `~/.config/chezmoi/chezmoi.toml` の `[data]` の表です。設定ファイルは、`chezmoi init` が設定テンプレート `.chezmoi.toml.tmpl` を展開して作ります[[3]](#ch01-ref-3)。テンプレートからは、`.myComputer.isWSL2` のように、表の名前とキーで読めます。表ごとの中身は次のとおりです。

| 表 | 中身 |
|---|---|
| `.myComputer` | OS とアーキテクチャの真偽値、WSL2 かどうか、会社のマシンかどうか、コミットに署名するかどうか |
| `.wsl` | WSL2 のディストリビューション名、Windows のホーム、`win32yank.exe` のパス |
| `.pypoetry` | Poetry の仮想環境の置き場と、zsh などが使う Python の仮想環境の場所 |
| `.firefox`、`.vscode` | Firefox のプロファイルと、VS Code のユーザー設定フォルダー |
| `.xdg` | XDG の基本ディレクトリ |

マシンデータについて、保証されることとされないことを次の表に示します。

| 項目 | 保証 |
|---|---|
| どのマシンの設定ファイルにも、同じ表がある | される。WSL2 でないマシンにも `.wsl` があり、値は空文字列 |
| 記録にないキーを読んだテンプレートは、エラーで止まる | される |
| `chezmoi apply` のたびに、マシンデータを求め直す | されない。`chezmoi init` のときの値を使う |
| `lookups.toml` を変えると警告が出る | されない。警告の対象は `.chezmoi.toml.tmpl` だけ |
| `.chezmoiignore` に足したファイルは、配置先から消える | されない。消すには `.chezmoiremove` か、消すスクリプトを使う |

<a id="ch01-why"></a>

### 1.2 なぜマシンデータが必要か

このリポジトリは、ひとつのソースから macOS、素の Linux、WSL2、Termux、Windows のホームを作ります。テンプレートが知りたいことの多くは、chezmoi の変数 `.chezmoi.os` だけでは分かりません。

WSL2 がその例です。WSL2 の中で動く chezmoi にとって、OS は `linux` です。一方で、端末、ブラウザ、エディタは Windows のアプリで、`C:\Users\<ユーザー名>` から設定を読みます[[4]](#ch01-ref-4)。このリポジトリは、Windows のホームを `cmd.exe` に `%USERPROFILE%` を表示させて求めます[[5]](#ch01-ref-5)。

以前は、このデータを作るテンプレートが `dot_config/chezmoi/` の下に、普通の配置ファイルとして置かれていました。そのため `chezmoi init` は設定ファイルを作らず、新しいマシンでの最初の適用は、途中で `map has no entry for key "myComputer"` というエラーで止まりました。データにキーを足すたびに、`chezmoi apply` を2回実行する必要もありました。設定テンプレートをソースディレクトリの直下に移してからは、`chezmoi init --apply` が1回で終わります[[6]](#ch01-ref-6)。

マシンデータの仕組みは、次の5つの課題に答えます。

| 課題 | 答える仕組み | 節 |
|---|---|---|
| ほかのテンプレートより先に、マシンの種類を決める | 設定テンプレートと `chezmoi init` | [2.1](#ch01-init) |
| マシンごとに違う値を、テンプレートを書き換えずに足す | `lookups.toml` の表と `lookup` | [2.2](#ch01-lookup) |
| 値が足りないときに、空の値のまま進まない | `missingkey=error` と、常にある表 | [2.3](#ch01-missingkey) |
| そのマシンで使わないファイルを置かない | `.chezmoiignore` | [2.4](#ch01-ignore) |
| 管理をやめたファイルを、配置済みのマシンから消す | `.chezmoiremove` と、消すスクリプト | [2.5](#ch01-remove) |

<a id="ch01-big-picture"></a>

### 1.3 全体像

WSL2 かどうか、Windows のホーム、マシンごとのパスは、`chezmoi init` のときに求めて `chezmoi.toml` に書きます。`chezmoi apply` は、その記録と `.chezmoidata/` のファイルを読んでテンプレートを展開し、ホームディレクトリに配置します（図1-1）。

```mermaid
flowchart LR
  L[".chezmoidata/lookups.toml"] -->|"include"| T[".chezmoi.toml.tmpl"]
  T -->|"chezmoi init"| C["chezmoi.toml<br>（マシンデータ）"]
  C -->|"毎回読む"| A["chezmoi apply"]
  D[".chezmoidata/*.toml"] -->|"毎回読む"| A
  L -->|"毎回読む（.lookups）"| A
  A -->|".chezmoiignore で外す<br>.chezmoiremove で消す"| H["ホームディレクトリ"]
```

**図1-1**　マシンデータが作られてから、ファイルが配置されるまで

<a id="ch01-basics"></a>

## 2. 基本：記録、表、除外、削除

<a id="ch01-init"></a>

### 2.1 設定テンプレートと chezmoi init

`chezmoi init` は、ソースディレクトリの直下にある `.chezmoi.toml.tmpl` を展開し、設定ファイルを作ります[[3]](#ch01-ref-3)。このとき、`.chezmoidata/` のファイルはまだ読まれていません[[7]](#ch01-ref-7)。そこで設定テンプレートは、`lookups.toml` を `include` で文字列として読み、`fromToml` で表に変えます[[8]](#ch01-ref-8)。

設定テンプレートは、マシンの種類を次のように判定します。

- WSL2：OS が `linux` で、カーネルのリリース名に大文字小文字を問わず `microsoft` が含まれていれば、WSL2 と判定します[[9]](#ch01-ref-9)。WSL1 では確かめていません。chezmoi は、Linux ではカーネルの情報を `.chezmoi.kernel` として渡します[[10]](#ch01-ref-10)。
- 会社のマシン：環境変数 `IS_COMPANY_MACHINE` が `true` のときだけ、`isCompanyMachine` が `true` になります[[11]](#ch01-ref-11)。この変数は、`chezmoi init` を実行するシェルで設定してください。
- OS とアーキテクチャ：`.chezmoi.os` と `.chezmoi.arch` から、`isDarwin` や `isArm` などの真偽値を作ります[[11]](#ch01-ref-11)。

記録した値は、`chezmoi init` を実行し直すまで変わりません。設定ファイルの `isWSL2` だけを書き換えると、配置されるファイルの組み合わせも変わります（[4.6節](#ch01-hands-ignore)）。chezmoi は、WSL2 かどうかを適用のたびには調べないからです。

<a id="ch01-lookup"></a>

### 2.2 lookups.toml の表と lookup

マシンごとに違う値は、`.chezmoidata/lookups.toml` に書きます。項目ごとに、既定値の `default` と、マシンごとの行を並べた `table` があります。たとえば、コミットに署名するかどうかを決める `gitSign` は、既定値が `"true"` で、Termux（`android`）の行だけが `"false"` です。署名には、`$GNUPGHOME` に取り込んだ GPG の鍵が要ります。鍵のないマシンではすべてのコミットが `gpg failed to sign the data` で失敗するので、そのマシンには `"false"` の行を足します[[12]](#ch01-ref-12)[[13]](#ch01-ref-13)。行は、項目の `table` に `"OS/ホスト名/ユーザー名" = "値"` の形で書きます。キーは `OS/ホスト名` や `OS` だけでもかまいません。

行を選ぶのは `.chezmoitemplates/lookup` です。このテンプレートは、`OS/ホスト名/ユーザー名`、`OS/ホスト名`、`OS` の3つのキーをこの順に作り、表に最初に見つかったキーの値を返します。どのキーもなければ `default` を返します[[14]](#ch01-ref-14)。このマシンのキーは、`chezmoi execute-template '{{ .chezmoi.os }}/{{ .chezmoi.hostname }}/{{ .chezmoi.username }}'` で表示できます。ただし WSL2 では、Firefox と VS Code の表だけ、先頭の OS が `windows` になります。

Go のテンプレートでは関数を定義できないので、chezmoi の `includeTemplate` で `.chezmoitemplates/` のテンプレートを実行し、結果を文字列で受け取ります[[15]](#ch01-ref-15)。呼ばれたテンプレートには渡したデータしか見えないため[[16]](#ch01-ref-16)、呼ぶ側は `.chezmoi` と表を `dict` にまとめて渡します。

`.chezmoitemplates/lookupPath` は、`lookup` で引いた相対パスを基準のディレクトリにつなげます。`default` が空でなければ、行がないときも `default` をつなげて返します（`monorepoDir` がその例です）。行がなく `default` も空のとき、または基準のディレクトリが空のときは、空文字列を返します。基準のディレクトリだけや相対パスだけを返すと、存在はするが間違ったディレクトリになるからです。`default` が空の項目なら、呼ぶ側は結果が空かどうかで「このマシンでは設定していない」と判断できます[[17]](#ch01-ref-17)。

WSL2 では、Firefox と VS Code の表を `windows` の行として引き、Windows のホームにつなげます。この2つは Windows のアプリだからです[[18]](#ch01-ref-18)。この2つの表で WSL2 だけに効かせる行は、`windows/<ホスト名>/<Linux のユーザー名>` というキーで書きます[[19]](#ch01-ref-19)。

monorepo の置き場所も、表で決めます。monorepo は、zsh の Python 関数などが使う別のリポジトリです。値はホームからの相対パスで、`.chezmoitemplates/monorepoDir` がホームにつなげます。monorepo のパスを使うテンプレートは、すべてこのテンプレートを呼びます。以前は各テンプレートがパスを自分で書いていたため、表の行を変えても、`setup.sh` の clone 先しか変わりませんでした[[20]](#ch01-ref-20)。

<a id="ch01-missingkey"></a>

### 2.3 missingkey=error と、常にある表

chezmoi は、テンプレートを Go の `text/template` の `missingkey=error` で実行します。存在しないキーを読むと、書き間違いを含めてエラーになります[[2]](#ch01-ref-2)。このリポジトリの設定テンプレートも、同じ値を `[template]` の `options` に書いています[[21]](#ch01-ref-21)。

その結果、設定ファイルにないキーを読むテンプレートは、`chezmoi apply` をその場で止めます。空の値のまま展開を続けて、壊れた設定を配置することはありません（[4.5節](#ch01-hands-missing)）。

このリポジトリは、この動作に合わせて2つの決まりを守っています。

1. `[data.wsl]` の表は、どのマシンにもあります。WSL2 でなければ、値はすべて空文字列です[[22]](#ch01-ref-22)。テンプレートは、`isWSL2` を先に調べなくても `.wsl.windowsHome` を読めます。
2. 設定テンプレートに新しいキーを足しても、それより前に作った `chezmoi.toml` にはそのキーがありません。そのマシンでキーを読むと、`chezmoi init` を実行し直すまで `chezmoi apply` が止まります。そのため、`chezmoi init` なしで効かせたい値は、`.myComputer` に入れずに、テンプレートが `.lookups` から直接引きます。Windows 側の適用を止める `deferToWSL` がその例です（第9章）[[23]](#ch01-ref-23)。

<a id="ch01-ignore"></a>

### 2.4 .chezmoiignore で外す

`.chezmoiignore` は、配置しないファイルのパターンを並べたファイルです。名前に `.tmpl` がなくても、テンプレートとして展開されます。パターンは、ソースのパスではなく配置先のパス（`.config/wezterm` など）と比べます[[24]](#ch01-ref-24)。

このリポジトリの `.chezmoiignore` には、主に3種類の行があります。

- リポジトリのためのファイル：`MODULE.bazel` と `tools` は保守用です。`brewfiles` は `Brewfile.tmpl` が `include` し、`pkgfiles` は `setup.sh` がリポジトリから読み、`skills` はシンボリックリンクで `~/.config/claude/skills` に届きます。どれも、そのままの形ではホームに置きません[[25]](#ch01-ref-25)。各ディレクトリの `README.md` もホームに置きません[[26]](#ch01-ref-26)。
- OS で分けるファイル：`.glzr`（GlazeWM と Zebar）は Windows にだけ、`Library` は macOS にだけ、`.termux` は Termux にだけ置きます[[27]](#ch01-ref-27)[[28]](#ch01-ref-28)[[29]](#ch01-ref-29)。`setup.sh` と `setup.ps1` は、Windows かどうかで分けます[[30]](#ch01-ref-30)。
- WSL2 で分けるファイル：WSL2 では、`.config/wezterm`、`.config/vscode`、`.config/firefox` を Linux のホームに置きません[[31]](#ch01-ref-31)。これらのアプリは Windows で動き、別のスクリプトがソースから Windows のホームにコピーするからです（第9章）[[32]](#ch01-ref-32)。反対に、`pbcopy` と `pbpaste` の代用品は、WSL2 と Termux にだけ置きます。macOS では本物が `/usr/bin` にあり、代用品がそれを隠してはいけないからです[[33]](#ch01-ref-33)。

条件には、主に `.chezmoi.os` と、記録された `.myComputer.isWSL2` を使います。ホスト名で分ける行もあります。ディレクトリは、ディレクトリそのもの（`tools`）と中身（`tools/**`）の2行で書いています。

<a id="ch01-remove"></a>

### 2.5 .chezmoiremove で消す

chezmoi は、管理をやめただけのファイルを配置先から消しません[[34]](#ch01-ref-34)。ソースからファイルを消しても、`.chezmoiignore` に足しても、ホームにあるファイルは残ります（[4.6節](#ch01-hands-ignore)）。

`.chezmoiremove` には、消すファイルを書きます[[35]](#ch01-ref-35)。パスは `.chezmoiignore` と同じく、配置先からの相対パスです[[36]](#ch01-ref-36)。`chezmoi apply` は、ここに書かれたファイルやディレクトリを、適用のたびに消します。あとから同じパスに置いたファイルも、次の適用で消えます。このリポジトリでは各項目の上に、管理をやめた理由をコメントで残しています。

この性質が困る場合は、消すスクリプトを書きます。たとえば、手書きの補完定義を生成したものに置き換えたときは、`.chezmoiremove` を使うと生成したものまで毎回消えてしまいます。そこで、生成の印がないファイルだけを、マシンごとに1回だけ消す `run_once_` のスクリプトを使っています（第2章）[[37]](#ch01-ref-37)。

<a id="ch01-details"></a>

## 3. 詳細：WSL2 の判定と、値が決まるとき

<a id="ch01-wsl"></a>

### 3.1 WSL2 で Windows 側の値を求める

WSL2 のとき、設定テンプレートは次の値を `[data.wsl]` に書きます[[5]](#ch01-ref-5)[[38]](#ch01-ref-38)。

| キー | 求め方 |
|---|---|
| `distro` | 環境変数 `WSL_DISTRO_NAME` |
| `windowsHome` | `cmd.exe` で `%USERPROFILE%` を表示し、`wslpath -u` で WSL2 のパスに変える |
| `windowsUser` | `windowsHome` の最後の部分 |
| `win32yank` | 候補のうち、最初に存在した `win32yank.exe` |

設定テンプレートは、`cmd.exe` を絶対パスで、`/mnt/c` に移ってから呼びます。絶対パスにするのは、WSL の設定が `appendWindowsPath=false` だと Windows のフォルダーが PATH に入らないからです。`/mnt/c` に移るのは、`cmd.exe` が UNC のパスを作業ディレクトリにできないからです。Windows との連携（interop）が切られていると、`cmd.exe` は動かず、`windowsHome` は空文字列になります。そのときも `chezmoi init` は失敗しませんが、Firefox と VS Code の表は Linux の行で引かれます（[4.7節](#ch01-debug)）[[4]](#ch01-ref-4)[[18]](#ch01-ref-18)。

<a id="ch01-timing"></a>

### 3.2 値が決まるとき

テンプレートが読む値は、決まるときで3つに分かれます。

| 値 | 決まるとき | 変えたあとにすること |
|---|---|---|
| マシンデータ（`.myComputer`、`.wsl`、`.pypoetry`、`.firefox`、`.vscode`、`.xdg`） | `chezmoi init` | `chezmoi init` |
| `.chezmoidata/` の値（`.catppuccin`、`.git`、`.github`、`.lookups` など） | chezmoi のコマンドを実行するたび | なし |
| テンプレートが `.lookups` から直接引く値（`monorepoDir`、`deferToWSL`） | chezmoi のコマンドを実行するたび | なし |

`.chezmoidata/` には5つのファイルがあります。これらはテンプレートの処理が始まる前に読まれ、データのいちばん上の階層にまとめられます[[7]](#ch01-ref-7)。テーマの色を集めた `catppuccin.toml` や、GitHub のリポジトリ名を集めた `github.toml` は、書き換えた次のコマンドから使われます[[39]](#ch01-ref-39)。`catppuccin.toml` では [4.4節](#ch01-hands-timing) で試します。

`lookups.toml` の値は、使われ方によって決まるときが違います。設定テンプレートが読んで記録した値（`gitSign` や VS Code のパスなど）は、`chezmoi init` まで変わりません。一方で、`lookups.toml` は `.lookups` として毎回読まれるので、テンプレートが直接引く値はすぐに変わります。同じ編集が `gitSign` には届かず、`monorepoDir` にはすぐ届きます（[4.4節](#ch01-hands-timing)）。monorepo の置き場所を変えたら、`chezmoi init` も実行してください。`zshPythonVenv` の行がないマシンでは、zsh が使う仮想環境の場所 `.pypoetry.zshPythonDir` は、`chezmoi init` のときの monorepo の場所から求めた値のままだからです[[40]](#ch01-ref-40)。

<a id="ch01-reinit"></a>

### 3.3 chezmoi init を実行し直すとき

前回の `chezmoi init` のあとで `.chezmoi.toml.tmpl` が変わると、chezmoi は次の警告を出します。この警告は設定の `warnings.configFileTemplateHasChanged` で切り替えられ、既定では出ます[[41]](#ch01-ref-41)。

```text
chezmoi: warning: config file template has changed, run chezmoi init to regenerate config file
```

警告は `chezmoi status` や `chezmoi apply` で出ますが、`chezmoi managed` では出ません。展開した結果が変わらない編集、たとえばテンプレートの中にコメントを足しただけでも、警告は出ます（[4.4節](#ch01-hands-timing)）。

`lookups.toml` の編集では、記録される値が変わっても警告は出ません。次の表の操作のあとは、警告がなくても `chezmoi init` を実行してください。

| 操作 | 古いままになる値 |
|---|---|
| `lookups.toml` の表を書き換えた | 表から作る値（`gitSign`、Firefox と VS Code のパスなど） |
| monorepo で初めて `uv sync` を実行した | `.pypoetry.zshPythonDir`。`zshPythonVenv` の行から値が決まらないマシンでは、`chezmoi init` のときに `.venv/bin/activate` があった場合だけ記録される（Windows では記録しない）[[42]](#ch01-ref-42) |
| `IS_COMPANY_MACHINE` を変えた | `.myComputer.isCompanyMachine` |
| WSL2 で `cmd.exe` が動くようになった | `.wsl.windowsHome`、`.wsl.windowsUser`、Firefox と VS Code のパス |
| `XDG_CONFIG_HOME`、`XDG_DATA_HOME`、`XDG_CACHE_HOME` を変えた | `.xdg.*`。設定されていなければ `~/.config` などの既定値になる[[43]](#ch01-ref-43) |

<a id="ch01-hands-on"></a>

## 4. 動かして確かめる：使い捨てのホームで試す

<a id="ch01-hands-setup"></a>

### 4.1 使い捨てのホームを用意する

この部の手順は、一時ディレクトリに clone したソースと、空のホームディレクトリを使います。同じ手順を [`checks/01-machine-data.sh`](../.book/checks/01-machine-data.sh) にまとめてあり、リポジトリの中で `bash docs/book/.book/checks/01-machine-data.sh` を実行すると、すべてを一度に確かめられます。

1. 環境変数の変更を元のシェルに残さないように、新しい bash を開いてください。

   ```sh
   bash
   ```

2. リポジトリの中で、次を実行してください。clone されるのは、コミット済みの内容です。

   ```sh
   T=$(mktemp -d)
   git clone -q "$(git rev-parse --show-toplevel)" "$T/src"
   export HOME="$T/home"
   export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
   export XDG_CACHE_HOME="$HOME/.cache" XDG_STATE_HOME="$HOME/.local/state"
   unset IS_COMPANY_MACHINE
   mkdir -p "$HOME"
   cfg="$XDG_CONFIG_HOME/chezmoi/chezmoi.toml"
   cm() {
     chezmoi --source "$T/src" --destination "$HOME" --no-tty --no-pager \
       --color=false --progress=false "$@"
   }
   ```

3. 試し終わったら、一時ディレクトリを消して、元のシェルに戻ってください。

   ```sh
   rm -rf "$T"
   exit
   ```

設定ファイルは、4.2節の `cm init` で作ります。4.3節から先の節だけを試すときも、先に `cm init` を実行してください。

> [!WARNING]
> この部では、`cm apply` と `cm status` に必ず `--exclude=scripts,externals` を付けてください。WSL2 では、`HOME` を変えても `.wsl.windowsHome` は本物の Windows のホームを指します。スクリプトの中には、そこにファイルを書くものがあります[[44]](#ch01-ref-44)。

<a id="ch01-hands-data"></a>

### 4.2 マシンデータを確かめる

```sh
cm init
cm execute-template '{{ .myComputer.isLinux }} {{ .myComputer.isWSL2 }} {{ .myComputer.isCompanyMachine }} {{ .wsl.distro | ne "" }}'; echo
```

```text
true true false true
```

4つの値は、Linux か、WSL2 か、会社のマシンか、ディストリビューション名があるかです。`IS_COMPANY_MACHINE` を消したので、3つ目は `false` です。この出力は WSL2 のものです。WSL2 でない Linux なら、`true false false false` になります。

判定のもとになったカーネルのリリース名も表示できます。`.chezmoi.kernel` は Linux でだけ使えるので、macOS と Windows ではこのコマンドはエラーになります[[10]](#ch01-ref-10)。

```sh
cm execute-template '{{ .chezmoi.kernel.osrelease }}'; echo
```

```text
6.18.58.1-microsoft-standard-WSL2
```

`IS_COMPANY_MACHINE` は、`chezmoi init` のときにだけ読まれます。

```sh
IS_COMPANY_MACHINE=true cm init
cm execute-template '{{ .myComputer.isCompanyMachine }}'; echo
cm init
cm execute-template '{{ .myComputer.isCompanyMachine }}'; echo
```

```text
true
false
```

`IS_COMPANY_MACHINE` なしで `cm init` を実行し直すと、`false` に戻ります。

<a id="ch01-hands-lookup"></a>

### 4.3 表の引き方を確かめる

`lookup` に、架空のマシンの `.chezmoi` を渡します。

```sh
cat > "$T/lookup.tmpl" <<'EOF'
{{- $t := dict "darwin/h/u" "A" "darwin/h" "B" "darwin" "C" -}}
{{- range list (list "darwin" "h" "u") (list "darwin" "h" "v") (list "darwin" "g" "u") (list "linux" "h" "u") -}}
{{- $c := dict "os" (index . 0) "hostname" (index . 1) "username" (index . 2) -}}
{{ printf "%-13s" (printf "%s/%s/%s" (index . 0) (index . 1) (index . 2)) }} -> {{ includeTemplate "lookup" (dict "chezmoi" $c "table" $t "default" "D") }}
{{ end -}}
EOF
cm execute-template --file "$T/lookup.tmpl"
```

```text
darwin/h/u    -> A
darwin/h/v    -> B
darwin/g/u    -> C
linux/h/u     -> D
```

ユーザー名まで合えば `A`、ホスト名まで合えば `B`、OS だけ合えば `C` です。表に OS の行がなければ、既定値の `D` になります。

`default` を渡さなければ、`lookupPath` は、行がないときも、基準のディレクトリが空のときも、空文字列を返します。

```sh
cat > "$T/lookuppath.tmpl" <<'EOF'
{{- $os := .chezmoi.os -}}
miss:       {{ includeTemplate "lookupPath" (dict "chezmoi" .chezmoi "base" "/b" "table" (dict)) | quote }}
empty base: {{ includeTemplate "lookupPath" (dict "chezmoi" .chezmoi "base" "" "table" (dict $os "x")) | quote }}
hit:        {{ includeTemplate "lookupPath" (dict "chezmoi" .chezmoi "base" "/b" "table" (dict $os "x")) | quote }}
EOF
cm execute-template --file "$T/lookuppath.tmpl"
```

```text
miss:       ""
empty base: ""
hit:        "/b/x"
```

<a id="ch01-hands-timing"></a>

### 4.4 値が決まるときを確かめる

`catppuccin.toml` の色と、`lookups.toml` の `gitSign` と `monorepoDir` を書き換えます。`chezmoi init` は、まだ実行しません。

```sh
sed -i 's/^  mauve = .*/  mauve = "#000000"/' "$T/src/.chezmoidata/catppuccin.toml"
sed -i '/^\[lookups.gitSign\]/,/^\[/s/^  default = "true"/  default = "false"/' "$T/src/.chezmoidata/lookups.toml"
sed -i 's|^  default = "workspace/jack06215/monorepo"|  default = "src/monorepo"|' "$T/src/.chezmoidata/lookups.toml"
cm execute-template '{{ .catppuccin.mocha.mauve }} {{ .myComputer.gitSign }}'; echo
cm execute-template '{{ includeTemplate "monorepoDir" . }}'; echo
```

```text
#000000 true
/tmp/tmp.XXXXXXXXXX/home/src/monorepo
```

`/tmp/tmp.XXXXXXXXXX` の部分は `$T` で、実行のたびに変わります。色と `monorepoDir` はすぐに変わりましたが、記録された `gitSign` は `true` のままです。記録された値は、`chezmoi init` を実行すると変わります。

```sh
cm init
cm execute-template '{{ .myComputer.gitSign }}'; echo
```

```text
false
```

次に、警告が出る条件を確かめます。`lookups.toml` をもう一度書き換えても、警告は出ません。

```sh
sed -i '/^\[lookups.gitSign\]/,/^\[/s/^  default = "false"/  default = "true"/' "$T/src/.chezmoidata/lookups.toml"
cm status --exclude=scripts,externals >/dev/null
```

このコマンドは何も表示しません。設定テンプレートの先頭にコメントを足すと、展開した結果は同じでも、`status` と `apply` が警告を出します。`managed` は出しません。

```sh
sed -i '1s|^|{{- /* edited */ -}}\n|' "$T/src/.chezmoi.toml.tmpl"
cm status --exclude=scripts,externals >/dev/null
cm apply --dry-run --exclude=scripts,externals >/dev/null
cm managed >/dev/null
```

```text
chezmoi: warning: config file template has changed, run chezmoi init to regenerate config file
chezmoi: warning: config file template has changed, run chezmoi init to regenerate config file
```

`cm init` を実行すると、警告は出なくなります。

```sh
cm init
cm status --exclude=scripts,externals >/dev/null
```

<a id="ch01-hands-missing"></a>

### 4.5 キーがないと止まることを確かめる

記録にないキーを読みます。

```sh
cm execute-template '{{ .myComputer.isLaptop }}'; echo "exit=$?"
```

```text
chezmoi: template: arg1:1:14: executing "arg1" at <.myComputer.isLaptop>: map has no entry for key "isLaptop"
exit=1
```

次に、`[data.wsl]` がなかったころの設定ファイルを作って試します。

```sh
sed '/^\[data.wsl\]/,/^\[/{/^\[data.pypoetry\]/!d}' "$cfg" > "$T/old.toml"
cm --config "$T/old.toml" execute-template '{{ .wsl.distro }}'; echo "exit=$?"
```

```text
chezmoi: template: arg1:1:7: executing "arg1" at <.wsl.distro>: map has no entry for key "wsl"
exit=1
```

どちらも終了コードは 1 です。`chezmoi apply` の途中でこのエラーが出たら、読もうとしたキーが、設定ファイルにも `.chezmoidata/` にもないということです。

<a id="ch01-hands-ignore"></a>

### 4.6 除外と削除を確かめる

`isWSL2` だけが違う設定ファイルを2つ作り、配置されるファイルを比べます。

```sh
sed 's/^    isWSL2 = .*/    isWSL2 = true/' "$cfg" > "$T/wsl.toml"
sed 's/^    isWSL2 = .*/    isWSL2 = false/' "$cfg" > "$T/nowsl.toml"
cm --config "$T/wsl.toml" managed | grep -c '^\.config/wezterm'
cm --config "$T/nowsl.toml" managed | grep -c '^\.config/wezterm'
cm --config "$T/wsl.toml" ignored | grep -x '.config/wezterm'
```

```text
0
3
.config/wezterm
```

`isWSL2 = true` のときは、`.config/wezterm` の下は何も配置されず、`chezmoi ignored` に出ます。

ほかの OS での結果は、`--override-data` で `.chezmoi.os` と `isWSL2` を上書きして求めます。Termux の OS 名は `android` です。

```sh
for spec in 'darwin false' 'linux false' 'linux true' 'android false' 'windows false'; do
  set -- $spec; echo "-- $1 isWSL2=$2"
  cm --override-data "{\"chezmoi\":{\"os\":\"$1\"},\"myComputer\":{\"isWSL2\":$2}}" managed |
    grep -E '^(\.config/wezterm|\.glzr|\.termux|Library|\.local/bin/pbcopy|setup\.sh|setup\.ps1)$'
done
```

結果を次の表にまとめます。○は配置、−は除外です。

| 環境 | `.config/wezterm` | `.glzr` | `.termux` | `Library` | `.local/bin/pbcopy` | `setup.sh` | `setup.ps1` |
|---|---|---|---|---|---|---|---|
| macOS | ○ | − | − | ○ | − | ○ | − |
| 素の Linux | ○ | − | − | − | − | ○ | − |
| WSL2 | − | − | − | − | ○ | ○ | − |
| Termux | ○ | − | ○ | − | ○ | ○ | − |
| Windows | ○ | ○ | − | − | − | − | ○ |

この表は、`.chezmoiignore` をその OS の値で展開した結果です。ほかの OS での chezmoi の動作を、すべて再現したものではありません。

最後に、削除を確かめます。`.chezmoiremove` にある `.config/pyproject` と、chezmoi が知らないファイル `notes.txt` を作ってから適用します。`--force` は、確認なしで配置先を書き換えるオプションです。使い捨てのホームの中だけで使ってください。

```sh
mkdir -p "$HOME/.config/pyproject" "$HOME/.config/htop"
echo old > "$HOME/.config/pyproject/config.toml"
echo mine > "$HOME/.config/htop/notes.txt"
cm apply --force --exclude=scripts,externals
ls "$HOME/.config/pyproject" "$HOME/.config/htop"
```

```text
ls: cannot access '/tmp/tmp.XXXXXXXXXX/home/.config/pyproject': No such file or directory
/tmp/tmp.XXXXXXXXXX/home/.config/htop:
htoprc
notes.txt
```

`.config/pyproject` は消え、`notes.txt` は残りました。続けて、ソースからファイルを消した場合と、`.chezmoiignore` に足した場合を試します。

```sh
git -C "$T/src" rm -q dot_config/htop/private_htoprc
cm apply --force --exclude=scripts,externals
ls "$HOME/.config/htop"
printf '.config/eza\n.config/eza/**\n' >> "$T/src/.chezmoiignore"
cm apply --force --exclude=scripts,externals
ls "$HOME/.config/eza"
```

```text
htoprc
notes.txt
theme.yml
```

ソースから消した `htoprc` も、`.chezmoiignore` に足した `theme.yml` も、ホームに残ります。

<a id="ch01-debug"></a>

### 4.7 動かないときの調べ方

| 症状 | 原因 | 調べること、対処 |
|---|---|---|
| `chezmoi apply` が `map has no entry for key "…"` で止まる | 設定ファイルが設定テンプレートより古い。または、テンプレートのキー名の書き間違い | `chezmoi init` を実行して、もう一度 `chezmoi apply` を実行する。直らなければ、エラーに出たファイルとキー名を見直す |
| `warning: config file template has changed` が出る | 前回の `chezmoi init` のあとで `.chezmoi.toml.tmpl` が変わった | `chezmoi init` |
| `lookups.toml` に足した行が効かない。警告も出ない | 表から作る値は、`chezmoi init` のときに記録される。または、行のキーがこのマシンのキーと合っていない | `chezmoi init` のあと、`chezmoi execute-template '{{ .vscode.userDir }}'` のように値を表示して確かめる。テンプレートが読めるデータは、`chezmoi data` で一覧できる。キーは [2.2節](#ch01-lookup) の方法で表示して、行と比べる（WSL2 の Firefox と VS Code の表は、先頭を `windows` に読み替える） |
| `pycli: venv python not found` と表示される | `chezmoi init` のときに monorepo の `.venv` がなかった | monorepo で `uv sync` を実行してから `chezmoi init`[[45]](#ch01-ref-45) |
| WSL2 なのに、Firefox や VS Code のパスが Linux 側を指す | `chezmoi init` のときに `cmd.exe` が動かなかった | `chezmoi execute-template '{{ .wsl.windowsHome }}'` が空なら、`(cd /mnt/c && /mnt/c/Windows/System32/cmd.exe /d /c 'echo %USERPROFILE%')` が Windows のホームを表示するか確かめる。表示したら `chezmoi init` |
| 会社のマシンなのに、会社用の設定が配置されない | `chezmoi init` のときに `IS_COMPANY_MACHINE=true` がなかった | `IS_COMPANY_MACHINE=true chezmoi init` |
| あるファイルがホームに配置されない | `.chezmoiignore` で外されている | `chezmoi ignored \| grep <パス>` |
| 消したはずのファイルがホームに残る | chezmoi は、管理をやめたファイルを消さない | まず `chezmoi managed \| grep <パス>` で、まだ管理しているかを確かめる。出なければ管理をやめたファイルなので、どのマシンでも毎回消してよいなら、配置先のパスを `.chezmoiremove` に書いて `chezmoi apply`。1回だけ、条件付きで消すなら `run_once_` のスクリプトを書く。そのマシンだけの問題なら、手で消す |
| `git commit` が `gpg failed to sign the data` で失敗する | `gitSign` が真だが、GPG の鍵がない | `lookups.toml` の `gitSign` に、そのマシンの `"false"` の行を足して `chezmoi init`[[12]](#ch01-ref-12) |

<a id="ch01-summary"></a>

## まとめ

| 問い | 答え |
|---|---|
| テンプレートは、どうやって WSL2 かどうかを知るのか | `chezmoi init` がカーネルのリリース名から判定し、`chezmoi.toml` に書いた `.myComputer.isWSL2` を読む。適用のたびには調べない（[2.1節](#ch01-init)） |
| 新しいマシンに固有のパスを足すには | `lookups.toml` の表に、`OS/ホスト名/ユーザー名` などのキーで行を足し、`chezmoi init` を実行する（[2.2節](#ch01-lookup)） |
| 記録にないキーを読むとどうなるか | `chezmoi apply` がエラーで止まる。そのため `.wsl` はどのマシンにもあり、`chezmoi init` なしで効く値は `.lookups` から直接引く（[2.3節](#ch01-missingkey)） |
| そのマシンで使わないファイルは、どう外すか | `.chezmoiignore` に配置先のパスを書く。条件には、主に `.chezmoi.os` と、記録された `isWSL2` を使う（[2.4節](#ch01-ignore)） |
| 管理をやめたファイルは消えるか | 消えない。毎回消すなら `.chezmoiremove` に書く。1回だけ、条件付きで消すなら `run_once_` のスクリプトを使う（[2.5節](#ch01-remove)） |
| `lookups.toml` を変えると警告は出るか | 出ない。警告の対象は `.chezmoi.toml.tmpl` だけなので、自分で `chezmoi init` を実行する（[3.3節](#ch01-reinit)） |

<a id="ch01-references"></a>

## 参考資料

- <a id="ch01-ref-1"></a>[1] chezmoi 2.74.2：[`source-state-attributes.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/source-state-attributes.md)
- <a id="ch01-ref-2"></a>[2] chezmoi 2.74.2：[`templates/index.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/templates/index.md)
- <a id="ch01-ref-3"></a>[3] chezmoi 2.74.2：[`special-files/chezmoi-format-tmpl.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/special-files/chezmoi-format-tmpl.md)
- <a id="ch01-ref-4"></a>[4] dotfiles：[`.chezmoi.toml.tmpl` 17〜23行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L17-L23)
- <a id="ch01-ref-5"></a>[5] dotfiles：[`.chezmoi.toml.tmpl` 32〜37行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L32-L37)
- <a id="ch01-ref-6"></a>[6] dotfiles：コミット [`a8b9689`](https://github.com/jack06215/dotfiles/commit/a8b9689ab9e1cc1b2f57b6219c7c0af771559074)
- <a id="ch01-ref-7"></a>[7] chezmoi 2.74.2：[`special-directories/chezmoidata.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/special-directories/chezmoidata.md)
- <a id="ch01-ref-8"></a>[8] dotfiles：[`.chezmoi.toml.tmpl` 14行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L14)
- <a id="ch01-ref-9"></a>[9] dotfiles：[`.chezmoi.toml.tmpl` 24〜27行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L24-L27)
- <a id="ch01-ref-10"></a>[10] chezmoi 2.74.2：[`templates/variables.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/templates/variables.md)
- <a id="ch01-ref-11"></a>[11] dotfiles：[`.chezmoi.toml.tmpl` 139〜152行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L139-L152)
- <a id="ch01-ref-12"></a>[12] dotfiles：[`lookups.toml` 44〜51行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoidata/lookups.toml#L44-L51)
- <a id="ch01-ref-13"></a>[13] dotfiles：コミット [`43ebae4`](https://github.com/jack06215/dotfiles/commit/43ebae480763b3f5016ce9c777f7d243b319cd16)
- <a id="ch01-ref-14"></a>[14] dotfiles：[`lookup` 26〜39行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoitemplates/lookup#L26-L39)
- <a id="ch01-ref-15"></a>[15] dotfiles：[`lookup` 4〜6行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoitemplates/lookup#L4-L6)
- <a id="ch01-ref-16"></a>[16] chezmoi 2.74.2：[`templates/functions/includeTemplate.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/templates/functions/includeTemplate.md)
- <a id="ch01-ref-17"></a>[17] dotfiles：[`lookupPath` 15〜32行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoitemplates/lookupPath#L15-L32)
- <a id="ch01-ref-18"></a>[18] dotfiles：[`.chezmoi.toml.tmpl` 53〜63行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L53-L63)
- <a id="ch01-ref-19"></a>[19] dotfiles：[`lookups.toml` 5〜8行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoidata/lookups.toml#L5-L8)
- <a id="ch01-ref-20"></a>[20] dotfiles：コミット [`50ab3b2`](https://github.com/jack06215/dotfiles/commit/50ab3b2ac9adc65f6db9d5d5b0cba45d6b22ab58)
- <a id="ch01-ref-21"></a>[21] dotfiles：[`.chezmoi.toml.tmpl` 174〜175行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L174-L175)
- <a id="ch01-ref-22"></a>[22] dotfiles：[`.chezmoi.toml.tmpl` 153〜159行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L153-L159)
- <a id="ch01-ref-23"></a>[23] dotfiles：[`run_before_defer-to-wsl.ps1.tmpl` 10〜20行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_before_defer-to-wsl.ps1.tmpl#L10-L20)
- <a id="ch01-ref-24"></a>[24] chezmoi 2.74.2：[`special-files/chezmoiignore.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/special-files/chezmoiignore.md)
- <a id="ch01-ref-25"></a>[25] dotfiles：[`.chezmoiignore` 35〜59行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L35-L59)
- <a id="ch01-ref-26"></a>[26] dotfiles：[`.chezmoiignore` 134〜139行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L134-L139)
- <a id="ch01-ref-27"></a>[27] dotfiles：[`.chezmoiignore` 68〜70行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L68-L70)
- <a id="ch01-ref-28"></a>[28] dotfiles：[`.chezmoiignore` 159〜161行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L159-L161)
- <a id="ch01-ref-29"></a>[29] dotfiles：[`.chezmoiignore` 187〜189行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L187-L189)
- <a id="ch01-ref-30"></a>[30] dotfiles：[`.chezmoiignore` 95〜111行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L95-L111)
- <a id="ch01-ref-31"></a>[31] dotfiles：[`.chezmoiignore` 86〜93行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L86-L93)
- <a id="ch01-ref-32"></a>[32] dotfiles：[`.chezmoiignore` 61〜67行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L61-L67)
- <a id="ch01-ref-33"></a>[33] dotfiles：[`.chezmoiignore` 118〜132行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiignore#L118-L132)
- <a id="ch01-ref-34"></a>[34] dotfiles：コミット [`3068ad7`](https://github.com/jack06215/dotfiles/commit/3068ad7b726e47099dfc402b96d8b2465647cb66)
- <a id="ch01-ref-35"></a>[35] chezmoi 2.74.2：[`special-files/chezmoiremove.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/special-files/chezmoiremove.md)
- <a id="ch01-ref-36"></a>[36] dotfiles：[`.chezmoiremove` 1〜7行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiremove#L1-L7)
- <a id="ch01-ref-37"></a>[37] dotfiles：[`run_once_before_remove-hand-written-carapace-specs.sh.tmpl` 1〜10行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_once_before_remove-hand-written-carapace-specs.sh.tmpl#L1-L10)
- <a id="ch01-ref-38"></a>[38] dotfiles：[`.chezmoi.toml.tmpl` 38〜50行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L38-L50)
- <a id="ch01-ref-39"></a>[39] dotfiles：[`github.toml` 1〜4行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoidata/github.toml#L1-L4)
- <a id="ch01-ref-40"></a>[40] dotfiles：[`lookups.toml` 12〜18行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoidata/lookups.toml#L12-L18)
- <a id="ch01-ref-41"></a>[41] chezmoi 2.74.2：[`configuration-file/warnings.md`](https://github.com/twpayne/chezmoi/blob/v2.74.2/assets/chezmoi.io/docs/reference/configuration-file/warnings.md)
- <a id="ch01-ref-42"></a>[42] dotfiles：[`.chezmoi.toml.tmpl` 102〜118行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L102-L118)
- <a id="ch01-ref-43"></a>[43] dotfiles：[`.chezmoi.toml.tmpl` 160〜173行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoi.toml.tmpl#L160-L173)
- <a id="ch01-ref-44"></a>[44] dotfiles：[`run_onchange_after_push-windows-configs.sh.tmpl` 20〜21行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/.chezmoiscripts/run_onchange_after_push-windows-configs.sh.tmpl#L20-L21)
- <a id="ch01-ref-45"></a>[45] dotfiles：[`pycli.zsh.tmpl` 39〜41行](https://github.com/jack06215/dotfiles/blob/346c3e0b2a76f1ddfe4b3ce88008d764b77b53fc/dot_config/zsh/src/pycli.zsh.tmpl#L39-L41)
