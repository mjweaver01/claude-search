# claude-search

Search past Claude Code sessions from Terminal. Written in [Blood](https://github.com/anomalyco/blood) 0.0.30.

```sh
./claude-search parser json            # every word must match, any case
./claude-search deploy --me --since 2026-12-01
./claude-search "npm install" --tools --repo launchpad --limit 5
```

Each match prints three lines, newest first:

```
2026-12-30 14:05  demo  me
    …one line around the match…
    cd /Users/me/Websites/demo && claude --resume 1234-abcd
```

## What is searched

| Searched by default | Only with a switch | Never |
|---|---|---|
| what I typed | tool calls and results (`--tools`) | system prompts and tool definitions |
| Claude's replies | subagent transcripts (`--subagents`) | reminders injected as user text |
| old prompts in `history.jsonl` | | images, thinking blocks |

- `--me` and `--claude` narrow the search to one speaker. `--me` also turns `--tools` off.
- `--repo NAME` matches part of the session's folder name. `--since DATE` uses my local date.
- A branched session copies messages. Each message is shown once, by its `uuid`, from the most recently written file.
- A prompt from `history.jsonl` is shown only when its session file is gone. It is marked `me (history)` and has no resume command.
- Case is ignored for ASCII letters only: `É` and `é` are different.
- Exit code: 0 for a match, 1 for none, 2 for a bad command line.

The program reads `~/.claude/projects` and `~/.claude/history.jsonl` and nothing else. It writes only to the terminal: no index, no cache, no log. `main` provides no network layer, so nothing under it can open a socket. Lines that are not whole JSON (a session being written right now) are skipped and counted in the last line of output.

## Build and test

```sh
~/.local/blood/blood test                          # 46 tests on made-up samples
~/.local/blood/blood check && ~/.local/blood/blood lint
~/.local/blood/blood build --release -o ./claude-search
```

`package.blood` pins `toolchain: "0.0.30"`. It also declares `ffi: Ffi {}`, which `std.os.mmap_ro` needs because it calls libc.

## Reading the code

Read the files in this order. Each has a `*_tests.blood` beside it.

1. **`main.blood`**: the whole run in one function, `run`. Options, find files, search in parallel, add history, sort, filter, print. Start here.
2. **`options.blood`**: turns command-line words into an `Options` struct. Shows `fails { BadUsage }`, `?`, and `catch`.
3. **`transcript.blood`**: the only file that knows the shape of a session line. `parse_line` turns one JSON line into a `Message` with `Piece`s of text, or `.None` when there is nothing to search. All the "never searched" rules are here: `hides_message`, `INJECTED`, `strip_reminders`.
4. **`match.blood`**: `find_word` (search ignoring case), `has_all_words`, and `snippet` (one safe line of context).
5. **`scan.blood`**: walks `~/.claude/projects`, cuts files into 4 MB `Slice`s, and searches each slice. `search_line` is the hot path.
6. **`output.blood`**: sorting, the `--repo`/`--since`/uuid filters, and the three printed lines.

### How one search runs

1. `session_slices` lists the files and cuts each into slices, so one 48 MB file is spread over many cores.
2. `std.tasks.par_map_dynamic(slices, 1) { slice => search_slice(slice, job) }` runs the slices on a thread pool.
3. `search_slice` maps the file with `std.os.mmap_ro`. Nothing is copied: the slice is a view of the page cache.
4. `search_lines` walks the lines with `std.bytes.find_byte`. A line belongs to the slice it starts in.
5. `search_line` looks for every word in the raw line first. Most lines fail here and are never parsed.
6. Lines that pass go to `parse_line`, which uses `std.json.Cursor` to read fields without building a tree. The words are then checked again in the decoded text of each piece.

### Why `find_word` and not `std.bytes.find`

`std.bytes.find` is exact, and this search ignores case. `find_word` picks the word's rarest letter, asks `std.bytes.find_byte2` for the next place that letter appears in lower or upper case, and compares the whole word there with `std.bytes.eq_ignore_ascii_case`.

### Blood ideas you meet on the way

- **Effects.** `needs { std.sys.Fs }` says a function touches files. `main` decides what exists with `provide { ... }`.
- **Failures.** `fails { E }` is part of the signature. `?` passes a failure up, `catch` handles it, `try f()` gives a `Result`.
- **Borrowing.** Parameters borrow. `mut` lets a function change its argument (`mut found`), `move` hands it over (`move map`).
- **Linear values.** A `std.ReadMap` must be closed on every path. That is why `search_mapped_slice` has no early return between `mmap_ro` and `close`.
- **Contracts.** `find_word` has `requires from <= to && to <= hay.len`.
- **Tests.** `test "..." { assert ... }` blocks live in `*_tests.blood`.

## Limits

- The "what counts as mine" rules come from looking at Claude Code 2.1 session files. A new Claude Code version can add record types or flags. The rules are all in `transcript.blood`.
- Bad lines are counted two ways: a line that does not start with `{` and end with `}`, or a line that has every word but fails to parse. A broken line without the words is not parsed, so it is not counted.
