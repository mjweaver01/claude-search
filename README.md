# blood-search

A Mac window that answers three questions fast:

- **Files: what takes the space?** Every file and folder under your home folder, biggest first, with folder sizes that include everything inside. Search by name, filter by size, and watch it follow the disk as things change.
- **Claude: where was that conversation?** Search your past [Claude Code](https://code.claude.com/docs) sessions as you type, read the message, and get the command that resumes the session. The same search is also a Terminal tool, `blood-search WORDS`.

- **Both: where is it, whatever it is?** One box finds files, folders and sessions together, and, when you turn that on, the lines inside your code and notes.

Everything stays on your Mac. Nothing here uses the network, and it only looks: it never deletes, moves or changes a file. It reads names, sizes and dates, and opens a file to read what is inside only after you turn on Inside files.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/files-dark.png">
  <img alt="The Files side of the Blood Search window: a switch between Files and Claude, a search box, size and kind buttons, and a list of folders and files with their size, item count and date, biggest first." src="docs/files-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.png">
  <img alt="The Claude side of the Blood Search window: a search box, a chart of matches per day coloured by repo, a list of results, and the whole selected message on the right." src="docs/window-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/both-dark.png">
  <img alt="The Both side of the Blood Search window with json in the search box: two rows marked claude with the matching line of a session, then rows marked file with a name, the folders it is in, its size and its date." src="docs/both-light.png">
</picture>

<sub>The files, sessions and lines in the pictures are made up.</sub>

> [!NOTE]
> This is a personal project, not made or supported by Anthropic. It is written in [Blood](https://github.com/anomalyco/blood), a language that is early pre-alpha and changes often, so it builds with one exact Blood version. The Claude side reads Claude Code's session files, whose format is not documented and can change with any Claude Code release. The project was called claude-search before it could look at files: the old address still forwards here.

## What you need

- A Mac with Apple Silicon, on macOS 15 or later.
- Xcode Command Line Tools (`xcode-select --install`).
- Blood 0.0.30. See [Blood's install steps](https://github.com/anomalyco/blood#get-started). If you have a different Blood version, it downloads 0.0.30 for this project by itself.
- For the Claude side, Claude Code sessions on disk, in `~/.claude`. The Files side needs nothing.

## Install

```sh
git clone https://github.com/mjweaver01/blood-search.git
cd blood-search
blood build --release -o ./blood-search    # the Terminal tool
./tools/make-app.sh                             # the window, as "Blood Search.app" in this folder
```

The first build downloads Blood's `ui`, `walk` and `watch` packages and takes a minute or two. Nothing is installed outside this folder. To keep the app, drag `Blood Search.app` to Applications yourself.

## The window

```sh
open "Blood Search.app"      # or double-click it in Finder
```

A switch at the top left chooses the side: **Files** (Cmd+1), **Claude** (Cmd+2) or **Both** (Cmd+3). There is one search box, and it keeps its text when you switch. Cmd+D switches between light and dark, and Escape clears the box, or closes the window when the box is empty.

## Files

The window opens on Files and starts reading your home folder at once. Sizes fill in while it reads, and the footer counts up. You can move around and search before it is done.

| Key | What it does |
|---|---|
| typing | searches names in everything below the current folder |
| Up, Down, Page Up, Page Down | move the selection |
| Return | goes into the selected folder, or opens the selected file as a double-click in Finder would |
| Cmd+Up | goes up one folder |
| Cmd+Return | shows the selected thing in Finder |
| Cmd+C | copies its full path |
| Cmd+R | reads everything again, behind what is shown |

- **An empty box** lists the current folder, files and folders mixed, biggest first. A folder's name ends in `/`.
- **The path line** under the box shows where you are. Click any folder in it to go there.
- **Words** find every file and folder below the current one whose name has all of them, in any order and any case, each with the folders it is in.
- **Sizes** are typed like words: `>1gb`, `<10mb`, `>500kb`. The buttons Any size, 100 MB+ and 1 GB+ write the same words. `>1gb` alone lists everything over a gigabyte, wherever it is.
- **All, Files, Folders** keep one kind. They write `type:files` or `type:folders` in the box, which you can type too.
- **Last 7 days, Last 30 days** keep what changed since then, by writing `since:` and a date. `in:NAME` keeps what is inside a folder whose name has NAME.
- **Click a heading** to sort by name, size, items inside or date changed. Click it again to turn the order round.
- **Hidden files, `~/Library` and the insides of apps** are all included.
- **The footer** shows how many items, the total, how long the read took, and how many folders were not read.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/files-search-dark.png">
  <img alt="The Files side with holiday mov >1gb in the search box: the 1 GB+ button is lit and the list shows matching files from many folders, each with its path." src="docs/files-search-light.png">
</picture>

### What the sizes mean

- The number is **space on disk**, in units of 1000 like Finder. When a file's own length tells a different story (a sparse file, or one kept in iCloud), the length is shown beside it.
- A file with several names (**hard links**) is counted once. Its other names say "shared".
- **Cloned files count in full for each copy**, as `du` does, so a folder of clones can add up to more than the disk gives back.
- Links are not followed and other disks are not entered.
- A folder **kept in iCloud** and not on this Mac is never opened, because listing it would download it. It says "in iCloud".
- A total that misses something says **"at least"**.

### Questions from macOS

macOS asks before it lets any app list Desktop, Documents, Downloads, iCloud Drive and other apps' data. Blood Search shows everything else first, then reads those folders one at a time, and the footer says which one it is waiting on: "Waiting for your OK: Documents". Answer each as you like.

- A folder you refuse shows "not read" and is left out of the totals, which then say "at least".
- Other apps' data is read last. If it raises more than one question, the rest waits behind a button.
- Giving the app Full Disk Access in System Settings, under Privacy & Security, lets it read everything without questions. That is up to you, and the app works without it.
- macOS remembers your answers for one build of the app. After `./tools/make-app.sh` builds it again, it asks again.

### Changes on disk

The window follows the disk. When a file is made, grows, moves or goes away, its folder is listed again and every total above it changes, a second or two later. Nothing is scanned again for that. If macOS reports that it dropped changes, the window reads everything again behind what is shown.

## Both

Cmd+3 lists files, folders and Claude sessions together, from the same box. Each row says what it is in a small box at its left: **file**, **folder**, **claude**, or **text** for a line inside a file.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/inside-dark.png">
  <img alt="The Both side with the Inside files button lit and text:on in the search box: rows marked text, each with a file name and line number, the matching line with the word in red, and the file's size and date." src="docs/inside-light.png">
</picture>

- **An empty box lists nothing.** Type a word, or click a filter.
- **Newest first**, files by the date they changed and sessions by the date of the message. Click Name or Size and the files come first in that order, the sessions after them.
- **Return does what the row's kind does:** opens a file, goes into a folder on the Files side, or copies the command that resumes a session. Cmd+Return and Cmd+C work on files and folders as on the Files side.
- **The path line** still says which folder the files come from. Sessions do not live in folders, so they are listed whatever it says.

What a word in the box means to each search:

| In the box | Files and folders | Claude sessions |
|---|---|---|
| a word | in the name | in the message |
| `>1gb`, `<10mb` | size on disk | left out |
| `since:2026-12-01` | changed on or after | written on or after |
| `in:NAME` | inside a folder named like that | in a repo named like that |
| `type:files`, `type:folders` | that kind | left out |
| `type:claude` | left out | everything |
| `by:me`, `by:claude`, `repo:NAME` | left out | who wrote it, which repo |
| `text:on` | also reads inside files | nothing |

"Left out" only counts on the Both side. On the Files side, `by:me` in the box is simply not a files filter, and the other way round.

### Inside files

The **Inside files** button, or `text:on` typed in the box, also reads your code and notes for the words. It is off until you turn it on, and it goes off again when you clear the box or click the button a second time.

- A file matches when **one line has every word**, in any case. The row shows that line, its number, and how many more lines match. Return opens the file.
- Lines come **after everything found by name**, and arrive while the reading goes on. The footer counts the files read.
- **What is read:** files whose name ends like code or notes (`.md`, `.txt`, `.json`, `.py`, `.blood` and about 65 more), up to 2 MB each, under the folder in the path line, and changed since the `since:` date if there is one.
- **What is never opened:** anything in `node_modules`, `.git`, `build`, `dist`, `target` and folders like them; `Library` at the top of your home folder; apps and photo libraries; `.ssh`, `.aws`, `.gnupg` and folders like them; files named like secrets (`.env`, `id_rsa`, `*.pem`, `*.key`, and any name with `secret`, `password`, `credential` or `token` in it); links; and files kept only in iCloud.
- A word of **one or two letters** is not read for. The reading starts a quarter of a second after the last key, and stops at 2,000 files with a match.
- The file is read in memory and let go. **Nothing is written, kept or sent.**

## Claude

Type to search. Every word must match, in any order and any case.

| Key | What it does |
|---|---|
| typing | searches again on every key |
| Up, Down, Page Up, Page Down | move the selection; the cursor stays in the box |
| Return | copies `cd … && claude --resume …` for the selected result and shows "Copied" |
| Cmd+R | reads every session again from the start |

- **Results** are on the left, newest first: date, repo, who spoke, and the matching line. The whole message is on the right.
- **The chart** shows matches over time, one bar per day or week, split by repo. With an empty box it shows every message. Point at a bar to read its dates and counts. Click a bar to jump to the newest result from that time.
- **Return** copies the command and does not run it. Paste it into a terminal to resume the session.
- **New sessions** show up by themselves. The window looks every two seconds and reads only what was added. What you typed, the selected result and the scroll position stay where they were.

The window searches what you typed, what Claude replied, and old prompts from `history.jsonl`. It does not search tool output: the Terminal tool's `--tools` does.

### Filters

Filters are words in the search box, so they work from the keyboard. The chips under the box write the same words when clicked.

| In the box | Chip | Same as in Terminal |
|---|---|---|
| `by:me`, `by:claude` | Only me, Only Claude | `--me`, `--claude` |
| `repo:NAME` | click a repo's name above the chart | `--repo NAME` |
| `since:2026-12-01` | Last 7 days, Last 30 days | `--since 2026-12-01` |

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/filters-dark.png">
  <img alt="The window with repo:demo-blog and by:me in the search box: the Only me chip and the demo-blog legend entry are lit, and the chart shows only that repo." src="docs/filters-light.png">
</picture>

- Results, the chart and the counts all follow the filters.
- Filters with no other words list every message they let through: `by:me since:2026-12-25` is everything you typed since Christmas.
- Click a lit chip to take its filter out. "Clear filters" takes them all out and keeps your words. Escape clears the whole box.
- A filter the window cannot read, such as `since:soon`, is ignored and named in the footer.
- `repo:` is one word. For a repo with a space in its name, use the part before the space.

## The Terminal tool

```sh
./blood-search parser json            # every word must match, any case
./blood-search deploy --me --since 2026-12-01
./blood-search "npm install" --tools --repo my-shop --limit 5
```

Each match prints three lines, newest first:

```
2026-12-30 14:05  demo  me
    …one line around the match…
    cd /Users/me/Websites/demo && claude --resume 1234-abcd
```

| Switch | What it does |
|---|---|
| `--me`, `--claude` | only what you typed, or only what Claude replied |
| `--repo NAME` | only sessions whose folder name contains NAME |
| `--since DATE` | only messages on or after DATE (`2026-12-01`), by your local date |
| `--tools` | also search tool calls and their results |
| `--subagents` | also search subagent transcripts |
| `--limit N` | show at most N matches (default 20) |

## What is searched

| Searched by default | Only with a switch | Never |
|---|---|---|
| what you typed | tool calls and results (`--tools`) | system prompts and tool definitions |
| Claude's replies | subagent transcripts (`--subagents`) | reminders injected as user text |
| old prompts in `history.jsonl` | | images, thinking blocks |

- `--me` and `--claude` narrow the search to one speaker. `--me` also turns `--tools` off.
- `--repo NAME` matches part of the session's folder name. `--since DATE` uses your local date.
- A branched session copies messages. Each message is shown once, by its `uuid`, from the most recently written file.
- A prompt from `history.jsonl` is shown only when its session file is gone. It is marked `me (history)` and has no resume command.
- Case is ignored for ASCII letters only: `É` and `é` are different.
- Exit code: 0 for a match, 1 for none, 2 for a bad command line.

Lines that are not whole JSON (a session being written right now) are skipped and counted in the last line of output.

## Privacy

- **What the Files side reads:** the names, sizes, dates and flags of what is under your home folder, as macOS lists them. It never opens a file to read it. It keeps all of that in memory while the window is open and nowhere else.
- **What Inside files reads:** nothing until you turn it on. Then it opens code and notes of up to 2 MB under the current folder, read-only, and keeps one line of each file that matches, in memory, until the box changes. It stays out of `Library`, build folders and anything named like a secret: see [Inside files](#inside-files) for the whole list.
- **What the Claude side reads:** `~/.claude/projects` (your sessions) and `~/.claude/history.jsonl` (old prompts). The window also reads one key from `~/Library/Preferences/.GlobalPreferences.plist` to see whether the Mac is in dark mode.
- **What it writes:** the Terminal tool writes only to the terminal. The window writes only to the clipboard, when you press Return on the Claude side or Cmd+C on the Files side. It never deletes, moves, renames or changes a file. Return on a file asks macOS to open it, which is the only time anything of yours is handed to another program. There is no index, no cache and no log. macOS keeps a small shader cache for the window, as it does for any app that draws with Metal.
- **No network:** neither program is given a network layer, so nothing in them can open a socket. In Blood a function must list the services it uses, and `main` decides which exist. Files kept in iCloud are never downloaded: see [the two guards](docs/files.md#icloud-never-open-a-dataless-folder).
- **Your sessions hold whatever you pasted into Claude Code,** including any secrets. This tool shows them on screen like any search would. It never changes or deletes a session file.

## How far back it can search

It can only find sessions that are still on disk. By default Claude Code deletes sessions that have been inactive for more than 30 days, when it starts. To keep them longer, set [`cleanupPeriodDays`](https://code.claude.com/docs/en/settings) in `~/.claude/settings.json`:

```json
{ "cleanupPeriodDays": 365 }
```

Prompts you typed stay in `history.jsonl` after their session is deleted. Those results are marked `me (history)`: you can read the prompt, but there is no session left to resume.

## Build and test

```sh
blood test                          # 173 tests, all on made-up sessions and made-up folders
blood check && blood lint
./tools/check-du.sh                 # the scanner against du, on made-up folders
blood run blood_search.window.bench.main            # Claude side: timings on your own sessions, numbers only
blood run blood_search.window.bench.main -- --files # Files and Both: timings on a made-up million items
blood run blood_search.window.bench.main -- --text FOLDER WORD   # Inside files: numbers only, on a folder you name
blood run blood_search.window.shots.main -- OUT     # pictures of the window, all made up
```

The folders:

| Folder | What is in it |
|---|---|
| `claude/` | reading and searching Claude Code sessions |
| `terminal/` | the `blood-search` command: its options and what it prints |
| `files/` | reading folders and adding up their sizes, and reading inside files, with no window in it |
| `window/` | the app: state, actions, drawing, and the three sides |
| `tools/` | `make-app.sh` and `check-du.sh`; the timing and picture programs are in `window/tools/` |
| `docs/` | how it works, and the pictures |

`workspace.blood` pins Blood 0.0.30 and lists four packages: the top folder (`claude/` and `terminal/` together, which is the Terminal tool), `files/`, `files/tool/` (a small program that prints one folder's totals) and `window/`.

On a made-up million items, the Files side draws new rows about 3 ms after a key. See [its timings](docs/files.md#timings), with the cases that miss.

On a real history of about 150 MB, the window reads everything in about 20 ms at start and draws new results in 1 to 3 ms after a key. See [the timings](docs/how-it-works.md#timings).

## How it works

[docs/files.md](docs/files.md) walks through the Files side in reading order, for someone learning Blood: how one call lists a folder with its sizes, how millions of things fit in flat arrays with every folder's total kept up to date, how folders are read on every core with no locks, how two background tasks and three channels keep the window from ever waiting for the disk, how changes are followed, how the permission questions are handled, how one box feeds two searches, and how a third task reads inside files.

[docs/how-it-works.md](docs/how-it-works.md) does the same for the Claude side and the Terminal tool: how one search runs, how the window keeps its state and handles messages, how the long list and the chart are drawn, how new sessions are picked up, how the filters work, and how it is tested without a screen.

## Limits

- **Files: the first full read takes seconds, not milliseconds.** Listing millions of things is the kernel's work and takes about three seconds for each million on an Apple Silicon laptop. Rows show from the first moment and fill in.
- **Files: memory grows with the disk**, about 65 MB for each million things, and as much again for the names once you search.
- **Files: sorting a very broad search takes a fifth of a second for each million things**, once, when it first has more than 20,000 matches or you click a new heading.
- **Files: clones are counted in full**, and a refused folder is left out until you allow it and press Cmd+R.
- **Files: only the home folder**, and nothing on other disks.
- **Both: sorted by name or size, sessions come after all the files**, so with many files they are far down. The Claude button shows them alone.
- **Inside files: each search reads the files again.** There is no index. On a made-up 20,000 files of 400 MB that takes under a second; a bigger folder takes longer, and the first lines show while it goes on.
- **Inside files: a file that changes while the list is shown is not read again** until the box changes.
- **Inside files: the name decides.** Text in a file with an unknown ending is not found, and a secret in a file with an ordinary name is read like any other text.
- **Filter words are not searchable.** A word that starts with `by:`, `repo:`, `since:`, `in:`, `type:` or `text:` is always read as a filter.

- **Session format.** The rules for what counts as yours, Claude's, or injected text come from looking at Claude Code 2.1 session files. A new Claude Code version can add record types. The rules are all in `claude/transcript.blood`.
- **Case.** Case is ignored for ASCII letters only.
- **Bad lines.** A line is counted as bad when it does not start with `{` and end with `}`, or when it has every search word but fails to parse. A broken line without the words is never parsed, so it is not counted.
- **Memory.** On a 150 MB history the window holds about 90 MB once it is idle, with a peak near 270 MB at start. Most of both is the `ui` package's own drawing memory: a window with no sessions at all peaks the same. See [Memory](docs/how-it-works.md#memory).
- **Looking for new sessions** costs a listing of the session folders every two seconds: about 0.3 ms each time on that history, and no drawing unless something changed.
- **The app is not signed for sharing.** `tools/make-app.sh` builds it for the Mac it runs on. Build it on each Mac that uses it.
- **Dark mode** is read from a preferences file. If macOS stops keeping the key there, the window opens light and Cmd+D still works.
- **The chart** counts messages, not sessions, by your local date. The four coloured repos are the busiest overall, so a search that only matches small repos is all gray.

## License

[MIT](LICENSE).
