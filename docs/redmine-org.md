# Redmine plugin directory – Work Hours

Fields for the entry on https://www.redmine.org/plugins (*Register a new plugin*).
Text fields use Redmine's Textile formatting.

## Plugin Name

Work Hours

## Identifier

redmine_work_hours

## Description

Working hours, absence and where the time went – logged time against planned working hours, for one person, the team and the year.

* Working hours per weekday and absence issues (holiday, sick leave) per user under *My account*. Hours on absence issues count as working hours done, but not as time for a project.
* Block *Weekly hours*: logged per day against the working hours, stacked by main project; step through weeks, pick a colleague.
* Block *Team hours*: last week for several people side by side – logged against planned, and unfolded the days and main projects.
* Block *Time per main project*: one year as a table, share per person or share per project.
* Colours from "Project Icons":https://github.com/stbt-de/redmine-project-icons if installed. Visibility follows Redmine's permission to view spent time.
* A base for other plugins: "Time Autopilot":https://github.com/stbt-de/redmine-time-autopilot and "Team Planning":https://github.com/stbt-de/redmine-team-planning use it when installed.

No tables of its own. Styled for the "Klar theme":https://github.com/stbt-de/redmine-klar-theme. English and German.

## Homepage

https://github.com/stbt-de/redmine-work-hours

## Code repository

https://github.com/stbt-de/redmine-work-hours

## Installation notes

The folder in @plugins/@ must be named <code>redmine_work_hours</code>.

<pre>
cd /path/to/redmine/plugins
git clone https://github.com/stbt-de/redmine-work-hours.git redmine_work_hours
</pre>

Restart Redmine. No database migration needed. Coming from Time Autopilot 0.2: install Work Hours together with the update to Time Autopilot 0.3.

## Plugin version

0.1.0

## Redmine compatibility

Tick: **7.0.x**, **6.0.x** (tested).

## Updating this entry

On a new release: on redmine.org open the plugin → *Add a version*. Change texts here first, then copy them over.
