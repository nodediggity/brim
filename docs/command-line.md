# The command line

`brim` shows what your app's model requests use, from the terminal. You don't need Brim open to use it, but the two can run side by side.

| Command | Use it to |
|---|---|
| [`brim run`](#check-a-run) | Run an app once, and fail if it used too much context. It suits scripts and coding agents. |
| [`brim watch`](#watch-as-you-work) | Follow your app while you work on it and launch it yourself. |

Both work with iOS apps in the Simulator and with [Mac apps](#mac-apps). Brim itself shows only simulator apps for now.
| [`brim compare`](#compare-two-runs) | See what changed between two saved runs. |

`brim` on its own lists the commands, and `brim run --help` lists one command's options.

Homebrew puts `brim` on your path. If you installed Brim from the disk image, link it yourself:

```sh
sudo ln -s /Applications/Brim.app/Contents/Helpers/brim /usr/local/bin/brim
```

## Check a run

With a simulator booted and your app installed on it:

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

`brim run` relaunches the app with [Brim's probe](how-it-works.md#the-probe) and waits for its requests. Your app can make them as it starts, or you can tap through it. To test a new build, give its path instead, such as `build/Chat.app`, and `brim` installs it first.

| Option | What it does |
|---|---|
| `--requests <n>` | Stops after n finished requests. Without it, `brim` stops after 10 quiet seconds, so use it if your app pauses for longer. |
| `--max-context <n or n%>` | Fails if any session uses more context than this: a number of tokens, or a percentage of its window. |
| `--device <name or UDID>` | Chooses the simulator, when several are booted. |
| `--mac` | Says the app is a Mac app, when you give its bundle identifier. A built app's own files say which it is. |
| `--timeout <seconds>` | Gives up after this long. The default is 120 seconds. |
| `--json` | Prints JSON, which you can save and compare. |
| `--include-text` | Captures the prompts and responses, and prints them too. |
| `-- <arguments>` | Passes everything after `--` to your app. |

### Mac apps

Give the path of the app's Debug build:

```sh
brim run ~/Library/Developer/Xcode/DerivedData/Notes-abc123/Build/Products/Debug/Notes.app --requests 3
```

Xcode's **Product › Show Build Folder in Finder** opens the folder it's in. Once Xcode has run the app, `brim run com.example.Notes --mac` finds it by its bundle identifier instead.

`brim` quits the app if it's running, then opens it with the probe. It asks the app to quit first, and forces it after 5 seconds.

- **Use a Debug build.** macOS loads the probe only into an app that can be debugged, as Xcode signs Debug builds to be. `brim` refuses one that can't, such as an app exported for distribution.
- **If your app uses the hardened runtime,** as new Xcode projects do, add `com.apple.security.cs.disable-library-validation` to its Debug entitlements. Otherwise macOS turns the probe away, because Brim signed it, not your team. `brim` says when that happens, and still reports what the log gave.
- **If your app is sandboxed,** run it once from Xcode before using `brim`. The probe can only reach Brim from inside the app's container, which macOS makes the first time the app runs.

### Whether it passed

A run passes only if every request finished and could be measured, and no session went over the limit or ran out of context. The exit code says which:

| Code | Meaning |
|---|---|
| 0 | The run passed. |
| 1 | The app ran, but the run didn't pass. |
| 2 | The run couldn't finish. For example, no simulator is booted, the app isn't installed, a Mac app can't be debugged, or time ran out. Standard error says why, and nothing is printed to standard output. |

With `--json`, `verdict` gives the reason:

| Verdict | Meaning |
|---|---|
| `passed` | Nothing went wrong. |
| `overLimit` | A session used more context than `--max-context` allows. |
| `overflowed` | A session ran out of context, whatever the limit. |
| `requestFailed` | A request failed. |
| `unmeasured` | No request finished, or `brim` couldn't get the token counts it needed. |

Each session in `sessions` has its `contextSize`, and a list of `requests` with their `input`, `output` and `total` tokens. A request's `total` is the context in use once it finished. If your app goes on past `--requests`, the next request may be listed too, without counts if it hadn't finished. Counts are exact unless the output says otherwise; [How it works](how-it-works.md#how-exact-each-number-is) explains the difference.

## Watch as you work

```sh
brim watch
```

Leave this running, and launch your app as usual from Xcode or a UI test. It prints each request as it finishes, in every booted simulator and on this Mac, until you press Ctrl-C. It leaves out macOS's own apps and services. Each launch starts a new run:

```
Chat · iPhone 17 (iOS 27.2) · run 1 · 14:02:10
  1      79 in      35 out   context    114 (3%)     2.9 s
  2     412 in     120 out   context   532 (13%)     4.6 s

Chat · iPhone 17 (iOS 27.2) · run 2 · 14:05:41
  1      79 in      31 out   context    110 (3%)     2.7 s
  2     298 in     118 out   context   416 (10%)     4.1 s   -116 context
```

The last column compares a request with the same one in the app's last run on that simulator, or on this Mac. Responses vary from run to run, so it shows only changes of 10% or more. Take the same steps in the app each time, or the numbers won't match up.

| Option | What it does |
|---|---|
| `--app <bundle id>` | Watches only this app. |
| `--max-context <n or n%>` | Marks each request that uses more context than this. It doesn't change the exit code. |
| `--json` | Prints each event as a line of JSON, without runs or comparisons. It can't be used with `--max-context`. |

An ordinary launch doesn't have the probe, so `brim watch` reads only the log. A request that calls tools has a line for each step.

## Compare two runs

Save a run before and after a change, then compare them:

```sh
brim run com.example.Chat --requests 3 --json > before.json
brim run com.example.Chat --requests 3 --json > after.json
brim compare before.json after.json
```

It shows what [Compare](inspector-and-compare.md#comparing-runs) does in the app, and takes `--json` too. It also reads the `.summary.json` of a session exported from Brim. Expect small differences even when nothing has changed.

## Use it with a coding agent

An agent can measure the app before and after it changes a prompt, and fix what it made worse. It needs a way to start a conversation without tapping, such as a launch argument that your app reads.

Paste this into your project's `CLAUDE.md` or `AGENTS.md`. Change the app's path, the launch argument, the number of requests and the limit to your own:

````markdown
## Checking what the model's context holds

`brim` runs the app in the iOS Simulator, or on this Mac for a Mac app, and reports the tokens each Foundation Models request used.
Use it whenever you change something the model reads: instructions, prompts, tools or output types.

1. Before the change, build the app and save a baseline:

       brim run build/Chat.app --requests 3 --json -- -scenario long-chat > /tmp/before.json

2. Make the change, build again, and check it against the limit:

       brim run build/Chat.app --requests 3 --max-context 75% --json -- -scenario long-chat > /tmp/after.json

3. Run `brim compare /tmp/before.json /tmp/after.json`, and report the difference in your summary.

Act on the exit code of step 2:

- **0:** it passed.
- **1:** read `verdict` in the JSON.
  - `overLimit` or `overflowed`: find the request where `input` jumps, and shorten what it added.
  - `requestFailed` or `unmeasured`: run it once more. If it happens again, look for the app's own error.
- **2:** the run didn't finish, so it says nothing about your change. Read standard error and fix the setup.

Rules:

- Keep the scenario and `--requests` the same in both runs, or they can't be compared.
- Responses vary, so treat a difference under 10% as no change.
- Never raise the limit or shorten the scenario to make a run pass. Ask first.
- Don't use `brim watch`, which runs until it's stopped, or `--include-text`, unless you're asked to.

`brim run --help` lists every option.
````

`brim` makes no network connections, but your agent may send what it reads to a model elsewhere. That's why prompts and responses stay out of the output unless you ask for them.
