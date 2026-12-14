# frozen_string_literal: true

module RedmineWorkHours
  # Block „Zeiten im Team“: eine Woche für mehrere Personen nebeneinander.
  # Ohne Angabe die Vorwoche – der Block beantwortet „wie wurde letzte Woche
  # gebucht?“. Personen: die gewählten, soweit der Betrachter ihre Zeiten
  # sehen darf; ohne Auswahl alle wählbaren (höchstens MAX_USERS).
  class TeamWeek
    MAX_USERS = 50

    attr_reader :viewer, :start

    def initialize(viewer, user_ids: nil, date: nil)
      @viewer = viewer
      @user_ids = Array(user_ids).map(&:to_s).compact_blank
      @start = Calendar.week_start(Calendar.parse_date(date) || (viewer.today - 7))
    end

    def selectable_users
      @selectable_users ||= WeekSummary.selectable_users(@viewer)
    end

    def users
      @users ||= begin
        chosen = selectable_users.select { |user| @user_ids.include?(user.id.to_s) }
        (chosen.presence || selectable_users).first(MAX_USERS)
      end
    end

    # Ist eine Auswahl gespeichert, die (noch) jemanden trifft?
    def selected?(user)
      @user_ids.empty? || @user_ids.include?(user.id.to_s)
    end

    def weeks
      @weeks ||= begin
        main_projects = MainProjects.new(@viewer)
        users.map { |user| WeekSummary.new(@viewer, user: user, date: start, main_projects: main_projects) }
      end
    end

    def finish
      start + 6
    end

    def previous_start
      start - 7
    end

    def next_start
      start + 7
    end

    def number
      Calendar.week_number(start)
    end

    # Die Vorwoche ist der Ausgangspunkt des Blocks
    def last_week?
      start == Calendar.week_start(@viewer.today - 7)
    end

    def total
      weeks.sum(&:total)
    end

    def target
      weeks.sum(&:target)
    end
  end
end
