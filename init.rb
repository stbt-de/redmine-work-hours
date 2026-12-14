# frozen_string_literal: true

# Work Hours – Arbeitszeit, Abwesenheit und Auswertung gebuchter Zeit für Redmine
#
# Grundlage für alles, was gebuchte Stunden gegen eine geplante Arbeitszeit
# hält: Jede Person hinterlegt in „Mein Konto“ ihre Arbeitszeit je Wochentag
# und die Tickets, auf die sie Urlaub und Krankheit bucht. Daraus drei Blöcke
# für „Meine Seite“:
#   my_week          Wochenstunden: gebucht je Tag gegen die Arbeitszeit
#   team_hours       Zeiten im Team: eine Woche (Standard: Vorwoche) je Person,
#                    gebucht gegen geplant und nach Hauptprojekt
#   project_shares   Zeit je Hauptprojekt: ein Jahr, Anteile je Person oder je Projekt
#
# Keine eigenen Tabellen: Arbeitszeit und Abwesenheits-Tickets liegen in den
# Einstellungen der Person (UserPreference), gerechnet wird mit Redmines
# Zeitbuchungen und deren Sichtbarkeit. Andere Plugins (Time Autopilot, Team
# Planning) lesen die Klassen unter RedmineWorkHours, wenn dieses Plugin
# installiert ist.

Redmine::Plugin.register :redmine_work_hours do
  name 'Work Hours'
  author 'stbt.de'
  author_url 'https://stbt.de/'
  description 'Working hours per weekday and absence issues per user, with My page blocks: weekly hours against the target, last week across the team, and the yearly share of time per main project.'
  version '0.1.0'
  url 'https://github.com/stbt-de/redmine-work-hours'
  requires_redmine version_or_higher: '6.0.0'
end

# Der Block my_week hieß schon in Dashboard Blocks und Time Autopilot so:
# vorhandene Anordnungen und Einstellungen auf „Meine Seite“ bleiben.
RedmineWorkHours::Hooks
MyController.helper(WorkHoursHelper)
MyController.include(RedmineWorkHours::AccountPatch::MyAccount) unless MyController < RedmineWorkHours::AccountPatch::MyAccount
UsersController.include(RedmineWorkHours::AccountPatch::Users) unless UsersController < RedmineWorkHours::AccountPatch::Users

# Wochenstunden mehrfach hinzufügbar (je Mitarbeiter eine Instanz)
{ 'my_week' => 5 }.each do |name, max|
  Redmine::MyPage.additional_blocks[name]&.merge!(max_occurs: max)
end
