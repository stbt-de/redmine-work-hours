# Work Hours – working hours, absence and where the time went, in Redmine

Work Hours is the base for everything that compares logged time with planned working
hours. Each person sets their working hours per weekday and the issues they log holiday
and sick leave on. Three blocks for *My page* build on that:

- **Weekly hours** – what one person logged per day against their working hours, stacked
  by main project. Step through weeks, pick a colleague; add the block several times for
  several people.
- **Team hours** – one week for several people side by side, by default *last week*: logged
  against planned with the difference in words (*on target*, *8:30 h short*), and unfolded
  the days and the main projects with hours and share.
- **Time per main project** – one year as a table: main projects in the rows, people in the
  columns. Two readings to switch between: *share per person* (each column adds up to
  100 % – where did this person's time go?) and *share per project* (each row adds up to
  100 % – who did the work of this project?).

What the numbers mean:

- **Working hours** per weekday are set under *My account* (administrators: in the user's
  settings), e.g. Monday–Thursday 8 h, Friday 6 h. Days with 0 are days off. Without
  working hours the weekly target of the block applies (*Weekly hours*) or 40 h spread
  over Redmine's working days (*Team hours*).
- **Absence issues** are set in the same place: the numbers of the issues a person logs
  holiday and sick leave on. Hours on them count as working hours done – a week of
  holiday is *on target*, not *40 h short* – but not as time for a project. They are shown
  hatched and listed separately from the project shares. A day off without a time entry
  still counts as missing.
- **Main project** is the top-level project the viewer may see; time logged on subprojects
  counts for it.
- **Colours** are the project colours of
  [Project Icons](https://github.com/stbt-de/redmine-project-icons), if that plugin is
  installed; otherwise the bars are neutral.
- **Visibility** follows Redmine: you see the time of others only where your role may
  view spent time. In the options of *Team hours* and *Time per main project* you choose
  which of those people to show.

Work Hours has no tables of its own. Working hours and absence issues are stored in the
user's preferences; everything else is calculated from Redmine's time entries.

## Screenshots

*Shown with the [Klar theme](https://github.com/stbt-de/redmine-klar-theme) and example data.*

![Team hours: last week per person, unfolded by day and main project](docs/screenshots/team-hours.png)

![Time per main project: one year, share per person](docs/screenshots/project-shares.png)

![Working hours and absence issues under My account](docs/screenshots/working-hours.png)

![Weekly hours: one person's week per day against the working hours](docs/screenshots/weekly-hours.png)

## For other plugins

Other plugins can build on Work Hours when it is installed
(`Redmine::Plugin.installed?(:redmine_work_hours)`); Work Hours itself knows none of them.

| What | How |
| --- | --- |
| Working hours of a user | `RedmineWorkHours::Schedule.new(user).hours` – hours per weekday (1 = Monday … 7 = Sunday) or `nil` |
| Absence issues of a user | `RedmineWorkHours::Absence.new(user).issue_ids` |
| Logged time of a period | `RedmineWorkHours::Summary.new(viewer, user:, from:, to:)` – `total`, `target`, `missing`, `missing_percent`, `days`, `shares` |
| The same as a finished view | `render 'work_hours/overview', summary: summary`, with `helper WorkHoursHelper` in the controller and the stylesheet `work_hours` |
| Add something below *Weekly hours* | view hook `view_work_hours_my_week_bottom` with `week`, `person` and `block` |

[Time Autopilot](https://github.com/stbt-de/redmine-time-autopilot) takes its daily target
from the working hours and shows waiting proposals below *Weekly hours*.
[Team Planning](https://github.com/stbt-de/redmine-team-planning) shows the overview of
the period when closing a week.

## Installation

1. Copy the plugin to `plugins/redmine_work_hours`.
2. Restart Redmine. No database migration needed.

Requires Redmine 6.0 or later.

**Coming from Time Autopilot 0.2:** working hours and the *Weekly hours* block moved here.
Install Work Hours together with the update to Time Autopilot 0.3. Working hours that are
already set and the blocks on *My page* stay as they are – the storage key and the block
name are unchanged.

### Tested with

| Redmine | Checked |
| --- | --- |
| 7.0 | integration tests; in the browser with the theme Klar (desktop, narrow) |
| 6.0 | integration tests |

The interface is available in English and German.

## Development

`dev/run-tests.sh` runs the tests against a fresh Redmine 7.0 in Docker,
`REDMINE_VERSION=6.0 dev/run-tests.sh` against 6.0.

## Built with AI assistance

This plugin was developed together with an AI coding assistant. Most of the code was
written by the assistant; the direction, design decisions and review came from
[stbt.de](https://stbt.de/). Every feature is covered by integration tests and was
checked in a running Redmine.

## License

MIT
