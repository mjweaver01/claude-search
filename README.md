# claude-search

Search past Claude Code sessions from Terminal, or in a Mac window. Written in [Blood](https://github.com/anomalyco/blood) 0.0.30.

- Terminal: `./claude-search WORDS`, described first below.
- Window: `./make-app.sh`, then double-click `Claude Search.app` in this folder. See [The window](#the-window).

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
~/.local/blood/blood test                          # 78 tests on made-up samples: 46 Terminal, 32 window
~/.local/blood/blood check && ~/.local/blood/blood lint
~/.local/blood/blood build --release -o ./claude-search
./make-app.sh                                      # the window, as Claude Search.app in this folder
```

`workspace.blood` pins `toolchain: "0.0.30"` and lists two packages: this folder (the Terminal tool) and `window/`. `package.blood` declares `ffi: Ffi {}`, which `std.os.mmap_ro` needs because it calls libc.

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

## The window

```sh
./make-app.sh                 # builds Claude Search.app here; nothing is installed elsewhere
open "Claude Search.app"      # or double-click it in Finder
```

| Key | What it does |
|---|---|
| typing | searches again on every key |
| Up, Down, Page Up, Page Down | move the selection; the cursor stays in the box |
| Return | copies `cd … && claude --resume …` and shows "Copied" |
| Cmd+R | reads the sessions again |
| Escape | clears the box; closes the window when the box is empty |
| Cmd+D | switches between light and dark |

The left side lists matches newest first: date, repo, who spoke, and the matching line. The right side shows the whole message. The footer shows matches, sessions searched, and how long the last search took. A prompt that is only in `history.jsonl` says "No session left to resume: nothing copied" on Return.

Between the box and the results is a chart: matches over time, one bar per day or week, each bar split by repo. With an empty box it shows every message. Point at a bar to read its dates and counts. Click a bar to select the newest result from that time. The thin mark under a bar shows where the selected result is. See [The chart](#the-chart).

The window opens light or dark to match the Mac, and checks again on Cmd+R. Cmd+D picks by hand and stays.

The window searches what the Terminal tool searches by default: what I typed, Claude's replies, and old history prompts. It has no `--tools`, no filters, and no live updates. It sees new sessions after Cmd+R.

### Why it is a second package

`window/` is its own package, `claude_search.window`, and depends on this one with `.Path { path: ".." }`. When the window was a second `main` in the same package, the Terminal binary linked AppKit and Metal too. As a workspace member it does not: `./claude-search` links only libSystem.

`window/package.blood` gives `ui` the two things `blood pkg add ui --dry-run` asks for (`allow_ffi`, and one callback by name) and `ui.app` one (`allow_ffi`).

### Reading the window code

Everything is in `window/`. Read in this order.

1. **`main.blood`, top to `main`**: `Msg`, `State`, and the loop. This is the whole design.
2. **`main.blood`, `on`**: what each message does to the state.
3. **`main.blood`, `draw_window` down to `draw_footer`**: what the state looks like on screen.
4. **`corpus.blood`**: `load` reads the sessions into memory, `Corpus.search` searches them.
5. **`chart.blood`**: the numbers behind the chart. Short, and plain Blood with no `ui` in it.
6. **`main_tests.blood`** and **`chart_tests.blood`**: the window driven without a screen. Good for seeing how the pieces meet.
7. **`bench.blood`** and **`shots.blood`**: timing on real sessions, and pictures over made-up ones.

### The Blood ideas it uses

**State.** One struct, `State`, holds everything the window knows: the text in the box, the matches, which one is selected, where the list is scrolled. Nothing else remembers anything. Field defaults (`query: str = ""`) must be constants or literals, which is why `LIST_H` is a constant and not `WINDOW_H - CHROME_H`.

**Messages.** `Msg` is an enum with one case per thing that can happen: `.Typed { text }`, `.Move { by }`, `.Copy`, `.Escape`. The screen never changes the state. It sends a `Msg`, and `on(mut state, move msg, mut cmds)` is the one function that changes it. `mut state` at the call site shows the state can change. `move msg` hands the message over, so `on` can take the `text` out of `.Typed` without copying it.

**Draw.** `draw(win, state, mut v)` declares the whole window from the state each time something changed: `v.col`, `v.row`, `v.field`, `v.text`. It borrows `state` without `mut`, so it cannot change it. Each node has a key (`"root"`, `"q"`, `"results"`). The keys are how `ui` knows a node is the same one as last time, and how `box_id()` names the search box to put the cursor in it. The preview pane's key holds the message number, so choosing another result makes a new pane scrolled to the top.

**Closures.** Children go in a block that receives the view: `v.col("root", box) { mut v => ... }`. Most handlers are just a message to send (`v.on_key(.Down, ui.Mods {}, Msg.Move { by: 1 })`). The wheel handler is a closure, because it has to read `dy` out of the event first. Blood closures are second-class: they are passed down and called, not stored in a struct. That is why handlers send messages: the message is the value that outlives the frame.

**Effects, and why `on` has none.** `on` has no `needs`, so it cannot read a file or touch the clipboard. When it wants either, it writes a note in the state: `state.reload = true`, or `state.copy = command`. The loop in `main` does the work between turns and sends the result back as a message:

```blood
while open {
    if state.reload {
        state.reload = false
        state.corpus = load(state.claude_dir, 1)
        let _ = runner.send(mut state, .Main, .Loaded { took_ns: ... }, on)
    }
    copy_out(mut runner, mut state)
    open = runner.next(mut state, shell, draw, on)
}
```

This was forced by the tests, then turned out to be the clearest shape. `ui.Scene.step_with` would not take `on` while it needed services. With a pure `on`, a test is: send a message, look at the state.

**Long lists.** `draw_results` declares only the rows on screen. `ui.VList` holds the row heights and the scroll position, and `state.list.shown()` gives the first and last visible row. Fifty thousand matches cost the same to draw as twenty. Three things to know:

- `VList` counts in 1/64 of a point. `ui.engine.units(ROW_H)` converts.
- `v.list` does not scroll by itself. The wheel comes in through `v.on_input_masked`, becomes `Msg.Wheel { dy }`, and `on` calls `state.list.scroll_by(dy)`.
- Up and Down change `state.selected`, then `reveal` scrolls just far enough to show it.

The preview pane is different: `v.scroll` handles its own wheel, because one message is small enough to declare whole.

### The title bar

On a Mac the window's own drawing reaches up under the title bar, where the close, minimise and zoom dots are. `clear_titlebar` asks the window how tall that bar is (`window.titlebar_insets().top`, 32 points here) and sends it to `on` as `Msg.Titlebar { top }`. `top_pad` then starts everything 4 points below it, and `fit` takes the same amount off the list. It asks on every turn of the loop, because in full screen the bar is gone and the answer is 0.

### The chart

Read `window/chart.blood` for the numbers, then `draw_chart` in `window/main.blood` for the picture. `chart_tests.blood` shows both at work.

**Counting is separate from drawing.** `Chart` is a struct of plain numbers. Two functions fill it:

- `Chart.over(corpus)` runs once after the sessions are read. It picks the four repos with the most messages, gives each a colour, and sets the time axis: the oldest day, and how long a bar is. A bar is a day until there would be more than 92 bars, then a week, and so on.
- `chart.count(corpus, hits, everything)` runs on each key, inside `search`. It is one loop over the results that adds 1 to `counts[bar * SERIES + series]`.

Because the axis and colours are set once, typing never moves a bar sideways or repaints a repo. Only heights change. `draw` cannot count anything: it borrows the state without `mut`.

**The bars are boxes, not a canvas.** Each bar is a `v.col_ix(bar, ...)` holding, top to bottom:

```blood
v.spacer("room", .Fill, .Fill)                     // takes the room left over
v.rect("series $series", ui.Box { h: .Fixed { pt: height }, style: ink })   // one for each repo in the bar
v.rect("mark", ...)                                // lit under the selected result's bar
```

The columns sit in a `v.row`, and each has `w: .Fill` by default, so they share the width equally. The layout does the arithmetic. The only number `draw_chart` works out is each box's height, in `segment_h`: the tallest bar fills the plot, and a part with anything in it is at least 2 points.

**Styles are made once, above the loop.** `v.style(ui.Style { bg: ... })` returns a small `StyleId`. The loop picks from `inks` and `tops` (the same colours with a rounded top) and makes no new styles.

**The pointer is a message like any other.** After each column comes one `v.on_input_masked` closure with a mask of `.Move`, `.Leave` and `.Down`. It turns them into `Msg.Hover { bar }`, `Msg.Hover { bar: -1 }` and `Msg.Bar { bar }`. The closure captures `bar` from the loop, which is how a column knows its own number. `on` stores `state.hover`, and the next `draw` lights that column and writes `chart.readout(bar)` at the right of the legend line. The columns touch, so the pointer never falls between two.

**A click reuses what the list already does.** `count` remembers `first[bar]`, the newest result in each bar. `Msg.Bar` calls `select` with it, the same function Down and a click on a row use, so scrolling the row into view comes free.

**Colours.** `INK_LIGHT` and `INK_DARK` are the same four hues, stepped for each background, in an order checked for colour-blind readers, plus gray for "other". A colour is never the only way to tell: the legend names each repo with its count, and the readout names them again. Each result row carries its repo's colour as a dot.

**Light and dark.** `ui` has no call for the Mac's setting. `system_dark` reads the Mac's own preferences file and looks for the key `AppleInterfaceStyle`, which is there only in dark mode. It needs `std.sys.Fs`, so it runs in the main loop beside `load` and comes back as `Msg.System { dark }`. `shell` passes the mode to the window's title bar and `theme_of` to everything drawn.

There is no animation. Bars change height in the same frame as the results, which keeps a key to one frame of work.

### Text in memory

The Terminal tool maps every file and scans 140 MB on each run. That is right for one search and wrong for one search per key. At start, and on Cmd+R, `load` reads the files in parallel with `std.tasks.par_map_dynamic`, keeps only the text that can match, and closes every file. On my sessions that is under 1 MB of text out of about 140 MB on disk.

`Corpus.text` is one `str` with all the pieces end to end, newest first. `Corpus.search` looks for the longest word with `claude_search.find_word`, finds which piece that place is in, and checks the other words inside that piece. Matches come out already in order, so there is no sort per key.

A test in `corpus_tests.blood` runs twelve queries through both this and the Terminal tool's `search_in` on the same made-up sessions and expects the same results. `bench.blood` does the same on the real sessions and prints only "same" or "differs".

### Testing without a screen

`main_tests.blood` opens a `ui.Scene` with `ui.FakeShell` and `ui.OutlineText` (text measured without fonts), and sends real inputs: `.Commit { text }`, `.Key { key }`, `.Wheel { x, y, dy }`, `.Down` and `.Up` for a click. The `Fake` struct at the top wraps this so a test reads as typing and looking.

```sh
~/.local/blood/blood run claude_search.window.bench.main          # timings on real sessions, numbers only
~/.local/blood/blood run claude_search.window.shots.main -- OUT   # PNGs of each step, made-up sessions
#   add --light, and --small or --large, for the other mode and sizes
```

### Timings

Measured on 25 session files, about 140 MB, 2,600 messages kept. "×10" lists every file ten times, in memory only. The target was 8 ms from a key to the new results.

| | ×1 | ×10 |
|---|---|---|
| Read the sessions at start | 9–17 ms | 54–58 ms |
| One search, slowest of 12 queries | 0.39 ms | 2.37 ms |
| Key to drawn frame, median | 1.3–1.4 ms | 2.6 ms |
| Key to drawn frame, slowest of 27 | 7.0 ms and 7.5 ms in two runs | 5.1 ms |
| Down held for 300 rows, slowest | 4.4 ms | 3.1 ms |
| Pointer over 200 bars of the chart, slowest | 0.7 ms | 0.5 ms |
| 60 clicks on bars, slowest | 7.7 ms and 2.5 ms in two runs | 3.8 ms |
| Preview of my longest message (17 KB), first frame | 3.9 ms | |

These are with the chart, which on my sessions is 34 bars of a week. Misses: before the chart, one frame of 27 was 8.7 ms in one run, the first key after start; with the chart no run went over. A made-up message of 370 KB took 21.9 ms to show first and 12.4 ms after. Frames were drawn by the real renderer into memory, not to the screen.

## Limits

- The "what counts as mine" rules come from looking at Claude Code 2.1 session files. A new Claude Code version can add record types or flags. The rules are all in `transcript.blood`.
- Bad lines are counted two ways: a line that does not start with `{` and end with `}`, or a line that has every word but fails to parse. A broken line without the words is not parsed, so it is not counted.
- The window holds about 200 MB after start on my sessions, with a peak near 400 MB while reading. Most of it is freed read buffers the allocator has not given back. The text kept is under 1 MB.
- The window needs Cmd+R to see new sessions, and it does not keep tool output, so it has nothing like `--tools`.
- `make-app.sh` signs nothing beyond what the linker does. The app runs on this Mac. It is not made to be sent to another one.
- To match light or dark, the window reads one more file: `~/Library/Preferences/.GlobalPreferences.plist`. It only looks for one key in it. If macOS stops keeping the key there, the window opens light and Cmd+D still works.
- The chart counts messages, not sessions, and a bar's dates are on my clock. The four coloured repos are the busiest overall, so a search that only matches small repos is all gray.
