# Replayable launcher tests

`LauncherSimulationTests` plays random sessions with the launcher: typing, deleting, moving, Return, Escape, opening Actions, entering scopes, and file and contact replies that arrive late or out of order. After every step it checks rules that must always hold. When one breaks, it removes steps while the same rule still breaks and prints what is left:

```
an old reply changes nothing: step 3 (.), query “”: [] became ["file:/fictional/files-plan.txt", …]
Replay with TEST_RUNNER_VOLANT_SIM_REPLAY='Fr.' (a given trace)
```

The idea comes from Switchblade's interaction simulations (December 2026).

## Run it

It runs with the other unit tests: a few directed traces, then 64 generated ones of 48 steps for each of its three alphabets. To run it alone, replay one trace, or run many more:

```sh
xcodegen generate --quiet
test=(xcodebuild -project Volant.xcodeproj -scheme Volant -derivedDataPath build test -only-testing:VolantTests/LauncherSimulationTests)
$test
TEST_RUNNER_VOLANT_SIM_REPLAY='Fr.' $test
TEST_RUNNER_VOLANT_SIM_SEED=1000 TEST_RUNNER_VOLANT_SIM_CASES=400 TEST_RUNNER_VOLANT_SIM_STEPS=80 $test
```

A replay needs only the trace, which every test plays. The seed regenerates the original, longer one. After fixing a bug, add its trace to the directed ones in `LauncherSimulationTests`.

## Steps

A step that doesn't apply does nothing. Any character not listed is typed.

| Step | Does |
| --- | --- |
| `C` `F` `P` | Types `clipboard`, `files` or `people`, whose commands enter a scope |
| `S` `L` | Types `sleep` or `lock screen` |
| `b` `c` | Deletes one character (leaves a scope when the field is empty), clears the field |
| `d` `u` | Moves down, up |
| `r` `e` | Return, Escape. Closing the launcher summons it again at once |
| `k` | Opens or closes Actions |
| `f` `g` | Answers the oldest, newest waiting file search |
| `p` `q` | Answers the oldest, newest waiting contact search |
| `V` `Q` | Types `clip` or `queue` |
| `w` | Command-Return on a clipboard or Paste Queue item: adds it, or takes it off |
| `M` `N` | Moves the selected Paste Queue item up, down |
| `x` | The Copy Next from Paste Queue shortcut |
| `.` | Answers everything, then compares the results with a new launcher given the same query |

## Rules

- The selection is a visible row, and a new query selects the first.
- Each result appears once.
- Open Actions belong to the selected row, and a late reply leaves them open while that row is still listed.
- The learned choice for a query comes first, except in clipboard history, which stays newest first.
- Return runs the selected row once, and nothing else.
- Return on a scope's command enters that scope with an empty field.
- A late reply keeps the selection; a reply for an earlier search changes nothing.
- The Paste Queue holds and lists its items in order, and Copy Next takes one at a time.
- Results depend only on the query and what was chosen before, not on how the owner got there.

## Limits

Apps, files, contacts and clipboard items are fictional. Launches, copies and app commands are recorded, never performed, and Return skips rows that would reach the real Mac, such as System Settings panes. Steps call `LauncherModel` as `LauncherView` and `LauncherPanel` do, so key delivery, SwiftUI focus, drawing, widgets, forms, extensions and AI Chat are not covered. Timers never fire, because nothing waits on the run loop.

When adding a rule, break the launcher on purpose and see the rule fail before trusting it.
