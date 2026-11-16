# Horde Survival Slice

Two-player Godot 4.7.2 GDScript vertical slice.

## Toolchain

- Godot binary: `D:\GameDev\bin\godot.cmd` (`4.7.2.stable.official.ed1daf0bf`)
- Engine features: GDScript only, Forward Plus, no addons, no C#

## Run the game

```
D:\GameDev\bin\godot.cmd --path "D:\Deepseek Workspaces\horde survival\game"
```

## Run the tests

Headless test harness; prints `TESTS <n> passed <m> failed` and exits non-zero when any assertion failed.

```
D:\GameDev\bin\godot.cmd --headless --path "D:\Deepseek Workspaces\horde survival\game" --script res://tests/run_all.gd
```

After a fresh clone, run `D:\GameDev\bin\godot.cmd --headless --path game --import` once first: `class_name`
registration lives in `.godot/global_script_class_cache.cfg`, which is gitignored, so without the import the
runner fails with `Could not find base class "TestCase"`.

A `SCRIPT ERROR` or `Parse Error` line in the output means the run failed even if the summary line is green:
the harness counts an unloadable file and a test that executed zero assertions as failures, but a runtime
error after the first assertion still aborts the body silently.

## Boot check

The boot check loads the project, runs 120 frames and quits; it must exit 0.

```
D:\GameDev\bin\godot.cmd --headless --path "D:\Deepseek Workspaces\horde survival\game" --quit-after 120
```

## Test layout

- `tests/run_all.gd` — discovers `res://tests/test_*.gd`, runs every `test_*` method, reports and exits.
- `tests/test_case.gd` — `TestCase` base class with `assert_eq`, `assert_true`, `assert_almost_eq` and a `failures` list.
