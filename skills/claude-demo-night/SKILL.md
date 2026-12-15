---
name: claude-demo-night
description: Answer a question about the photos and videos on this phone, from the phone-media catalog in DuckDB.
argument-hint: <question, such as 2026年いちばん写真を撮った日は>
disable-model-invocation: true
---

# Claude demo night

Question: $ARGUMENTS

Answer the question with SQL over the phone-media catalog,
`~/.local/share/phone-media/catalog.duckdb`. dbt builds it from the scans of
the phone's `DCIM`, `Pictures` and `Movies` folders (the monorepo's
`packages/termux/dagster`). This skill is installed only on Termux, because
only the phone has the catalog.

## Step 1: Query the catalog

Send each batch of SQL on stdin to Termux's `duckdb`:

```bash
duckdb -no-agent -readonly ~/.local/share/phone-media/catalog.duckdb <<'SQL'
.mode markdown
select ...;
select ...;
SQL
```

- `-no-agent`: Claude Code sets `AI_AGENT`, which turns on DuckDB's agent
  mode and adds a notice line to the output.
- `-readonly`, and one short process for each batch: dbt rebuilds the catalog
  after each scan, and that build fails with a lock error while another
  process has the file open. Put several statements in one batch rather than
  keeping a session open.
- If the open fails with a lock error, dbt is writing. Tell the user, and ask
  them to run the skill again in a minute.
- Termux's `duckdb` cannot install extensions, so the SQL is core DuckDB only:
  no `spatial`, no `httpfs`.

Step 1 is done when the result answers the question as Step 2 reads it.

## Step 2: Read the question

**Shots** are photos taken with the user's own camera. 「写真を撮った」,
"photos I took" and "my photos" all mean shots:

```sql
where kind = 'photo'
  and camera_model is not null
  and split_part(folder, '/', 1) = 'DCIM'
```

Count shots with `count(distinct sha256)`, because the album folders under
`DCIM`, such as `DCIM/2024-10-05 豊橋マケイン聖地巡礼`, hold copies of
`DCIM/Camera` files. `Pictures` holds downloads and app images (LINE,
Instagram, ChatGPT), some with another person's EXIF. A `DCIM` photo without
`camera_model` is app output, such as `DCIM/Facebook` or `DCIM/Collage`.

**Own videos** are `kind = 'video'` in `DCIM`, without
`DCIM/Screen recordings`. Videos have no `camera_model`.

**Screenshots** are `kind = 'screenshot'`.

If the question means something else, such as every image, use that, and say
in the answer which files you counted.

## The tables

`marts.media_files` has one row for each file on the phone now. It answers
most questions. Run `describe marts.media_files` for the full column list.
What the columns do not say:

- `taken_at` is the capture time, a local time in Asia/Tokyo without a time
  zone. `taken_at::date` is the local day, and `year(taken_at)` the local
  year. `taken_at_source` says where it came from: `exif`, `file_name`, or
  `modified_time`, the least sure.
- `folder` is the scanned folder. A `DCIM` album folder name often holds the
  date and the place of an event.
- `latitude` and `longitude` are null when the file has no position. The
  catalog has no place names. Give the coordinates, and name a place only as
  an approximate guess.
- `path` is relative to `/storage/emulated/0`. To see what a photo shows,
  Read `/storage/emulated/0/<path>`. Read at most 5 photos for one answer.
- `first_seen_at` is when the catalog first saw the file.

Other tables, for the questions that need them:

- `snapshots.file_history`: every version of every file, also deleted files.
  `media_files` has only the files on the phone now, so use this table for
  deleted photos.
- `marts.rename_plan` and `marts.rename_log`: renames of files whose names
  hold a millisecond timestamp.
- `intermediate.int_current_files`: has `scanned_at`, the time of each
  folder's last scan, in UTC.

The catalog knows only the last scan. Get its time in local time with:

```sql
select timezone('Asia/Tokyo', max(scanned_at) at time zone 'UTC') as last_scan
from intermediate.int_current_files;
```

## Step 3: Answer

Answer in the language of the question.

1. The answer first, in one sentence: the day, the number, the file.
2. A small table with the top few rows, so that ties and close runners-up
   show.
3. One line on what you counted (for example: shots, copies counted once),
   and the time of the last scan.
4. The last SQL you ran, in a `sql` code block, so the user can run it again.

If the catalog cannot answer the question, say what it has, and give the
nearest answer that it can give.
