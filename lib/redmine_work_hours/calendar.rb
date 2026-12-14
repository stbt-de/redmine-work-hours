# frozen_string_literal: true

module RedmineWorkHours
  # Wochenbeginn nach Redmines Einstellung „Woche beginnt am“ (leer: Sprache
  # des Benutzers); 1 = Montag … 7 = Sonntag
  module Calendar
    module_function

    def week_start(date)
      first = Setting.start_of_week.presence || ::I18n.t(:general_first_day_of_week, default: '1')
      date - ((date.cwday - first.to_i) % 7)
    end

    # Kalenderwoche nach ISO (der Donnerstag der Woche entscheidet)
    def week_number(start)
      (start..(start + 6)).detect { |date| date.cwday == 4 }.cweek
    end

    def parse_date(value)
      return value if value.is_a?(Date)
      return nil if value.blank?

      Date.iso8601(value.to_s)
    rescue ArgumentError
      nil
    end
  end
end
