# claude-search

Search your past [Claude Code](https://code.claude.com/docs) sessions on a Mac. Find the conversation where you fixed that bug last month, read the message, and get the command that resumes the session.

It comes in two forms that search the same text:

- **A Mac window** that searches as you type, with filters, a chart of matches over time, and new sessions showing up by themselves.
- **A Terminal tool**, `claude-search WORDS`, with switches for repo, date and speaker.

Everything stays on your Mac. Neither program uses the network.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.png">
  <img alt="The Claude Search window: a search box, a chart of matches per day coloured by repo, a list of results, and the whole selected message on the right." src="docs/window-light.png">
</picture>

<sub>The sessions in the picture are made up.</sub>

> [!NOTE]
> This is a personal project, not made or supported by Anthropic. It is written in [Blood](https://github.com/anomalyco/blood), a language that is early pre-alpha and changes often, so it builds with one exact Blood version. It reads Claude Code's session files, whose format is not documented and can change with any Claude Code release.

## What you need

- A Mac with Apple Silicon, on macOS 15 or later.
- Xcode Command Line Tools (`xcode-select --install`).
- Blood 0.0.30. See [Blood's install steps](https://github.com/anomalyco/blood#get-started). If you have a different Blood version, it downloads 0.0.30 for this project by itself.
- Claude Code sessions on disk, in `~/.claude`.

## Install

```sh
git clone https://github.com/mjweaver01/claude-search.git
cd claude-search
blood build --release -o ./claude-search    # the Terminal tool
./make-app.sh                               # the window, as "Claude Search.app" in this folder
```

The first build downloads Blood's `ui` packages and takes a minute or two. Nothing is installed outside this folder. To keep the app, drag `Claude Search.app` to Applications yourself.

## The window

```sh
open "Claude Search.app"      # or double-click it in Finder
```

Type to search. Every word must match, in any order and any case.

| Key | What it does |
|---|---|
| typing | searches again on every key |
| Up, Down, Page Up, Page Down | move the selection; the cursor stays in the box |
| Return | copies `cd … && claude --resume …` for the selected result and shows "Copied" |
| Cmd+R | reads every session again from the start |
| Cmd+D | switches between light and dark |
| Escape | clears the box; closes the window when the box is empty |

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
./claude-search parser json            # every word must match, any case
./claude-search deploy --me --since 2026-12-01
./claude-search "npm install" --tools --repo my-shop --limit 5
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

- **What it reads:** `~/.claude/projects` (your sessions) and `~/.claude/history.jsonl` (old prompts). The window also reads one key from `~/Library/Preferences/.GlobalPreferences.plist` to see whether the Mac is in dark mode.
- **What it writes:** the Terminal tool writes only to the terminal. The window writes only to the clipboard, when you press Return. There is no index, no cache and no log. macOS keeps a small shader cache for the window, as it does for any app that draws with Metal.
- **No network:** neither program is given a network layer, so nothing in them can open a socket. In Blood a function must list the services it uses, and `main` decides which exist.
- **Your sessions hold whatever you pasted into Claude Code,** including any secrets. This tool shows them on screen like any search would. It never changes or deletes a session file.

## How far back it can search

It can only find sessions that are still on disk. By default Claude Code deletes sessions that have been inactive for more than 30 days, when it starts. To keep them longer, set [`cleanupPeriodDays`](https://code.claude.com/docs/en/settings) in `~/.claude/settings.json`:

```json
{ "cleanupPeriodDays": 365 }
```

Prompts you typed stay in `history.jsonl` after their session is deleted. Those results are marked `me (history)`: you can read the prompt, but there is no session left to resume.

## Build and test

```sh
blood test                          # 103 tests, all on made-up sessions
blood check && blood lint
blood run claude_search.window.bench.main          # timings on your own sessions, numbers only
blood run claude_search.window.shots.main -- OUT   # pictures of the window, made-up sessions
```

`workspace.blood` pins Blood 0.0.30 and lists two packages: this folder (the Terminal tool) and `window/`.

On a real history of about 150 MB, the window reads everything in about 20 ms at start and draws new results in 1 to 3 ms after a key. See [the timings](docs/how-it-works.md#timings).

## How it works

[docs/how-it-works.md](docs/how-it-works.md) walks through the code in reading order, for someone learning Blood: how one search runs, how the window keeps its state and handles messages, how the long list and the chart are drawn, how new sessions are picked up, how the filters work, and how it is tested without a screen.

## Limits

- **Session format.** The rules for what counts as yours, Claude's, or injected text come from looking at Claude Code 2.1 session files. A new Claude Code version can add record types. The rules are all in `transcript.blood`.
- **Case.** Case is ignored for ASCII letters only.
- **Bad lines.** A line is counted as bad when it does not start with `{` and end with `}`, or when it has every search word but fails to parse. A broken line without the words is never parsed, so it is not counted.
- **Memory.** On a 150 MB history the window holds about 90 MB once it is idle, with a peak near 270 MB at start. Most of both is the `ui` package's own drawing memory: a window with no sessions at all peaks the same. See [Memory](docs/how-it-works.md#memory).
- **Looking for new sessions** costs a listing of the session folders every two seconds: about 0.3 ms each time on that history, and no drawing unless something changed.
- **Filter words are not searchable.** A word that starts with `by:`, `repo:` or `since:` is always read as a filter.
- **The app is not signed for sharing.** `make-app.sh` builds it for the Mac it runs on. Build it on each Mac that uses it.
- **Dark mode** is read from a preferences file. If macOS stops keeping the key there, the window opens light and Cmd+D still works.
- **The chart** counts messages, not sessions, by your local date. The four coloured repos are the busiest overall, so a search that only matches small repos is all gray.

## License

[MIT](LICENSE).
