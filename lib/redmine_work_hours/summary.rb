# frozen_string_literal: true

module RedmineWorkHours
  # Gebuchte Stunden einer Person in einem Zeitraum: je Tag gegen die
  # Arbeitszeit, je Tag und insgesamt nach Hauptprojekt. Buchungen auf die
  # Abwesenheits-Tickets der Person (Urlaub, Krankheit) zählen als erfüllte
  # Arbeitszeit, stehen aber als eigener Anteil "abwesend" neben den Projekten.
  #
  # Ziel und Arbeitstage kommen aus der Arbeitszeit der Person (Schedule:
  # Stunden je Wochentag). Ist keine eingestellt, gilt das übergebene
  # Wochenziel (sonst 40 h), gleich verteilt auf Redmines Arbeitstage
  # ("Arbeitsfreie Tage").
  #
  # Eigene Buchungen zählen alle; fremde nur, soweit Redmine sie dem
  # Betrachter zeigt.
  class Summary
    Day = Struct.new(:date, :hours, :target, :today, :segments, keyword_init: true) do
      def missing
        [target - hours, 0.0].max
      end
    end

    # Anteil eines Hauptprojekts (oder der Abwesenheit) an einem Tag bzw. am Zeitraum
    Share = Struct.new(:key, :project, :color, :hours, :absent, keyword_init: true)

    DEFAULT_TARGET = 40
    ABSENT = :absent

    attr_reader :viewer, :user, :start, :finish

    def initialize(viewer, from:, to:, user: nil, target: nil, main_projects: nil)
      @viewer = viewer
      @user = user || viewer
      @start = from
      @finish = to
      @schedule = Schedule.new(@user).hours
      @schedule = nil unless @schedule&.values&.sum.to_f.positive?
      @week_target = @schedule ? @schedule.values.sum : target.to_s.tr(',', '.').to_f
      @week_target = DEFAULT_TARGET unless @week_target.positive?
      @main_projects = main_projects || MainProjects.new(viewer)
    end

    # Ziel aus der Arbeitszeit der Person (nicht aus einem Wochenziel)?
    def scheduled?
      @schedule.present?
    end

    def own?
      @user == @viewer
    end

    def dates
      start..finish
    end

    # Ziel des Zeitraums: Summe der Tagesziele
    def target
      dates.sum { |date| target_for(date) }
    end

    # Ziel eines Tages: laut Arbeitszeit, sonst das Wochenziel gleich verteilt
    def target_for(date)
      return @schedule[date.cwday] if @schedule
      return 0.0 if non_working?(date)

      working = (1..7).count { |cwday| !free_cwday?(cwday) }
      working.positive? ? @week_target / working : @week_target
    end

    # Höchstes Tagesziel (für die Höhe der Balken)
    def daily_target
      dates.map { |date| target_for(date) }.max.to_f
    end

    # Tage des Zeitraums. Freie Tage erscheinen nur, wenn in ihrer Woche an
    # einem freien Tag gebucht wurde – dann alle freien Tage dieser Woche
    # (Samstag und Sonntag gemeinsam, nicht nur der eine).
    def days
      @days ||= dates.filter_map do |date|
        next if non_working?(date) && !free_days_booked?(date)

        Day.new(date: date, hours: hours_on(date), target: target_for(date), today: date == @viewer.today,
                segments: segments_on(date))
      end
    end

    # Gebucht insgesamt, Abwesenheit eingeschlossen
    def total
      rows.values.sum.to_f
    end

    def absent_hours
      shares.select(&:absent).sum(&:hours)
    end

    # Arbeit an Projekten, ohne Abwesenheit
    def worked_hours
      total - absent_hours
    end

    # Was zum Ziel fehlt (nie negativ) und wie viel Prozent des Ziels das sind
    def missing
      [target - total, 0.0].max
    end

    def missing_percent
      target.positive? ? (missing * 100.0 / target).round : 0
    end

    # Abweichung vom Ziel: negativ = zu wenig
    def gap
      total - target
    end

    # Fällt die Abweichung auf (mehr als ein Zehntel des Ziels)?
    def off_target?
      gap.abs > target * 0.1
    end

    # Hauptprojekte nach Stunden, die Abwesenheit am Ende
    def shares
      @shares ||= begin
        sums = Hash.new(0.0)
        rows.each { |(_date, key), hours| sums[key] += hours }
        sums.map { |key, hours| build_share(key, hours) }
            .sort_by { |share| [share.absent ? 1 : 0, -share.hours, share.project&.name.to_s.downcase] }
      end
    end

    # Anteil eines Projekts an der Arbeit (ohne Abwesenheit), in Prozent
    def percent_of_work(share)
      return nil if share.absent || !worked_hours.positive?

      (share.hours * 100.0 / worked_hours).round
    end

    private

    # Eigene Buchungen wie in Redmines Zeiterfassung; fremde nur, soweit sichtbar
    def entries
      scope = own? ? TimeEntry.all : TimeEntry.visible(@viewer)
      scope.where(user_id: @user.id, spent_on: dates)
    end

    # { [Tag, Hauptprojekt-ID oder :absent] => Stunden }
    def rows
      @rows ||= begin
        absent_ids = Absence.new(@user).issue_ids
        result = Hash.new(0.0)
        entries.group(:spent_on, :project_id, :issue_id).sum(:hours).each do |(date, project_id, issue_id), hours|
          key = absent_ids.include?(issue_id) ? ABSENT : (@main_projects.for(project_id)&.id || project_id)
          result[[date.to_date, key]] += hours.to_f
        end
        result
      end
    end

    def hours_on(date)
      rows.sum { |(day, _key), hours| day == date ? hours : 0.0 }
    end

    # Anteile eines Tages in der Reihenfolge der Gesamtliste
    def segments_on(date)
      shares.filter_map do |share|
        hours = rows[[date, share.key]]
        Share.new(key: share.key, project: share.project, color: share.color, hours: hours, absent: share.absent) if hours.positive?
      end
    end

    def build_share(key, hours)
      return Share.new(key: ABSENT, hours: hours, absent: true) if key == ABSENT

      project = @main_projects.for(key)
      Share.new(key: key, project: project, color: @main_projects.color(project), hours: hours, absent: false)
    end

    def non_working?(date)
      free_cwday?(date.cwday)
    end

    def free_cwday?(cwday)
      return @schedule[cwday] <= 0 if @schedule

      Array(Setting.non_working_week_days).map(&:to_i).include?(cwday)
    end

    def free_days_booked?(date)
      week = Calendar.week_start(date)
      (week..(week + 6)).any? { |day| dates.cover?(day) && non_working?(day) && hours_on(day).positive? }
    end
  end
end
