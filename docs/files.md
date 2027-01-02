# How the Files side works

The Files side of the window shows what takes the space under your home folder: every file and folder, biggest first, with folder sizes that include everything inside. This page walks through the code in reading order, for someone learning [Blood](https://github.com/anomalyco/blood). The Claude side and the Terminal tool are in [how-it-works.md](how-it-works.md).

- [The rules for sizes](#the-rules-for-sizes)
- [Reading order](#reading-order)
- [One folder, one call](#one-folder-one-call)
- [The tree](#the-tree)
- [Reading many folders at once](#reading-many-folders-at-once)
- [Two tasks beside the window](#two-tasks-beside-the-window)
- [Changes on disk](#changes-on-disk)
- [Permission questions](#permission-questions)
- [Which rows to show](#which-rows-to-show)
- [The window](#the-window)
- [One box, two searches](#one-box-two-searches)
- [Text inside files](#text-inside-files)
- [Blood ideas in this code](#blood-ideas-in-this-code)
- [Checking against du](#checking-against-du)
- [Testing without a window or a disk](#testing-without-a-window-or-a-disk)
- [Timings](#timings)
- [What it does not do](#what-it-does-not-do)

## The rules for sizes

It reads names, sizes and dates. It never reads what is inside a file, and it never writes, moves, renames or deletes anything.

- **The main number is space on disk**, the blocks the file really holds. That is what you get back by deleting it, and what `du` prints.
- **The file's own length is shown too when it tells a different story**: a sparse file, a compressed one, or one kept in iCloud is longer than the space it takes. `differs` in `lens.blood` decides.
- **Units of 1000**, as Finder uses: 1 MB is 1,000,000 bytes.
- **A hard link is counted once.** A file with several names is one file. The first of its names by path owns the size, and the other names say "shared". When the owner is deleted, the next name takes over.
- **A cloned file counts in full for every copy**, as `du` does. APFS can make a copy that shares its blocks with the original until one of them changes. Nothing a program can ask cheaply says how many blocks two clones share, so the total of a folder full of clones is more than the disk really gives up. The free space in Finder is the number that knows.
- **Links are never followed.** A symbolic link is counted as the small thing it is, so a link that points back up the tree cannot make a loop.
- **Other disks are not entered.** Every folder's device number is compared with the home folder's. A folder that is another disk's mount point is shown as "another disk" and not read.
- **A folder kept in iCloud is never opened.** See the next part.
- **A total that misses something says "at least"**: a folder that was refused, is still being read, or waits for your OK.

### iCloud: never open a dataless folder

iCloud Drive can keep a folder's name on your Mac and its contents list in the cloud. macOS marks such a folder with the flag `SF_DATALESS` (0x40000000). Listing one makes macOS download its contents list (Apple's note TN3150), which is a write to your disk and a request to the network, both things this program must not cause.

There are two guards, and either one alone is enough:

1. The parent's listing already carries each child's flags, so a dataless folder is known before it is ever opened. `nature` in `list.blood` turns the flag into `CLOUD`, and `Scan.plan` in `scan.blood` never queues a `CLOUD` folder. It is shown as "in iCloud" with the sizes its parent's listing gave.
2. Before any folder is read, `never_download` calls `setiopolicy_np` to switch "materialize dataless files" off for the whole process. With that set, macOS answers an open of a dataless file with an error in place of a download. The three numbers it takes come from the SDK's `sys/resource.h`.

## Reading order

The reading is a package of its own, `files/`, that knows nothing about windows. The window uses it.

1. **`files/list.blood`**: one folder. What one thing in a listing is (`Found`), the flags, and `list_folder`.
2. **`files/tree.blood`**: everything found so far, in flat arrays, with every folder's total kept up to date.
3. **`files/scan.blood`**: many folders at once, on every core.
4. **`files/keep.blood`**: the two background tasks, what the window asks them (`Ask`) and what they answer (`Note`).
5. **`files/lens.blood`**: which rows to show for a folder, a search, a size, a kind and a sort order.
6. **`window/files_state.blood`** and **`window/files_draw.blood`**: the Files side of the window: its state and messages, and its drawing.
7. **`window/main.blood`**: `main` starts the two tasks, and `carry` moves asks out and answers in on every turn.
8. **`window/search_box.blood`, `split_box`** and **`window/all.blood`**: the one box, cut into what each search understands, and the list of files and sessions together.
9. **`files/text.blood`** and **`window/text.blood`**: reading inside files, and the window's side of it.
10. **`files/tool/main.blood`**: a small Terminal program that prints one folder's totals, used to check against `du`.

## One folder, one call

The usual way to size a folder is to list its names and then ask about each one, which is one call into the kernel for every file. macOS has a call that answers both at once: `getattrlistbulk` fills a buffer with the name, kind, sizes, date, link count and flags of many things in a folder. Blood's `walk` package wraps it as `walk.bulk_read_dir_chunk` and `walk.bulk_decode_rec`.

`list_folder` opens the folder without following a link (`open_dir_nofollow_bytes`), reads 64 KB chunks until the folder is done, and turns each record into a `Found`. A record can come back incomplete, which the kernel marks with an error code in the record. For those, and only those, it asks again with one `fstatat` on the open folder.

The outcome is one of six (`Outcome`): read, refused by macOS, gone since its parent was read, in iCloud, on another disk, or held back.

## The tree

A disk can hold millions of things, so the tree is not a tree of objects. It is a few flat arrays with one slot for each thing, and a thing is its index (`u32`):

- `entries`: 40 bytes each: the parent, the first child, the next sibling, how many things are inside, the date, the flags, the space on disk and the length.
- `name_at`: where each name starts in `names`, one block of bytes that holds every name end to end. 4 bytes each.
- `missing`: how many folders inside could not be counted, for "at least". 4 bytes each.

That is 48 bytes for each thing, plus its name. A million things take about 65 MB.

A folder's children are a linked list: `child` is the first, and each child's `next` is the one after. Going up is `parent`. There is no array of children to grow or free.

**Totals are kept, not worked out.** When a listing arrives, `Tree.merge` adds the folder's new children and then `add_up` walks from that folder to the top, adding the sum to every folder on the way. So the size of any folder is one read, and the number on screen is right at every moment of the scan, for what has been read so far.

**Numbers for folders, not paths.** The scanner gives every folder it plans to read a number, its ticket, and the listing carries that number. The tree keeps a table from ticket to entry. Comparing paths millions of times would cost more than reading the folders.

**The second listing of a folder is a comparison.** `relist` matches old children and new ones by name, removes what is gone (`Tree.remove` takes its whole subtree's sizes off every folder above), adds what is new, and adds the difference for what changed. A renamed or moved file is a removal and an addition.

## Reading many folders at once

`Scan` holds a queue of folders to read. `Scan.step` takes a batch, cuts it into runs of 16, and hands the runs to `std.tasks.par_map_dynamic`, which spreads them over the cores. Each run reads its folders with one buffer. The results come back to the one thread that called `step`, which plans the next folders (`Scan.plan`) and queues them.

So only the reading runs in parallel. No two threads ever touch the queue or the tree, and there is not one lock in the package.

`Scan.plan` is where a folder is decided against: one in iCloud, on another disk or already refused is never queued, and one on the hold list is marked `HELD` and waits.

## Two tasks beside the window

The window must never wait for the disk. Two tasks run beside it, started in `main` with `fork`:

- **`keep`** does the reading the window asks for, and follows changes. It reads a batch, looks at what changed on disk, and comes round again. One thread does both, so two listings of the same folder always reach the window in the order they were made.
- **`gate`** reads the folders macOS may ask you about. Such a read can sit inside `open` for minutes while a question is on screen. Only this task waits.

They talk to the window over three `std.sync.Channel`s. The window sends an `Ask` (read this folder and everything under it; or, this folder is done, follow its changes now). The tasks send a `Note` (a listing; a changed folder's new listing; a read is finished; changes were missed).

Neither task touches the tree. The window owns it and takes each note in with `Tree.take`. That is the whole of the sharing: values sent over channels.

**Epochs.** Cmd+R starts a fresh read while notes from the old one may still be on their way. Every ask and note carries the number of the read it belongs to, and `Tree.take` drops a note with an old number.

## Changes on disk

`keep` opens one `watch` stream on the home folder before it reads anything, so a change made during the first read is not missed. macOS reports which paths changed. For each one, the keeper lists that one parent folder again and sends the listing. The window compares it with what it has (`relist`) and adds the difference up the tree. A change deep in the tree costs one folder's listing, not a scan.

The stream gathers changes for a second before it reports (`GATHER_MS`), so a build that writes a thousand files in one folder is one listing.

When macOS says it dropped events, or more than 50,000 folders changed at once, a comparison is no longer sure to be right. The keeper sends `Lost`, and the window reads everything again **behind** what is shown: the old tree stays on screen and the new one takes its place when it is whole. If that happens twice in a row the window stops and says "Changes were missed: Cmd+R reads again", because on a disk that busy it would never end.

A change inside a folder that still waits for your OK is parked, and listed when the folder is let go.

## Permission questions

macOS asks before it lets a program list Desktop, Documents, Downloads, iCloud Drive and other apps' data. Each question blocks the call that raised it until you answer. The app must never answer for you and never work around one, so it is built to wait politely:

1. The first read holds those folders back (`gated_folders` in `files_state.blood`). Everything else shows first.
2. Then they are read through the gate, one at a time, and the footer says which: "Waiting for your OK: Documents". The window stays live the whole time, and closing it ends the program at once (`std.os.exit` after the loop in `main`), even with a question still open.
3. Other apps' data (`~/Library/Containers` and `Group Containers`) goes last and is read with care: after two long waits, which is what a question looks like, the rest is left held and put behind a button that says macOS may ask for each.
4. A folder you refuse shows "not read", and everything above it says "at least". One line in the footer says that Full Disk Access would let them be read. That is your choice in System Settings. The app never opens that page and works without it.

The sentences macOS shows in each question are in `tools/make-app.sh`, which writes them into the app's `Info.plist`. macOS remembers your answers for a build of the app. A rebuilt app is a new program to macOS, so it asks again.

If the first read goes silent for three seconds, a folder that is not on the list may have raised a question. The footer says "Still reading: macOS may be asking you about a folder". That read waits on one thread while the others go on.

## Which rows to show

`Lens` turns the tree into at most 10,000 rows (`ROW_LIMIT`). The list's row heights are one allocation per row, and nobody scrolls past ten thousand, so the footer shows the full count and the list shows the first ten thousand.

- **An empty box** lists the current folder: walk its children, keep the ones the size and kind buttons allow, sort them.
- **Words or a size in the box** search everything below the current folder. `>1gb` and `<10mb` are sizes and every other word must be in the name.

A search is one pass over the block of names, with no index:

1. `keep_lower` keeps a lower-case copy of the names block. The tree only ever adds names at the end, so the copy is added to and never made again.
2. `std.bytes.find` looks for the longest word from the start of the block to the end. Names lie in the same order as the entries, so a second number walks the entries alongside and knows whose name each find is in. A find that runs over the end of one name into the next is in neither.
3. The other words are checked inside that one name. A match sets one bit in a bitset.
4. Up to 20,000 matches are sorted directly. For more, the rows are the first 10,000 set bits along one order of *everything*, which is sorted once and kept, so a key never sorts everything.

That kept order goes stale when the disk changes. Sorting a million things takes a fifth of a second, so it is not done on every change: while the tree has grown by less than a twentieth, the old order still picks the rows, new matches are added to them, and those few rows are sorted exactly (`keep_order`).

## The window

`Files` in `files_state.blood` is everything the Files side remembers: the tree, the lens, the list and selection, where the reading is (`Step`), and work it wants done. Like the Claude side, its `on_files` changes the state for one message and does nothing else: it cannot read a disk, open a file or send on a channel, because it is given no service that can. It leaves notes: asks in `to_keeper` and `to_gate`, a path in `open` or `reveal`.

The main loop does that work between turns:

- `carry` takes notes from the channel into the tree for at most 8 ms, then sends the asks. While a read runs, a timer (`Shell.every`, 50 ms) gives the loop its turns, and the rows are worked out again four times a second. At rest there is no timer, and the loop comes round once a second.
- `open_out` opens a file by running `/usr/bin/open` with the path as one argument. No shell reads the path, so a name with spaces, quotes or `$(...)` in it is only a name. Cmd+Return calls `ui.desktop.reveal_file`.

## One box, two searches

The window has one search box and three sides: Files, Claude and Both. The two searches were written apart and know nothing of each other: `Lens` searches names in the tree, and `Corpus.search` searches the text of sessions (see [how-it-works.md](how-it-works.md)). Neither was changed to make the list of both. Three small pieces sit on top.

**`split_box`** (`window/search_box.blood`) cuts the box's text into a query for each search, word by word:

- a plain word goes to both;
- a size (`>1gb`) goes to the files search only, and marks that no session can pass;
- `by:` and `repo:` go to the Claude search only, and mark that no file can pass;
- `since:` goes to both, since both know dates;
- `in:NAME` goes to the files search as it is, and to the Claude search as `repo:NAME`;
- `text:on` goes to neither: it turns on the reading inside files.

`set_box` in `actions.blood` is the one place the box changes. It stores the two queries and works out the shown side again.

**`mix`** (`window/all.blood`) puts the two results into one list. The files search leaves at most 10,000 entry numbers in `lens.rows`, the Claude search leaves its matches in `state.hits`, both already sorted. Sorted by date, `mix` merges them like two sorted piles of cards: look at the top of each, take the newer. Sorted by name or size, which a session does not have, the files come first and the sessions after.

A row of the list is a `Mixed`: which kind it is, and a number that means the entry in the tree, the index of the match, or the index of a line found inside a file. Nothing is copied into the list, so making it again costs almost nothing, and it is made again on every key.

**Each kind keeps its own Return.** `on_all` looks at the selected row's kind and leaves the same note the other sides would: a path in `files.open`, a resume command in `state.copy`, or, for a folder, a switch to the Files side with that folder as the current one. Messages it does not know (a click on a heading, on the path line) it hands on to `on_files`, which is why `on_all` returns `Option<Msg>`: the message comes back out when it was not used.

## Text inside files

Everything above reads names, sizes and dates. `files/text.blood` is the one file that opens a file and reads what is in it, and nothing calls it until `text:on` is in the box.

**Which files.** `Tree.texts` walks the tree from the current folder with a stack of entry numbers, and picks a file when:

- its name ends like code or notes (`is_text_name`), and not like something a program wrote (`package-lock.json`, `.min.js`);
- it is at most 2 MB and not empty;
- its name does not look like a secret (`holds_secrets`: `.env`, `id_rsa`, `.pem`, and any name with `secret`, `password`, `credential` or `token` in it);
- it is not a link.

A folder the rules skip (`skipped_folder`) is not gone into at all, so nothing in it is even looked at: `node_modules`, `.git`, build output, `.ssh` and its like, apps, photo libraries, and `Library` at the top. The walk can stop anywhere and go on later, so the window walks 50,000 entries a turn and never stalls on a big tree.

**One file.** `search_file` first asks about the file without opening it (`fstatat` with `AT_SYMLINK_NOFOLLOW`), because it may have changed since it was listed. It is left alone when it is no longer an ordinary file, has grown past 2 MB, or has the `SF_DATALESS` flag: its contents are in iCloud and opening it would download them. The process-wide setting from [the rules for sizes](#icloud-never-open-a-dataless-folder) is the second guard. Then the file is mapped read-only (`std.os.mmap_ro`), searched, and unmapped.

**One search.** `search_text` gives up on a file with a zero byte in its first 8 KB: that is a picture or a database with a text ending. Then it does what the names search does: make a lower-case copy, find the longest word with the exact search, and check the other words on that line only. It counts every matching line and keeps the first, cut to 60 bytes before the word and 140 after, on whole characters.

**The task.** `read_texts` is a third task beside the window, with a channel in each direction. The window hands it a `TextAsk`: an id, the words, and 64 files. It answers with a `TextNote.Line` for each file that matches and one `Done`. Before each file it looks for a newer ask (`try_recv`), and when there is one it drops the files it still holds. So a new key costs at most the one file being read.

**The window's side** is `Texts` in `window/text.blood`. `Texts.step` runs on every turn of the main loop: a quarter of a second after the last key it starts the walk, picks 64 files, and sends one ask. Only when the reader has answered does the next ask go out. Every change of the box raises the id, and `Texts.take` drops an answer that carries an old one, the same idea as the epochs above. The rows are listed after everything found by name (`mix`).

The walk starts over when the box changes, when you go into another folder, when Cmd+R makes a new tree, and once more when a read that was still running when it started has finished.

## Blood ideas in this code

- **A function says what it needs.** `list_folder` `needs { std.os.Libc, walk.DarwinBulkSys }`; `Lens.refresh` needs nothing and so cannot touch the disk. `main` decides which services exist with `provide`.
- **A C function is a service too.** `setiopolicy_np` is declared in `shareable extern service Policy`, and `package.blood` has to list the symbol under `ffi`. `pub layer Kernel = { walk.DarwinBulkSys, Policy }` bundles what `main` must provide to read folders.
- **Channels and tasks are linear.** A `Channel` or a `Task` cannot be dropped: every path has to close, release or join it, and the compiler checks. That is why `main` still joins its tasks after `std.os.exit`, on a line that never runs.
- **`scope` and `fork`.** A task started with `fork` inside `scope { }` cannot outlive the scope, so it can borrow the channels.
- **`move`.** A `Listing` is built on a worker, moved into a `Note`, moved through the channel and moved into `Tree.take`. It is never copied.
- **No stored closures.** A button is a message value (`Msg.OnlySize { word: ">1gb" }`), not a callback.
- **`@derive(Copy)` on `Entry` and `Found`** lets them live in flat arrays and be read by value.

## Checking against du

```sh
./tools/check-du.sh               # made-up trees in a temporary folder
./tools/check-du.sh SOME_FOLDER   # and a folder of yours, numbers only
```

The script builds `files/tool`, makes trees with hard links, a link that loops, a sparse file, a folder that cannot be read, names in emoji and two thousand small files, and compares:

- space on disk with `du -sk`, which must match to the kilobyte;
- length with the sum of `stat` lengths over unique files. `du -skA` is printed beside it: it rounds every file up to a kilobyte, so it is near and not equal.

## Testing without a window or a disk

```sh
blood test files      # the scanner, the tree, the lens and the keeper
blood test window     # the three sides of the window
```

- `files/scan_tests.blood` makes real folders in a temporary place: totals at depth, a hard link counted once and its owner removed, create, grow, rename, move, delete, a refused folder, and a listing with a dataless folder in it that must never be opened.
- `files/lens_tests.blood` builds trees in memory: order, filters, sorting, and the path that walks the kept order.
- `files/keep_tests.blood` runs the keeper with a real watcher on a temporary folder.
- `files/text_tests.blood` checks the rules by name, the line search on made-up text, and the reader task on a temporary folder with a `.env`, a `node_modules`, a link, a picture and a file over 2 MB in it, each holding the word and none of them opened.
- `window/all_tests.blood` checks the split of the box, the order of the list of both, Return on each kind of row, and that nothing is asked of the reader until `text:on` is in the box. One test runs the real reader and `carry_texts` on a temporary folder with no window.
- `window/files_tests.blood` hands the Files side made-up answers and checks every key and button, the order of the permission folders, and a fresh read behind the shown tree. One test runs the two real tasks and `carry` on a temporary folder with no window.

The pictures and the timings use `window/made_up.blood`, a made-up home folder of any size.

## Timings

```sh
blood run blood_search.window.bench.main -- --files
```

To time a read of a real folder, start the window with `BLOOD_SEARCH_TIMES=1`: each time a read ends it prints one line of counts and times, and never a name or a size.

On a made-up million items, on an Apple Silicon laptop, from a message to the drawn frame. The target was 8 ms.

| What | Median | Slowest | |
|---|---|---|---|
| A key in the box, 27 keys typed | 3.1 ms | 8.3 ms | 1 of 27 over |
| Erasing them | 3.0 ms | 5.8 ms | |
| One letter that matches 650,000 names | 6.9 ms | 7.4 ms | |
| A size button with a letter in the box | 7.6 ms | 8.5 ms | 2 of 6 over |
| A kind button | 7.4 ms | 7.9 ms | |
| Down, held for 300 rows | 0.4 ms | 1.5 ms | |
| A wheel step | 0.4 ms | 0.7 ms | |
| Into a folder and out again | 1.0 ms | 1.2 ms | |
| A change on disk, a folder showing | 0.3 ms | 1.2 ms | |
| A change on disk, a search showing | 7.5 ms | 8.1 ms | 1 of 20 over |
| Both: a key, with 87,000 files and 2,500 session matches | 7.3 ms | 7.7 ms | |
| Both: Down, held for 300 rows | 0.4 ms | 1.3 ms | |
| Both: 100 lines from inside files arrive | 0.5 ms | 0.5 ms | |
| **The first key of a broad search** | 206 ms | | **misses**: sorts a million once |
| **Both: the first key** | 40 ms | | **misses**: sorts a million by date once |
| **A click on a heading, broad search showing** | 47 to 296 ms | | **misses**: sorts a million by the new column |
| **A second click on that heading** | 13.7 ms | | **misses** |

The four misses are all the one full sort. It happens when a search has more than 20,000 matches and no order is kept yet for that column, and again after the tree has changed for a few seconds. Sorting by name is the slowest because names are compared letter by letter.

The made-up names are built from about fifty words, so any word matches far more names than on a real disk. That makes these numbers a hard case, not a typical one.

**Inside files** is timed on a folder you name, and prints numbers only:

```sh
blood run --release blood_search.window.bench.main -- --text FOLDER WORD
```

On a made-up folder of 20,000 text files, 400 MB in all, with the word in 196 of them: the first line after 10 ms, every file read in 0.8 s, and the window's own part of each turn under 0.1 ms. The files were in the Mac's memory already; from a cold disk the reading takes as long as the disk does.

## What it does not do

- **It keeps no index of what is inside files.** Each search with Inside files on reads the files again, and a file that changes while its line is shown is not read again until the box changes.
- **Inside files goes by the name.** Text in a file with an ending it does not know is not found. A secret in a file with an ordinary name is read like any other text: the rules keep out the usual places, not every place.

- **It does not say what two clones share.** See the rules for sizes.
- **It does not follow a folder it was refused.** Grant access later and press Cmd+R.
- **It does not enter other disks**, or folders kept in iCloud.
- **Only the home folder.** `BLOOD_SEARCH_ROOT=/some/folder` shows another folder in its place, which is how it is tried on made-up folders.
- **A folder's own few blocks are taken from its parent's listing** and not updated when only the folder itself grows.
- **Case is ignored for ASCII letters only**, as on the Claude side.
- **Nothing is deleted, moved or changed.** It only looks.
