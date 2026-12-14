# frozen_string_literal: true

module RedmineWorkHours
  # Block „Zeit je Hauptprojekt“: für ein Jahr, wie sich die gebuchte Zeit
  # der Personen auf die Hauptprojekte verteilt. Zwei Lesarten:
  #   person   jede Spalte ergibt 100 % – wohin floss die Zeit einer Person?
  #   project  jede Zeile ergibt 100 % – wer hat die Zeit eines Projekts geleistet?
  # Abwesenheit (Urlaub, Krankheit) zählt nicht in die Anteile und steht
  # gesondert. Es zählen nur Buchungen, die der Betrachter sehen darf.
  class YearShares
    Row = Struct.new(:project, :color, :hours, keyword_init: true) do
      def total
        hours.sum
      end
    end

    MODES = %w[person project].freeze
    MAX_USERS = 20

    attr_reader :viewer, :year

    def initialize(viewer, user_ids: nil, year: nil)
      @viewer = viewer
      @user_ids = Array(user_ids).map(&:to_s).compact_blank
      current = viewer.today.year
      @year = year.to_s =~ /\A\d{4}\z/ ? year.to_i.clamp(first_year, current) : current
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

    def selected?(user)
      @user_ids.empty? || @user_ids.include?(user.id.to_s)
    end

    # Erstes Jahr mit sichtbaren Buchungen
    def first_year
      @first_year ||= TimeEntry.visible(@viewer).minimum(:spent_on)&.year || @viewer.today.year
    end

    def previous_year
      year - 1 if year > first_year
    end

    def next_year
      year + 1 if year < @viewer.today.year
    end

    def current?
      year == @viewer.today.year
    end

    # Bis zu welchem Tag das Jahr reicht (laufendes Jahr: heute)
    def finish
      current? ? @viewer.today : Date.new(year, 12, 31)
    end

    # Hauptprojekte nach Stunden; je Zeile die Stunden in der Reihenfolge von users
    def rows
      @rows ||= begin
        main_projects = MainProjects.new(@viewer)
        by_project = Hash.new { |hash, key| hash[key] = Array.new(users.size, 0.0) }
        work.each do |(user_id, project_id), hours|
          index = user_index[user_id]
          project = main_projects.for(project_id)
          by_project[project][index] += hours if index && project && hours.positive?
        end
        by_project.map { |project, hours| Row.new(project: project, color: main_projects.color(project), hours: hours) }
                  .sort_by { |row| [-row.total, row.project.name.downcase] }
      end
    end

    # Arbeitsstunden je Person (ohne Abwesenheit) und insgesamt
    def user_totals
      @user_totals ||= users.each_index.map { |index| rows.sum { |row| row.hours[index] } }
    end

    def total
      user_totals.sum
    end

    # Abwesenheit je Person in Stunden
    def absences
      @absences ||= users.map { |user| absent[user.id].to_f }
    end

    # Anteil einer Zelle in Prozent: an der Zeit der Person oder am Projekt
    def percent(row, index, mode)
      base = mode == 'project' ? row.total : user_totals[index]
      base.positive? ? (row.hours[index] * 100.0 / base).round : 0
    end

    # Anteil eines Projekts an allen Stunden des Teams
    def team_percent(row)
      total.positive? ? (row.total * 100.0 / total).round : 0
    end

    private

    def user_index
      @user_index ||= users.each_with_index.to_h { |user, index| [user.id, index] }
    end

    def entries
      TimeEntry.visible(@viewer).where(user_id: users.map(&:id), spent_on: Date.new(year, 1, 1)..Date.new(year, 12, 31))
    end

    # { [Benutzer, Projekt] => Stunden } ohne Abwesenheit
    def work
      @work ||= begin
        sums = entries.group(:user_id, :project_id).sum(:hours).transform_values(&:to_f)
        absent_rows.each { |(user_id, project_id), hours| sums[[user_id, project_id]] -= hours if sums.key?([user_id, project_id]) }
        sums
      end
    end

    def absent
      @absent ||= absent_rows.each_with_object(Hash.new(0.0)) { |((user_id, _project_id), hours), sums| sums[user_id] += hours }
    end

    # { [Benutzer, Projekt] => Stunden } auf den Abwesenheits-Tickets der jeweiligen Person
    def absent_rows
      @absent_rows ||= begin
        ids_by_user = users.to_h { |user| [user.id, Absence.new(user).issue_ids] }
        all_ids = ids_by_user.values.flatten.uniq
        result = Hash.new(0.0)
        if all_ids.any?
          entries.where(issue_id: all_ids).group(:user_id, :project_id, :issue_id).sum(:hours)
                 .each do |(user_id, project_id, issue_id), hours|
            result[[user_id, project_id]] += hours.to_f if ids_by_user[user_id].include?(issue_id)
          end
        end
        result
      end
    end
  end
end
