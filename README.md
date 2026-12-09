# Evidence: trial of the left strip and Home (OpenSpec change add-shell-strip-and-home, task 10.3)

Screenshots of the trial of `docs/guides/web-ui.md`, branch `feat/shell-home` at
`79f0a90f`, on the real server (`mission-control serve --instance trial-shell`) with
this repository as the project, at 1440x900.

- `shell-home-today.png`: Home on the Today view, with the folder **Parked (30)**
  closed at the end of the table. The four numbers (0 action items, 29 runs in
  flight, 0 off plan, 0 open pull requests) agree with `mission-control run list`
  (31 active runs, 29 with a branch, 30 parked runs) and with its `--format jsonl` form.
- `shell-home-delivery.png`: Delivery with the run `add-shell-strip-and-home`
  (`feat/shell-home`) selected in the list column. No run was off plan, so the trial
  selected the first run in the order of Home.

This branch has only evidence. It is never merged.
