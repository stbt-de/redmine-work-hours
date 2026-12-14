# frozen_string_literal: true

module RedmineWorkHours
  # Eine Woche einer Person (Block „Wochenstunden“, Zeilen in „Zeiten im
  # Team“): Summary über sieben Tage, dazu vor und zurück. Wahlweise für
  # einen anderen Benutzer, dessen Zeiten der Betrachter sehen darf.
  class WeekSummary < Summary
    # Benutzer, deren Woche der Betrachter wählen kann: er selbst und alle
    # aktiven Mitglieder der Projekte, in denen er Aufwände sehen darf
    # (Admins: alle aktiven Benutzer). Welche Buchungen er sieht, entscheidet
    # danach TimeEntry.visible – bei Rollen mit "nur eigene" bleibt es leer.
    def self.selectable_users(viewer)
      users = User.active
      unless viewer.admin?
        projects = Project.where(Project.allowed_to_condition(viewer, :view_time_entries))
        users = users.where(id: Member.where(project_id: projects.select(:id)).select(:user_id))
                     .or(User.active.where(id: viewer.id))
      end
      users.sorted.to_a.partition { |user| user.id == viewer.id }.flatten
    end

    # Gewählter Benutzer, wenn erlaubt – sonst der Betrachter selbst
    def self.resolve_user(viewer, user_id)
      return viewer if user_id.blank? || user_id.to_s == viewer.id.to_s

      selectable_users(viewer).detect { |user| user.id.to_s == user_id.to_s } || viewer
    end

    def initialize(viewer, target: nil, user: nil, date: nil, main_projects: nil)
      start = Calendar.week_start(Calendar.parse_date(date) || viewer.today)
      super(viewer, from: start, to: start + 6, user: user, target: target, main_projects: main_projects)
    end

    def previous_start
      start - 7
    end

    def next_start
      start + 7
    end

    def current?
      start == Calendar.week_start(@viewer.today)
    end

    def number
      Calendar.week_number(start)
    end

    # Projekt mit den meisten Stunden in dieser Woche (ohne Abwesenheit)
    def top_project
      share = shares.reject(&:absent).first
      share&.project && [share.project, share.hours]
    end
  end
end
