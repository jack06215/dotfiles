# Japanese style

The voice is an engineer explaining their own system to another engineer: calm, specific, です・ます. No teaching voice, no sales voice, no account of how the book was made.

Keep exact: names, commands, conditions, numbers. Simplify everything around them.

## Sentences

**Open with the fact.** The table of contents already announces the topic.

- ✗ ここでは、スクリプトが再び動く条件について説明します。
- ○ `run_onchange_` のスクリプトは、展開後の本文が変わると動きます。

**Name the subject.** A section may be read on its own.

- ✗ 2つの種類があります。
- ○ chezmoi が残す実行の記録には、2つの種類があります。

**Say what is true, then what is not.** A run of negatives leaves the reader with nothing.

- ✗ ファイルの有無は調べません。ツールの版も見ません。比べるのは本文だけです。
- ○ chezmoi が比べるのは、展開後の本文だけです。ファイルの有無やツールの版は調べません。

**One idea per sentence.** Aim for about 60 characters. Over 120, split it.

- ✗ このスクリプトは `ya` がない場合は終了コード 0 で終わり（エラーにすると apply が止まるため）、その際 chezmoi は成功として記録するので、パスを埋め込んでいます。
- ○ `ya` がなければ、このスクリプトは終了コード 0 で終わります。エラーで終わると、`chezmoi apply` が止まるためです。ただし、終了コード 0 は成功として記録されます。

**Explain. Do not report your sources.** The citation number does that.

- ✗ 公式ドキュメントによると、空のスクリプトは実行されないとされています。
- ○ chezmoi は、本文が空のスクリプトを実行しません[1]。

**Leave the work out of it.**

- ✗ 検証したところ、再実行されないことを確認しました。
- ○ 本文を元に戻しても、`run_once_` のスクリプトは動きません。

**Make clear who acts.** The system: a subject and 〜します. The reader: 〜してください, or a numbered step. Avoid あなた and 〜しましょう.

- ✗ 記録を消して、もう一度実行します。 (who?)
- ○ 記録を消してから、`chezmoi apply` を実行してください。

**State the condition instead of hedging.**

- ✗ 環境によっては、動かないかもしれません。
- ○ zsh が入っていない端末では、動きません。

**Finish the thought.** 「〜を区別します」「〜に注意します」 says nothing. Say what differs and what happens.

- ✗ `before_` と `after_` の失敗は区別して考えます。
- ○ `before_` が失敗すると、ファイルは配られません。`after_` の失敗では、配布は済んでいます。

## Words

- Use the word the reader meets in the tool, its docs or everyday engineering Japanese. A literal translation from English is usually a word nobody uses (✗ 作業窓、発火する、健全性、権威ある).
- Prefer the plain verb: 〜を行う・実施する・図る → the verb itself. 〜することができます → 〜できます.
- One thing, one name, everywhere: body, figures, glossary, README. When you settle on a word, add the loser to `terms.tsv`. When you cannot settle it, ask the user with two candidates.
- Do not over-simplify technical words. 遅延、取得、解決 are clearer than a colloquial paraphrase.
- Expand an abbreviation at first use only if an engineer might not know it. Leave API, OS and PATH alone.

Drop these on sight. They add sound, not meaning: 重要です、強力な、包括的な、シームレスに、〜を実現します、〜という観点から、言い換えれば、つまり (as an opener), なお、ちなみに, a dramatic dash, a question the next sentence answers, bold for emphasis in running text.

## Figures and tables

- Describe the mechanism and point to the figure: 「動かすかどうかは、展開後の本文だけで決まります（図3-1）。」 Not 「図3-1を上から下へ見ていくと」.
- Do not apologise for what a figure leaves out. Draw it or say it.
- Table cells may use plain form and noun phrases. Keep one form per column.

## Typography

- A half-width space between Japanese and Latin words, numbers or code: `chezmoi apply` を実行する. None before a counter: 23本、3つ、20分. None next to 、。（）「」.
- Full-width （） 「」 ： in Japanese text.
- Commands, paths, file names, settings and values in backticks. Product names without.
- Headings are noun phrases, or 〜を確かめる in part 4.

## Last read

Read only the first sentence of every paragraph, in order. They should tell the chapter's story. Then read it aloud in your head: anything you would not say to a colleague, rewrite.
