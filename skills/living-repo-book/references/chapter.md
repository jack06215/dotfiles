# Chapter structure

One chapter explains one mechanism, in this order: what it is, why it has this shape, how it normally works, what happens at the edges, how to see it and fix it. A reader who stops halfway should have understood something complete.

## Skeleton

Anchors are written by hand and never renamed, because other chapters link to them. A section the glossary or another chapter links to gets its own anchor, like `chNN-what` below. `NN` is the two-digit chapter id.

```markdown
# 第3章　〇〇の仕組み

[目次](../README.md#章一覧)

適用日：**YYYY-MM-DD**。<repo> のコミット [`abc1234`](…/tree/<40 characters>) と <tool> <version> を対象にします。コマンドの出力は <OS> で取得しました。

**この章のキーポイント**

- 3 to 5 points. Each is a fact the reader can use, not a topic.

**目次**

- Parts 1 to 4, まとめ and 参考資料, linked to their anchors

<a id="chNN-overview"></a>

## 1. 概要：〇〇とは何か、なぜ必要か

<a id="chNN-what"></a>

### 1.1 〇〇とは何か
### 1.2 なぜ〇〇が必要か
### 1.3 全体像

<a id="chNN-basics"></a>

## 2. 基本：…

<a id="chNN-details"></a>

## 3. 詳細：…

<a id="chNN-hands-on"></a>

## 4. 動かして確かめる：…

<a id="chNN-summary"></a>

## まとめ

<a id="chNN-references"></a>

## 参考資料

- <a id="chNN-ref-1"></a>[1] …
```

## What goes in each part

| Part | Holds | Goes wrong when |
|---|---|---|
| 1.1 What | A definition, what it is used for here, and a table of what it guarantees and what it does not | It lists components without saying what they are for |
| 1.2 Why | The problem, ideally a real failure from the history; what the obvious approach costs; a table of the challenges this design answers, each linked to its section | It is missing or invented, and part 2 starts out of nowhere |
| 1.3 Big picture | One figure and the sentence it proves | It previews all of part 2 |
| 2 Basics | One section per challenge in 1.2, in that order. Enough to work with the system day to day | It needs a term that part 3 defines |
| 3 Details | Internal state, failure behavior, exceptions, the odd ones out, a table of settings | Something everyone needs is hidden here |
| 4 Hands-on | Setup in a throwaway place, experiments that show a difference (before/after, with/without), then a symptom table for debugging | It shows a state that never changes, or a command nobody ran |
| まとめ | Questions and answers, one per challenge in 1.2 plus any surprise. Link each to its section | It repeats the key points |

The challenge table in 1.2 is the spine. Part 2 answers it and まとめ asks it back.

The guarantee table is the most useful thing in the chapter for someone debugging, since most confusion is a reader assuming a guarantee that is not there.

## Debugging section

Start from what the reader sees, not from the component:

| 症状 | 原因 | 調べること、対処 |
|---|---|---|
| The exact message, or what is missing | One cause | A command, then the fix |

Give the full command for any repair, show what success looks like, and warn before anything that cannot be undone.

## Figure or table

| Content | Use |
|---|---|
| A decision, a sequence between actors, a path, a state change | A Mermaid figure |
| Kinds, settings, comparisons, anything with rows | A table |
| Up to three short parallel points | A list, or just a sentence |

A figure that is only boxes in a row is a table. Two or three figures are plenty for a 20-minute chapter. Put the caption under the figure (`**図3-1**　…`), number them in order, and refer to each from the text. Explain every table and figure in a sentence: what it shows, not how it is laid out.

Quote Mermaid labels (`A["…"]`), and keep them short enough to read on a phone.

## Citations

`[[3]](#chNN-ref-3)` after the claim it supports. Link code to the chapter's full commit hash with line numbers, so the link keeps showing what the text describes:

```markdown
- <a id="ch03-ref-8"></a>[8] dotfiles：[`restore-nvim-plugins` 24〜25行](https://github.com/o/r/blob/<40 characters>/path#L24-L25)
```

Add `?plain=1` before `#L` for Markdown files. Cite upstream docs at a version tag. List only what you opened.

## Length

`length` in `book.json` counts prose characters, code blocks excluded. Over it, split the chapter or cut a detail. Do not squeeze sentences: the reasons and conditions go first when you do, and they are what the reader came for.
