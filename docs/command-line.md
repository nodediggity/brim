# The command line

`brim` runs an app in the iOS Simulator, shows what its model requests used, and fails if they used too much. Use it in a script, or let a coding agent check its own work with it. It doesn't need Brim to be open, and the two can run side by side.

Homebrew puts `brim` on your path. If you installed Brim from the disk image, link it yourself:

```sh
sudo ln -s /Applications/Brim.app/Contents/Helpers/brim /usr/local/bin/brim
```

## Checking a run

```sh
brim run com.example.Chat --requests 3 --max-context 75%
```

```
Chat · iPhone 17 (iOS 27.2) · 3 requests

  #   Input   Output       Context    Time
  1      79       35      114 (3%)   2.9 s
  2     412      120     532 (13%)   4.6 s
  3   2,950      310   3,260 (80%)   6.1 s

FAILED  the most context used was 3,260 (80%); the limit is 75%
```

`brim run` relaunches the app with [Brim's probe](how-it-works.md#the-probe) and waits for its requests. The app can make them as it starts, or you can tap through it. Give the path of a built app instead of a bundle identifier, such as `build/Chat.app`, and `brim` installs it first.

| Option | What it does |
|---|---|
| `--requests <n>` | Stops after n finished requests. Without it, `brim` stops after 10 quiet seconds. An app that pauses for longer needs this option. |
| `--max-context <n or n%>` | Fails if any session uses more context than this: a number of tokens, or a percentage of its window. |
| `--device <name or UDID>` | Chooses the simulator. You need it only when several are booted. |
| `--timeout <seconds>` | Gives up after this long, or 120 seconds by default. |
| `--json` | Prints JSON, which you can save and compare. |
| `--include-text` | Captures and prints the prompts and responses. They're left out otherwise. |
| `-- <arguments>` | Passes everything after `--` to your app. |

A run passes only if every request finished and could be measured. An overflow always fails. Counts are exact unless the output says otherwise; [How it works](how-it-works.md) explains the difference.

### Exit codes

| Code | Meaning |
|---|---|
| 0 | The run passed. |
| 1 | The app ran, but the run didn't pass: it went over the limit, a request failed, a session ran out of context, or something couldn't be measured. |
| 2 | The run couldn't finish: for example, no simulator is booted, the app isn't installed, or time ran out. |

With `--json`, `verdict` gives the reason: `passed`, `overLimit`, `requestFailed`, `overflowed` or `unmeasured`.

## Comparing two runs

Save a run before and after a change, then compare them:

```sh
brim run com.example.Chat --requests 3 --json > before.json
brim run com.example.Chat --requests 3 --json > after.json
brim compare before.json after.json
```

It shows what [Compare](inspector-and-compare.md#comparing-runs) does in the app, and takes `--json` too. It also reads the `.summary.json` of a session exported from Brim. The model's responses vary from run to run, so expect small differences even when nothing has changed.

## Watching as you work

```sh
brim watch
```

Leave this running while you change your app and launch it as usual, from Xcode or a UI test. It prints each request as it finishes, in every booted simulator, until you press Ctrl-C. Each launch of the app starts a new run:

```
Chat · iPhone 17 (iOS 27.2) · run 1 · 14:02:10
  1      79 in      35 out   context    114 (3%)     2.9 s
  2     412 in     120 out   context   532 (13%)     4.6 s

Chat · iPhone 17 (iOS 27.2) · run 2 · 14:05:41
  1      79 in      31 out   context    110 (3%)     2.7 s
  2     298 in     118 out   context   416 (10%)     4.1 s   -116 context
```

The last column compares each request's context with the same request in the app's last run on that simulator. It shows only changes of 10% or more, because responses vary from run to run. The comparison means something only if you take the same steps in the app each time.

| Option | What it does |
|---|---|
| `--app <bundle id>` | Watches only this app. |
| `--max-context <n or n%>` | Marks each request that goes over this. `brim` keeps watching, and the exit code doesn't change. |
| `--json` | Prints each event as a line of JSON, without runs or comparisons. It can't be used with `--max-context`. |

`brim watch` reads only the simulator's log, because an ordinary launch doesn't have the probe. A request that calls tools has a line for each step.

## Using it with a coding agent

Add something like this to your project's `CLAUDE.md` or `AGENTS.md`, with your own app and limit:

```markdown
After changing a prompt, a tool or anything else the model reads, build the app and run:

    brim run build/Chat.app --requests 3 --max-context 75% --json -- -scenario long-chat

Exit code 0 means it passed. On 1, read `verdict` and each request's tokens, then fix the cause.
On 2, the run didn't finish, and the message on standard error says why. Don't raise the limit to make it pass.
```

Your app needs a way to start the scenario by itself, such as the launch argument here.

`brim` makes no network connections, but an agent may send what it reads to a model elsewhere. That's why prompts and responses stay out of the output unless you ask for them.
