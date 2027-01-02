# How blood-search works

A walk through the code, in reading order, with the [Blood](https://github.com/anomalyco/blood) ideas each part uses. It is written for someone learning Blood: each section names the files to open and what to look for.

There are two programs in one workspace. The Terminal tool is the package at the top of the repo, with its files in two folders: `claude/` reads and searches sessions, and `terminal/` is the command. A subfolder with no `package.blood` of its own stays in its parent's package and namespace. The window is a second package in `window/` that depends on the first.

This page covers the Terminal tool and the Claude side of the window. The Files side, which shows what takes the space on the disk, has its own page: [files.md](files.md).

- [The Terminal tool](#the-terminal-tool)
- [The window](#the-window)
- [The title bar](#the-title-bar)
- [The chart](#the-chart)
- [Text in memory](#text-in-memory)
- [New sessions by themselves](#new-sessions-by-themselves)
- [Filters](#filters)
- [Memory](#memory)
- [Testing without a screen](#testing-without-a-screen)
- [Timings](#timings)

## The Terminal tool

Read these files in this order. Each has a `*_tests.blood` beside it.

1. **`terminal/main.blood`**: the whole run in one function, `run`. Options, find files, search in parallel, add history, sort, filter, print. Start here.
2. **`terminal/options.blood`**: turns command-line words into an `Options` struct. Shows `fails { BadUsage }`, `?`, and `catch`.
3. **`claude/transcript.blood`**: the only file that knows the shape of a session line. `parse_line` turns one JSON line into a `Message` with `Piece`s of text, or `.None` when there is nothing to search. All the "never searched" rules are here: `hides_message`, `INJECTED`, `strip_reminders`.
4. **`claude/match.blood`**: `find_word` (search ignoring case), `has_all_words`, and `snippet` (one safe line of context).
5. **`claude/scan.blood`**: walks `~/.claude/projects`, cuts files into 4 MB `Slice`s, and searches each slice. `search_line` is the hot path.
6. **`terminal/output.blood`**: sorting, the `--repo`/`--since`/uuid filters, and the three printed lines.

### How one search runs

1. `session_slices` lists the files and cuts each into slices, so one 48 MB file is spread over many cores.
2. `std.tasks.par_map_dynamic(slices, 1) { slice => search_slice(slice, job) }` runs the slices on a thread pool.
3. `search_slice` maps the file with `std.os.mmap_ro`. Nothing is copied: the slice is a view of the page cache.
4. `search_lines` walks the lines with `std.bytes.find_byte`. A line belongs to the slice it starts in.
5. `search_line` looks for every word in the raw line first. Most lines fail here and are never parsed.
6. Lines that pass go to `parse_line`, which uses `std.json.Cursor` to read fields without building a tree. The words are then checked again in the decoded text of each piece.

### Why `find_word` and not `std.bytes.find`

`std.bytes.find` is exact, and this search ignores case. `find_word` picks the word's rarest letter, asks `std.bytes.find_byte2` for the next place that letter appears in lower or upper case, and compares the whole word there with `std.bytes.eq_ignore_ascii_case`.

### Blood ideas in the Terminal tool

- **Effects.** `needs { std.sys.Fs }` says a function touches files. `main` decides what exists with `provide { ... }`.
- **Failures.** `fails { E }` is part of the signature. `?` passes a failure up, `catch` handles it, `try f()` gives a `Result`.
- **Borrowing.** Parameters borrow. `mut` lets a function change its argument (`mut found`), `move` hands it over (`move map`).
- **Linear values.** A `std.ReadMap` must be closed on every path. That is why `search_mapped_slice` has no early return between `mmap_ro` and `close`.
- **Contracts.** `find_word` has `requires from <= to && to <= hay.len`.
- **Tests.** `test "..." { assert ... }` blocks live in `*_tests.blood`.

## The window

### Why it is a second package

`window/` is its own package, `blood_search.window`, and depends on this one with `.Path { path: ".." }`. When the window was a second `main` in the same package, the Terminal binary linked AppKit and Metal too. As a workspace member it does not: `./blood-search` links only libSystem.

`window/package.blood` gives `ui` the two things `blood pkg add ui --dry-run` asks for (`allow_ffi`, and one callback by name) and `ui.app` one (`allow_ffi`).

### Reading order

Everything is in `window/`. Read in this order.

1. **`state.blood`, then `main.blood`**: `Msg`, `State`, and the loop. This is the whole design. The loop also carries the Files side's work, and the `Msg` cases marked "Files:" belong to it: [files.md](files.md) explains those.
2. **`actions.blood`, `on`**: what each message does to the state. It first takes what belongs to every side (the switch, the one search box and the buttons that write into it), then lets the shown side take its messages (`on_files`, or `on_all` for the list of both), and the rest is the Claude side's. How the one box feeds both searches is in [files.md](files.md#one-box-two-searches).
3. **`draw.blood`, `draw_window` down to `draw_footer`**, and **`search_box.blood`** for the words typed in the box: what the state looks like on screen. The top line, the switch and the box, is shared. Below it one side or the other is drawn.
4. **`corpus.blood`**: `Library` reads the sessions into memory and keeps up with them, `Corpus.search` searches them.
5. **`chart.blood`**: the numbers behind the chart. Short, and plain Blood with no `ui` in it.
6. **`main_tests.blood`**, **`chart_tests.blood`** and **`filter_tests.blood`**: the window driven without a screen. Good for seeing how the pieces meet.
7. **`tools/bench.blood`** and **`tools/shots.blood`**: timing on your real sessions, and pictures over made-up ones.
8. **`files_state.blood`**, **`files_draw.blood`**, **`files_tests.blood`** and **`made_up.blood`**: the Files side.
9. **`all.blood`**, **`text.blood`** and **`all_tests.blood`**: the list of files and sessions together, and the lines found inside files.

### Blood ideas in the window

**State.** One struct, `State`, holds everything the window knows: the text in the box, the matches, which one is selected, where the list is scrolled. Nothing else remembers anything. Field defaults (`query: str = ""`) must be constants or literals, which is why `LIST_H` is a constant and not `WINDOW_H - CHROME_H`.

**Messages.** `Msg` is an enum with one case per thing that can happen: `.Typed { text }`, `.Move { by }`, `.Copy`, `.Escape`. The screen never changes the state. It sends a `Msg`, and `on(mut state, move msg, mut cmds)` is the one function that changes it. `mut state` at the call site shows the state can change. `move msg` hands the message over, so `on` can take the `text` out of `.Typed` without copying it.

**Draw.** `draw(win, state, mut v)` declares the whole window from the state each time something changed: `v.col`, `v.row`, `v.field`, `v.text`. It borrows `state` without `mut`, so it cannot change it. Each node has a key (`"root"`, `"q"`, `"results"`). The keys are how `ui` knows a node is the same one as last time, and how `box_id()` names the search box to put the cursor in it. The preview pane's key holds the message number, so choosing another result makes a new pane scrolled to the top.

**Closures.** Children go in a block that receives the view: `v.col("root", box) { mut v => ... }`. Most handlers are just a message to send (`v.on_key(.Down, ui.Mods {}, Msg.Move { by: 1 })`). The wheel handler is a closure, because it has to read `dy` out of the event first. Blood closures are second-class: they are passed down and called, not stored in a struct. That is why handlers send messages: the message is the value that outlives the frame.

**Effects, and why `on` has none.** `on` has no `needs`, so it cannot read a file or touch the clipboard. When it wants either, it writes a note in the state: `state.reload = true`, or `state.copy = command`. The loop in `main` does the work between turns and sends the result back as a message:

```blood
while open {
    if state.reload {
        state.reload = false
        library = Library.new(state.claude_dir)
        let _ = library.refresh()
        state.corpus = library.corpus()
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

## The title bar

On a Mac the window's own drawing reaches up under the title bar, where the close, minimise and zoom dots are. `clear_titlebar` asks the window how tall that bar is (`window.titlebar_insets().top`, 32 points here) and sends it to `on` as `Msg.Titlebar { top }`. `top_pad` then starts everything 4 points below it, and `fit` takes the same amount off the list. It asks on every turn of the loop, because in full screen the bar is gone and the answer is 0.

## The chart

Read `window/chart.blood` for the numbers, then `draw_chart` in `window/draw.blood` for the picture. `chart_tests.blood` shows both at work.

**Counting is separate from drawing.** `Chart` is a struct of plain numbers. Two functions fill it:

- `Chart.over(corpus)` runs once after the sessions are read. It picks the four repos with the most messages, gives each a colour, and sets the time axis: the oldest day, and how long a bar is. A bar is a day until there would be more than 92 bars, then a week, and so on.
- `chart.count(corpus, hits, what)` runs on each key, inside `search`. It is one loop over the results that adds 1 to `counts[bar * SERIES + series]`.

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

## Text in memory

The Terminal tool maps every file and scans all of them on each run, which can be hundreds of megabytes. That is right for one search and wrong for one search per key. The window reads the files once, keeps only the text that can match, and closes every file. On one real history that was under 1 MB of text out of about 150 MB on disk: most of a session file is tool output and bookkeeping.

Reading is in `window/corpus.blood`, in three layers:

1. **`read_slice_lines`** opens one file, reads one 4 MB slice of it in chunks of 256 KB, and closes it. `std.tasks.par_map_dynamic` runs the slices on a thread pool.
2. **`LineReader.feed`** cuts the chunks into lines. A line that ends in a later chunk waits in `pending`. Each whole line goes to `keep_line`, which uses the Terminal tool's own `parse_line` and keeps the text in a `Part`.
3. **`merge`** sorts the messages of all parts newest first, drops the copies a branched session makes, and lays the text end to end in one `str`, `Corpus.text`.

`Corpus.search` looks for the longest word with `blood_search.find_word`, finds which piece that place is in, and checks the other words inside that piece. Matches come out already in order, so there is no sort per key.

A test in `corpus_tests.blood` runs twelve queries through both this and the Terminal tool's `search_in` on the same made-up sessions and expects the same results. `bench.blood` does the same on your real sessions and prints only "same" or "differs".

## New sessions by themselves

Claude Code only ever adds lines to the end of a session file. So the window does not read files again: it reads what was added.

**`Library` remembers what was read.** For each file it keeps a `Known`: the path, the length, the time it was written, and `done`, the place just after the last whole line read. `Library.refresh` lists the session folders and compares:

- A file with the same length and time is skipped. On most looks that is every file, and the look ends having read nothing.
- A file that grew gets one new slice, from `done` to its new end. That slice is read like any other and its `Part` is added to the rest.
- A new file is read whole.
- A file that went away, shrank, or changed without growing cannot be patched. Then everything is read again.

**A half-written last line waits.** Claude Code may be in the middle of writing a line when the window looks. `LineReader` keeps a line only when it has seen its newline. `Part.done` is where the unfinished line starts, so the next look reads that line again from its first byte. Before this, a half line was counted as a bad line and its second half was lost.

**The loop looks, not a timer.** `runner.next` waits for something to happen. `runner.set_idle_wait_ms(1000)` makes it give up waiting after a second, and the loop in `main` then checks whether two seconds have passed:

```blood
if state.ready && (state.look || std.perf.now_ns() - looked_ns >= LOOK_NS) {
    looked_ns = std.perf.now_ns()
    if library.refresh() {
        let anchor = state.anchor()
        state.corpus = library.corpus()
        let _ = runner.send(mut state, .Main, .Refreshed { anchor }, on)
    }
}
```

The first version used `sh.every("look", ...)`, a timer that sends a message. Every message is followed by a draw, so the window drew a frame every two seconds for nothing, and the renderer never let go of its drawing memory. Looking from the loop sends a message only when something changed.

**Nothing on screen jumps.** After a refresh every message has a new number, so "result 15 is selected" no longer means anything. `State.anchor` names the selected result by things that stay the same: its time, its session, and which piece matched. `refresh` in `main.blood` searches again, finds that result in the new list, and moves the scroll position by as many rows as arrived above it. The preview pane's key is built the same way (`pane_key`), so `ui` keeps its scroll position too. The chart keeps its colours through `Chart.keeping`, which hands the old names back in before ranking the rest.

## Filters

**The box is the only place a filter lives.** `split_box` first takes out what only the files search understands (a size, `type:`, `text:on`) and turns `in:NAME` into `repo:NAME`. `read_query` splits the rest into words to find and a `Filter { who, repo, since }`. There is no second copy of the filters in the state that could disagree with the box.

**A chip is a function and a message.** `chip(mut v, key, label, style, move msg)` declares a small rounded row with `v.on_click(move msg)` in it. A click sends `Msg.Toggle { prefix, value }`. `on` calls `toggled`, a plain function from text to text, which puts `by:me` at the front of the box or takes it out. Then it searches, and the next `draw` lights the chip because `state.filter.who` says so. Blood closures cannot be stored, so this is how a button is made: the thing that outlives the frame is the message.

**Filters go in front.** After the program changes its text, the field leaves the cursor at the end. With filters in front, the end is still where the words are, so typing carries on. With no words, `toggled` leaves a space after the filter for the same reason.

**The search checks filters per piece.** `Corpus.search` asks `passes` before it checks the other words. The repo check is worked out once per search for each folder, in `places_in`, not once per message. With no words at all, `Corpus.browse` lists the first piece of every message that passes.

**Same answers as the Terminal tool.** `corpus_tests.blood` runs six filter combinations times twelve queries through both programs and expects the same results.

## Memory

Measured with `vmmap --summary` on a history of about 150 MB, five seconds and again 25 seconds after start:

| | Before | After |
|---|---|---|
| Held once idle | 219–248 MB | 89–92 MB |
| Peak at start | 400–432 MB | 267–274 MB |

Two things changed.

- **Files are read in 256 KB chunks.** Before, each worker read a whole 4 MB slice, and a slice that ended in a long line kept growing. The allocator kept about 140 MB of those freed buffers. Now no worker holds more than one chunk and one line.
- **Nothing is drawn while idle.** See the timer above. The `ui` package's renderer holds well over 100 MB of drawing memory while it draws and lets the system take it back when it stops.

What is left is mostly not this program's to trim. A window opened on a folder with no sessions at all peaks at 237 MB and settles at 56 MB: that is `ui` and the system's graphics. Of the roughly 35 MB on top of that, under 2 MB is the text and its index. The rest is memory the allocator keeps for the worker threads after the first read.

## Testing without a screen

`main_tests.blood` opens a `ui.Scene` with `ui.FakeShell` and `ui.OutlineText` (text measured without fonts), and sends real inputs: `.Commit { text }`, `.Key { key }`, `.Wheel { x, y, dy }`, `.Down` and `.Up` for a click. The `Fake` struct at the top wraps this so a test reads as typing and looking.

```sh
blood run blood_search.window.bench.main          # timings on real sessions, numbers only
blood run blood_search.window.shots.main -- OUT   # PNGs of each step, made-up sessions
#   add --light, and --small or --large, for the other mode and sizes
```

## Timings

Measured on an Apple Silicon laptop over a real history of about 25 session files and 150 MB, which keeps roughly 2,700 messages and under 1 MB of text. "×10" reads every file ten times, in memory only, to stand in for a much longer history. The target was 8 ms from a key to the new results.

| | ×1 | ×10 |
|---|---|---|
| Read the sessions at start | 9–20 ms | 55–68 ms |
| A look that finds nothing new | 0.3 ms | |
| One search, slowest of 12 queries | 0.4 ms | 2.4 ms |
| Key to drawn frame, median | 1.4 ms | 2.5 ms |
| Key to drawn frame, slowest of 27 | 6.3 ms | 4.3 ms |
| A search with filters, slowest of 7 | 4.3 ms | 1.5 ms |
| New sessions arriving, slowest of 20 | 0.5 ms | 1.0 ms |
| Down held for 300 rows, slowest | 4.7 ms | 4.2 ms |
| Pointer over 200 bars of the chart, slowest | 0.5 ms | 0.7 ms |
| 60 clicks on bars, slowest | 2.5 ms | 3.9 ms |
| Preview of the longest message (17 KB), first frame | 4.2 ms | |

Frames were drawn by the real renderer into memory, not to the screen. One known miss, measured before the filters were added: a made-up message of 370 KB took 21.9 ms to show first and 12.4 ms after.

`window/tools/bench.blood` prints these numbers for your own history. It prints numbers only, never any session text:

```sh
blood run blood_search.window.bench.main
```
